#include "calendar_export.h"
#include "caldav.h"
#include "calendar_zip_input.h"
#include "subscriptions.h"
#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QRegularExpression>
#include <QSet>
#include <QUrl>
#include <QUuid>
#include <algorithm>
#include <archive.h>
#include <archive_entry.h>
#include <cerrno>
#include <cmath>
#include <dirent.h>
#include <fcntl.h>
#include <iostream>
#include <linux/fs.h>
#include <memory>
#include <sys/resource.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <unistd.h>
#include <utility>

namespace CalendarExport {
namespace {
using namespace SubscriptionBackend;
constexpr qint64 MiB           = 1024 * 1024;
constexpr qint64 calendarLimit = 128 * MiB;
constexpr qint64 exportLimit   = 512 * MiB;
constexpr int resourceLimit    = 10000;

struct Fd {
    explicit Fd(int value = -1) : value(value) {}
    ~Fd() {
        if (value >= 0)
            close(value);
    }
    Fd(const Fd &)            = delete;
    Fd &operator=(const Fd &) = delete;
    Fd &operator=(Fd &&other) {
        std::swap(value, other.value);
        return *this;
    }
    int value;
};

Fd openDirectory(const QString &path, bool privateParents = false) {
    if (!path.startsWith('/') || QDir::cleanPath(path) != path)
        return Fd();
    Fd directory(open("/", O_RDONLY | O_DIRECTORY | O_CLOEXEC));
    const auto parts = path.split('/', Qt::SkipEmptyParts);
    for (qsizetype i = 0; i < parts.size(); ++i) {
        Fd next(openat(directory.value, QFile::encodeName(parts[i]).constData(),
                       (i + 1 == parts.size() ? O_RDONLY : O_PATH) | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC));
        if (next.value < 0)
            return Fd();
        struct stat stamp{};
        if (privateParents && (fstat(next.value, &stamp) != 0 || (stamp.st_uid != geteuid() && stamp.st_uid != 0) || ((stamp.st_mode & 0022) && !(stamp.st_mode & S_ISVTX))))
            return Fd();
        directory = std::move(next);
    }
    return Fd(std::exchange(directory.value, -1));
}

QByteArray identity(const struct stat &stamp) {
    QByteArray result;
    for (auto part : {qint64(stamp.st_dev), qint64(stamp.st_ino), qint64(stamp.st_mode), qint64(stamp.st_uid),
                      qint64(stamp.st_gid), qint64(stamp.st_nlink), qint64(stamp.st_size),
                      qint64(stamp.st_mtim.tv_sec), qint64(stamp.st_mtim.tv_nsec),
                      qint64(stamp.st_ctim.tv_sec), qint64(stamp.st_ctim.tv_nsec)})
        result += QByteArray::number(part) + ':';
    return result;
}

bool ownedFile(const struct stat &stamp) {
    return S_ISREG(stamp.st_mode) && stamp.st_uid == geteuid() && stamp.st_nlink == 1;
}

bool sameInode(const struct stat &a, const struct stat &b) {
    return a.st_dev == b.st_dev && a.st_ino == b.st_ino;
}

bool readAt(int directory, const QByteArray &name, QByteArray &bytes, qint64 limit, QByteArray *signature = nullptr,
            bool credential = false) {
    struct stat before{}, after{}, linked{};
    if (fstatat(directory, name.constData(), &before, AT_SYMLINK_NOFOLLOW) != 0 || !ownedFile(before) || (before.st_mode & 0022) || before.st_size < 0 || before.st_size > limit || (credential && ((before.st_mode & 0077) || before.st_size == 0)))
        return false;
    Fd descriptor(openat(directory, name.constData(), O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK));
    const auto stamp = identity(before);
    if (fstat(descriptor.value, &after) != 0 || identity(after) != stamp)
        return false;
    QFile file;
    if (!file.open(descriptor.value, QIODevice::ReadOnly))
        return false;
    bytes = file.read(before.st_size + 1);
    if (file.error() != QFileDevice::NoError || bytes.size() != before.st_size || fstat(descriptor.value, &after) != 0 || identity(after) != stamp || fstatat(directory, name.constData(), &linked, AT_SYMLINK_NOFOLLOW) != 0 || identity(linked) != stamp)
        return false;
    if (signature)
        *signature = stamp;
    return true;
}

bool present(const QString &path) {
    struct stat stamp{};
    return lstat(QFile::encodeName(path).constData(), &stamp) == 0 || (errno != ENOENT && errno != ENOTDIR);
}

struct Destination {
    Fd directory;
    Fd original;
    struct stat stamp{};
    QString path, displayPath, revision;
    QByteArray name;
    bool exists = false;
};

bool inspect(const QString &urlText, Destination &target, QString &error) {
    // QML's QUrl string keeps escaped delimiters but prints spaces literally.
    const QUrl url(urlText);
    const auto path = url.toLocalFile();
    const QFileInfo info(path);
    if (!url.isValid() || !url.isLocalFile() || !url.authority().isEmpty() || url.hasQuery() || url.hasFragment() || !path.startsWith('/') || QDir::cleanPath(path) != path || !path.endsWith(".zip", Qt::CaseInsensitive) || path.contains(QRegularExpression("[\\x00-\\x1f\\x7f]"))) {
        error = "Choose an absolute local filename ending in .zip.";
        return false;
    }
    const auto parent = QFileInfo(info.path()).canonicalFilePath();
    if (!parent.isEmpty())
        target.directory = openDirectory(parent);
    struct stat directory{};
    if (fstat(target.directory.value, &directory) != 0 || ((directory.st_mode & 0022) && (!(directory.st_mode & S_ISVTX) || (directory.st_uid != geteuid() && directory.st_uid != 0)))) {
        error = "Choose an accessible destination directory not writable by other users.";
        return false;
    }
    target.displayPath = path;
    target.path        = QDir(parent).filePath(info.fileName());
    const auto p       = paths();
    const auto module  = QFileInfo(QFileInfo(p.helper).absolutePath() + "/..").canonicalFilePath();
    for (const auto &protectedPath : {p.data, QFileInfo(p.state).path(), QFileInfo(p.config).path(), module}) {
        if (!protectedPath.isEmpty() && target.path.startsWith(protectedPath + '/')) {
            error = "Choose a destination outside Calendar’s data, configuration and program directories.";
            return false;
        }
    }
    target.name     = QFile::encodeName(info.fileName());
    target.original = Fd(openat(target.directory.value, target.name.constData(), O_PATH | O_NOFOLLOW | O_CLOEXEC));
    target.exists   = target.original.value >= 0;
    if (target.exists ? (fstat(target.original.value, &target.stamp) != 0 || !ownedFile(target.stamp)) : errno != ENOENT) {
        error = "The destination is not an ordinary file owned by you.";
        return false;
    }
    const QByteArray key = QByteArray::number(qulonglong(directory.st_dev)) + ':' + QByteArray::number(qulonglong(directory.st_ino)) + ':' + (target.exists ? identity(target.stamp) : QByteArray("-")) + '\n' + target.name;
    target.revision      = QString::fromLatin1(QCryptographicHash::hash(key, QCryptographicHash::Sha256).toHex());
    return true;
}

struct Zip {
    const Fd file;
    std::unique_ptr<archive, decltype(&archive_write_free)> stream{archive_write_new(), archive_write_free};
    explicit Zip(int directory) : file(openat(directory, ".", O_TMPFILE | O_RDWR | O_CLOEXEC, 0600)) {}

    bool link(int directory, const QByteArray &name) const {
        const auto descriptor = "/proc/self/fd/" + QByteArray::number(file.value);
        return linkat(AT_FDCWD, descriptor.constData(), directory, name.constData(), AT_SYMLINK_FOLLOW) == 0;
    }

    bool start() {
        struct stat stamp{};
        return file.value >= 0 && fchmod(file.value, 0600) == 0 && fstat(file.value, &stamp) == 0 && S_ISREG(stamp.st_mode) && stamp.st_uid == geteuid() && stamp.st_nlink == 0 && (stamp.st_mode & 0777) == 0600 && stream && archive_write_set_format_zip(stream.get()) == ARCHIVE_OK && archive_write_open_fd(stream.get(), file.value) == ARCHIVE_OK;
    }
    bool add(const QString &name, const QByteArray &bytes) {
        std::unique_ptr<archive_entry, decltype(&archive_entry_free)> entry(archive_entry_new(), archive_entry_free);
        if (!entry)
            return false;
        archive_entry_set_pathname_utf8(entry.get(), name.toUtf8().constData());
        archive_entry_set_filetype(entry.get(), AE_IFREG);
        archive_entry_set_perm(entry.get(), 0600);
        archive_entry_set_size(entry.get(), bytes.size());
        if (archive_write_header(stream.get(), entry.get()) != ARCHIVE_OK)
            return false;
        qsizetype offset = 0;
        while (offset < bytes.size()) {
            const auto wrote = archive_write_data(stream.get(), bytes.constData() + offset, size_t(bytes.size() - offset));
            if (wrote <= 0)
                return false;
            offset += wrote;
        }
        return archive_write_finish_entry(stream.get()) == ARCHIVE_OK;
    }
    bool finish() {
        return archive_write_close(stream.get()) == ARCHIVE_OK && fsync(file.value) == 0;
    }
};

bool matchesAt(int directory, const QByteArray &name, const struct stat &expected) {
    struct stat actual{};
    return fstatat(directory, name.constData(), &actual, AT_SYMLINK_NOFOLLOW) == 0 && sameInode(actual, expected);
}

bool publish(const Zip &zip, const Destination &target, QJsonObject &result, QString &error) {
    const int directory = target.directory.value;
    if (!target.exists) {
        if (zip.link(directory, target.name))
            return true;
        error = "Could not publish the ZIP; no existing file was replaced.";
        return false;
    }
    // Exchange preserves the displaced file until we have checked it. Linux
    // cannot rename conditionally on its inode; a racing writer must not lose data.
    struct stat zipStamp{}, actual{};
    const auto staged = ".calendar-export-" + QUuid::createUuid().toString(QUuid::Id128).toLatin1();
    if (fstat(zip.file.value, &zipStamp) != 0 || !zip.link(directory, staged)) {
        error = "Could not publish the ZIP; no existing file was replaced.";
        return false;
    }
    const auto exchange = [&] {
        return syscall(SYS_renameat2, directory, staged.constData(), directory, target.name.constData(), RENAME_EXCHANGE) == 0;
    };
    const auto recovery = QFileInfo(target.path).path() + '/' + QString::fromLatin1(staged);
    if (fstatat(directory, target.name.constData(), &actual, AT_SYMLINK_NOFOLLOW) != 0 || identity(actual) != identity(target.stamp) || !matchesAt(directory, staged, zipStamp) || !exchange()) {
        error = "The destination changed or could not be replaced.";
    } else if (fstatat(directory, staged.constData(), &actual, AT_SYMLINK_NOFOLLOW) != 0) {
        error = "The destination changed during replacement. Check it before retrying.";
    } else if (!matchesAt(directory, target.name, zipStamp)) {
        error = "The destination changed during replacement. Displaced file retained at: " + recovery;
    } else if (sameInode(actual, target.stamp) && actual.st_mode == target.stamp.st_mode && actual.st_uid == target.stamp.st_uid && actual.st_gid == target.stamp.st_gid && actual.st_nlink == target.stamp.st_nlink && actual.st_size == target.stamp.st_size && actual.st_mtim.tv_sec == target.stamp.st_mtim.tv_sec && actual.st_mtim.tv_nsec == target.stamp.st_mtim.tv_nsec) {
        if (fsync(directory) != 0 || !matchesAt(directory, staged, actual) || unlinkat(directory, staged.constData(), 0) != 0)
            result["warning"] = "ZIP published; check for the previous file at: " + recovery;
        return true;
    } else if (matchesAt(directory, staged, actual) && matchesAt(directory, target.name, zipStamp) && exchange()) {
        error = "The destination changed during replacement. Its previous file was restored.";
    } else {
        error = "The destination changed during replacement. Displaced file retained at: " + recovery;
    }
    if (matchesAt(directory, staged, zipStamp))
        unlinkat(directory, staged.constData(), 0);
    return false;
}

using CalendarZipImport::validIcs;
using CalendarZipImport::validLocal;

struct Payload {
    QMap<QString, QByteArray> files;
    qint64 size = 0;
};

bool readCollection(int dataDirectory, const QString &id, Payload &payload, QString &reason) {
    const auto leaf = QFile::encodeName(id);
    Fd directory(openat(dataDirectory, leaf.constData(), O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC));
    struct stat before{}, after{};
    if (fstat(directory.value, &before) != 0 || before.st_uid != geteuid() || (before.st_mode & 0022)) {
        reason = "Calendar source directory is missing or unsafe.";
        return false;
    }
    const int listingFd = fcntl(directory.value, F_DUPFD_CLOEXEC, 0);
    if (listingFd < 0)
        return false;
    std::unique_ptr<DIR, int (*)(DIR *)> listing(fdopendir(listingFd), closedir);
    if (!listing) {
        close(listingFd);
        return false;
    }
    QMap<QByteArray, QByteArray> signatures;
    for (;;) {
        errno             = 0;
        const auto *entry = readdir(listing.get());
        if (!entry) {
            if (errno)
                return false;
            break;
        }
        const QByteArray name(entry->d_name);
        if (name.startsWith(".calendar-series-")) {
            reason = "Calendar series recovery is pending.";
            return false;
        }
        if (!name.endsWith(".ics"))
            continue;
        const auto decoded = QFile::decodeName(name);
        if (decoded.toUtf8() != name || decoded.contains(QRegularExpression("[\\\\:\\x00-\\x1f\\x7f]")) || decoded.startsWith('.') || signatures.size() >= resourceLimit) {
            reason = "Calendar has unsupported resource filenames or too many files.";
            return false;
        }
        QByteArray bytes, fileStamp;
        if (!readAt(directory.value, name, bytes, std::min(16 * MiB, calendarLimit - payload.size), &fileStamp) || !validIcs(bytes)) {
            reason = "Calendar has a missing, unsafe, oversized or invalid iCalendar resource.";
            return false;
        }
        signatures.insert(name, fileStamp);
        payload.size += bytes.size();
        payload.files.insert("resources/" + decoded, bytes);
    }
    // The subscription daemon can update collections independently of the helper lease.
    for (auto it = signatures.cbegin(); it != signatures.cend(); ++it) {
        if (fstatat(directory.value, it.key().constData(), &after, AT_SYMLINK_NOFOLLOW) != 0 || identity(after) != it.value())
            return false;
    }
    return fstatat(dataDirectory, leaf.constData(), &after, AT_SYMLINK_NOFOLLOW) == 0 && identity(after) == identity(before);
}

bool snapshot(const Paths &p, int dataDirectory, const QString &id, const QString &type, Payload &payload, QString &reason) {
    if (type == "local") {
        QByteArray bytes;
        if (!readAt(dataDirectory, QFile::encodeName(id + ".json"), bytes, 64 * MiB) || !validLocal(bytes, id)) {
            reason = "Local calendar data is missing, unsafe or invalid.";
            return false;
        }
        payload.size               = bytes.size();
        payload.files["data.json"] = bytes;
        return true;
    }
    if (type == "imported") {
        Fd directory = openDirectory(p.data + '/' + id);
        QByteArray bytes;
        if (present(p.data + '/' + id + "/pending.json") || !readAt(directory.value, "source.ics", bytes, 16 * MiB) || !validIcs(bytes)) {
            reason = "Imported source is missing, unsafe, invalid or still being imported.";
            return false;
        }
        payload.size                = bytes.size();
        payload.files["source.ics"] = bytes;
        return true;
    }
    reason = "Calendar sources changed or could not be read; retry when sync is idle.";
    return readCollection(dataDirectory, id, payload, reason);
}

bool hasUnresolved(const Paths &p, const QString &id) {
    const auto statePath = QFileInfo(p.state).path();
    if (!present(statePath + "/conflicts-" + id + ".json"))
        return false;
    // Empty conflict documents are tiny; a large or malformed one must not look empty.
    Fd state = openDirectory(statePath);
    QByteArray bytes;
    if (!readAt(state.value, QFile::encodeName("conflicts-" + id + ".json"), bytes, MiB))
        return true;
    const auto object  = QJsonDocument::fromJson(bytes).object();
    const auto version = object.value("version");
    return object.size() != 2 || (version != 1 && version != 2) || !object.value("conflicts").isArray() || !object.value("conflicts").toArray().isEmpty();
}

bool readPassword(const CalDavBackend::Record &record, QByteArray &bytes) {
    const QFileInfo path(record.passwordFile);
    Fd directory = openDirectory(path.path(), true);
    return path.isAbsolute() && QDir::cleanPath(record.passwordFile) == record.passwordFile && readAt(directory.value, QFile::encodeName(path.fileName()), bytes, 65536, nullptr, true);
}

bool isPasswordDestination(const CalDavBackend::Record &record, const Destination &target) {
    const QFileInfo password(record.passwordFile);
    if (!password.isAbsolute())
        return false;
    const auto parent = QFileInfo(password.path()).canonicalFilePath();
    if (parent.isEmpty())
        return false;
    if (QDir(parent).filePath(password.fileName()) == target.path)
        return true;
    struct stat credential{};
    return target.exists && stat(QFile::encodeName(password.absoluteFilePath()).constData(), &credential) == 0 && sameInode(credential, target.stamp);
}

bool writeExport(const QJsonObject &request, const Destination &target, QJsonObject &result, QString &error) {
    if (request.value("revision") != target.revision || request.value("replace").toBool() != target.exists) {
        error = "The destination changed or replacement was not confirmed. Choose the file again.";
        return false;
    }
    const auto p = paths(), cp = CalDavBackend::paths();
    Lease lease;
    if (!lease.acquire(p, error))
        return false;
    QJsonObject registry;
    if (!loadRegistry(p, registry, error))
        return false;
    const auto profiles = registry.value("profiles").toArray();
    if (profiles.size() > 1024) {
        error = "Too many calendars for one export.";
        return false;
    }
    Fd dataDirectory = openDirectory(p.data);
    struct stat data{};
    if (fstat(dataDirectory.value, &data) != 0 || data.st_uid != geteuid() || (data.st_mode & 0022)) {
        error = "Calendar data directory is missing or unsafe.";
        return false;
    }

    Config subscriptions;
    CalDavBackend::Config caldav;
    QString detail;
    Fd configDir = openDirectory(QFileInfo(p.config).path(), true);
    QByteArray configSnapshot, configIdentity;
    const bool configPresent   = present(p.config);
    const bool configTrusted   = !configPresent || readAt(configDir.value, "pimsync.conf", configSnapshot, MiB, &configIdentity);
    const auto configUnchanged = [&] {
        const auto currentDir = openDirectory(QFileInfo(p.config).path(), true);
        struct stat current{};
        return configTrusted && (configPresent
                                     ? (fstatat(currentDir.value, "pimsync.conf", &current, AT_SYMLINK_NOFOLLOW) == 0 && identity(current) == configIdentity)
                                     : !present(p.config));
    };
    const bool subscriptionsOk = configTrusted && loadConfig(p, subscriptions, detail) && subscriptions.original == configSnapshot && configUnchanged();
    const bool caldavOk        = configTrusted && CalDavBackend::loadConfig(cp, caldav, detail) && caldav.original == configSnapshot && configUnchanged();
    if (!caldavOk && target.exists) {
        error = "CalDAV settings could not be verified. Choose a new filename instead of replacing a file.";
        return false;
    }
    for (const auto &record : caldav.records) {
        if (isPasswordDestination(record, target)) {
            error = "The destination is a configured calendar password file.";
            return false;
        }
    }
    const auto state                = QFileInfo(p.state).path();
    const bool groupRecovery        = present(state + "/group-recovery") || present(state + "/group-resolution.json");
    const bool subscriptionRecovery = present(p.state + "/change.json");

    Zip zip(target.directory.value);
    if (!zip.start()) {
        error = "Could not create a private ZIP here; choose a filesystem that supports unnamed private files.";
        return false;
    }
    QJsonArray manifest, exported, skipped;
    qint64 total  = 0;
    int fileCount = 0;
    for (const auto &value : profiles) {
        const auto profile = value.toObject();
        const auto id = profile.value("id").toString(), type = profile.value("type").toString();
        const auto prefix = "calendars/" + id + '/';
        const QJsonObject summary{{"id", id}, {"name", profile.value("name")}};
        const auto skip = [&](const QString &reason) {
            auto item      = summary;
            item["reason"] = reason;
            skipped.append(item);
        };
        if (!CalDavBackend::conversionAllowed(cp, id, detail) || ((type == "synced" || type == "subscription") && (groupRecovery || subscriptionRecovery))) {
            skip("Calendar recovery is pending.");
            continue;
        }
        auto entry = profile;
        Payload payload;
        QString reason;
        if (type == "synced") {
            const auto found = std::find_if(caldav.records.cbegin(), caldav.records.cend(), [&](const auto &record) { return record.id == id; });
            if (!caldavOk || found == caldav.records.cend() || std::any_of(subscriptions.records.cbegin(), subscriptions.records.cend(), [&](const auto &record) { return record.id == id; })) {
                skip("Managed CalDAV connection is missing or invalid.");
                continue;
            }
            if (hasUnresolved(p, id) || present(p.data + '/' + id + "/.calendar-series-transaction.json")) {
                skip("Resolve synced calendar conflicts or recovery before exporting.");
                continue;
            }
            auto connection = *found;
            if (!CalDavBackend::validateConnection(connection, detail) || !readPassword(connection, payload.files["password"])) {
                skip("CalDAV settings or password file are missing, unsafe or unreadable. A valid password file is required for sync.");
                continue;
            }
            payload.size += payload.files["password"].size();
            if (request.value("refresh").toBool()) {
                {
                    Payload beforeRefresh;
                    if (!snapshot(p, dataDirectory.value, id, type, beforeRefresh, reason)) {
                        skip(reason);
                        continue;
                    }
                }
                if (!configUnchanged() || !CalDavBackend::syncRecord(cp, connection, detail)) {
                    skip("Refresh did not complete cleanly; check this calendar in Manage calendars.");
                    continue;
                }
                QByteArray currentPassword;
                if (!configUnchanged() || !readPassword(connection, currentPassword) || currentPassword != payload.files["password"]) {
                    skip("Connection settings or password changed during refresh.");
                    continue;
                }
            }
            entry["connection"] = QJsonObject{{"url", connection.url}, {"username", connection.username}, {"remoteId", connection.remoteId}, {"remoteHref", connection.remoteHref}, {"intervalSeconds", connection.interval}, {"password", prefix + "password"}};
        } else if (type == "subscription") {
            const auto found = std::find_if(subscriptions.records.cbegin(), subscriptions.records.cend(), [&](const auto &record) { return record.id == id; });
            if (!subscriptionsOk || found == subscriptions.records.cend() || std::any_of(caldav.records.cbegin(), caldav.records.cend(), [&](const auto &record) { return record.id == id; })) {
                skip("Managed subscription connection is missing or invalid.");
                continue;
            }
            entry["connection"] = QJsonObject{{"url", found->url}, {"intervalSeconds", found->interval}};
        }
        if (!snapshot(p, dataDirectory.value, id, type, payload, reason)) {
            skip(reason);
            continue;
        }
        if (total + payload.size > exportLimit || fileCount + payload.files.size() > 50000) {
            skip("Including this calendar would exceed the ZIP size or file-count limit.");
            continue;
        }
        QJsonArray files;
        for (auto it = payload.files.cbegin(); it != payload.files.cend(); ++it) {
            const auto member = prefix + it.key();
            if (!zip.add(member, it.value())) {
                result["skipped"] = skipped;
                error             = "Could not write the ZIP; no destination file was replaced.";
                return false;
            }
            files.append(member);
        }
        entry["files"] = files;
        manifest.append(entry);
        exported.append(summary);
        total += payload.size;
        fileCount += payload.files.size();
    }
    result["skipped"] = skipped;
    if (exported.isEmpty()) {
        error = "No calendars could be exported; no ZIP was written.";
        return false;
    }
    const QJsonDocument inventory(QJsonObject{{"format", "quickshell-calendar-export"}, {"version", 1}, {"calendars", manifest}});
    if (!zip.add("manifest.json", inventory.toJson()) || !zip.finish()) {
        error = "Could not finish the ZIP; no destination file was replaced.";
        return false;
    }
    Destination current;
    if (!inspect(request.value("url").toString(), current, detail) || current.revision != target.revision) {
        error = "The destination changed while exporting. No existing file was replaced.";
        return false;
    }
    if (!publish(zip, target, result, error))
        return false;
    result["destination"] = target.displayPath;
    result["exported"]    = exported;
    if (fsync(target.directory.value) != 0 && !result.contains("warning"))
        result["warning"] = "The ZIP was saved, but the destination could not confirm it was flushed to disk.";
    return true;
}
} // namespace

int run(const QStringList &arguments) {
    umask(0077);
    const struct rlimit noCore{0, 0};
    QFile input;
    QByteArray bytes;
    if (input.open(stdin, QIODevice::ReadOnly))
        bytes = input.readLine(16385);
    const auto request = QJsonDocument::fromJson(bytes).object();
    Destination target;
    QString error;
    QJsonObject result{{"exported", QJsonArray{}}, {"skipped", QJsonArray{}}};
    const bool probing = arguments == QStringList{"inspect"}, writing = arguments == QStringList{"write"};
    const bool valid = bytes.size() <= 16384 && request.value("url").isString() && ((probing && request.size() == 1) || (writing && request.size() == 4 && request.value("refresh").isBool() && request.value("replace").isBool() && request.value("revision").isString()));
    bool ok          = false;
    if (setrlimit(RLIMIT_CORE, &noCore) != 0)
        error = "Could not disable core dumps for a credential-bearing export.";
    else if (!valid)
        error = "Invalid ZIP export request.";
    else if (inspect(request.value("url").toString(), target, error)) {
        if (probing) {
            result = {{"destination", target.displayPath}, {"exists", target.exists}, {"revision", target.revision}};
            ok     = true;
        } else
            ok = writeExport(request, target, result, error);
    }
    result["ok"] = ok;
    if (!ok)
        result["message"] = error;
    std::cout << QJsonDocument(result).toJson(QJsonDocument::Compact).constData() << '\n';
    return ok ? 0 : 1;
}
} // namespace CalendarExport
