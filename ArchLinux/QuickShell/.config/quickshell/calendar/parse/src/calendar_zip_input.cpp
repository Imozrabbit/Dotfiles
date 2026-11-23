#include "calendar_zip_input.h"
#include "helper.h"
#include "recurrence.h"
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
#include <archive.h>
#include <archive_entry.h>
#include <cerrno>
#include <cmath>
#include <fcntl.h>
#include <memory>
#include <sys/stat.h>
#include <unistd.h>

namespace CalendarZipImport {
namespace {
constexpr qint64 MiB          = 1024 * 1024;
constexpr auto invalidArchive = "ZIP is corrupt, unsafe, or not a supported Calendar backup.";
struct Fd {
    int value;
    ~Fd() {
        if (value >= 0)
            close(value);
    }
};
bool sameFile(const struct stat &a, const struct stat &b) {
    return a.st_dev == b.st_dev && a.st_ino == b.st_ino && a.st_size == b.st_size && a.st_mode == b.st_mode && a.st_uid == b.st_uid && a.st_nlink == b.st_nlink && a.st_mtim.tv_sec == b.st_mtim.tv_sec && a.st_mtim.tv_nsec == b.st_mtim.tv_nsec && a.st_ctim.tv_sec == b.st_ctim.tv_sec && a.st_ctim.tv_nsec == b.st_ctim.tv_nsec;
}
bool keys(const QJsonObject &object, std::initializer_list<const char *> names) {
    if (object.size() != qsizetype(names.size()))
        return false;
    for (const auto *name : names)
        if (!object.contains(name))
            return false;
    return true;
}
bool text(const QJsonValue &value, qsizetype max) {
    return value.isString() && !value.toString().isEmpty() && value.toString().size() <= max && !value.toString().contains(QRegularExpression("[\\x00-\\x1f\\x7f]"));
}
bool interval(const QJsonValue &value) { return value.isDouble() && value.toInt(-1) >= 300; }

bool inventory(const QJsonObject &manifest, const QMap<QString, qint64> &members, Input &out) {
    const auto rows = manifest.value("calendars").toArray();
    if (!keys(manifest, {"format", "version", "calendars"}) || manifest.value("format") != "quickshell-calendar-export" || manifest.value("version") != 1 || rows.isEmpty() || rows.size() > 1024)
        return false;
    QSet<QString> ids, seen;
    for (const auto &value : rows) {
        auto profile  = value.toObject();
        const auto id = profile.value("id").toString(), type = profile.value("type").toString();
        const auto files      = profile.take("files");
        const auto connection = profile.take("connection");
        const auto online     = type == "synced" || type == "subscription";
        if (!strictId(id) || ids.contains(id) || !SubscriptionBackend::validProfile(profile) || !files.isArray() || (online ? !connection.isObject() : !connection.isUndefined()))
            return false;
        ids.insert(id);
        Entry entry{profile, connection.toObject(), {}, {}};
        const auto prefix         = "calendars/" + id + '/';
        const auto passwordMember = prefix + "password";
        int resources             = 0;
        qint64 size               = 0;
        for (const auto &file : files.toArray()) {
            const auto name = file.toString();
            if (!name.startsWith(prefix) || seen.contains(name) || !members.contains(name))
                return false;
            const auto relative = name.mid(prefix.size());
            if (relative.startsWith("resources/") && online) {
                if (++resources > 10000)
                    return false;
            } else if ((type != "local" || relative != "data.json") && (type != "imported" || relative != "source.ics") && (type != "synced" || relative != "password"))
                return false;
            size += members.value(name);
            if (size > 128 * MiB)
                return false;
            seen.insert(name);
            entry.files.append(name);
        }
        const auto &c = entry.connection;
        if (!online && entry.files.size() != 1)
            return false;
        if (type == "synced" && (!keys(c, {"url", "username", "remoteId", "remoteHref", "intervalSeconds", "password"}) || c.value("password") != passwordMember || !entry.files.contains(passwordMember)))
            return false;
        if (type == "subscription" && !keys(c, {"url", "intervalSeconds"}))
            return false;
        if (online && (!text(c.value("url"), 8192) || !interval(c.value("intervalSeconds")) || (type == "synced" && (!text(c.value("username"), 512) || !text(c.value("remoteId"), 1024) || !text(c.value("remoteHref"), 8192) || members.value(passwordMember) == 0))))
            entry.skipReason = "Online settings or credential are invalid.";
        out.entries.append(entry);
    }
    return seen.size() == members.size();
}
}

int openDirectory(const QString &path, bool create) {
    if (!path.startsWith('/') || path != QDir::cleanPath(path) || path.contains(QRegularExpression("[\\x00-\\x1f\\x7f]")))
        return -1;
    Fd fd{open("/", O_RDONLY | O_DIRECTORY | O_CLOEXEC)};
    for (const auto &part : path.split('/', Qt::SkipEmptyParts)) {
        if (fd.value < 0)
            return -1;
        const auto name = QFile::encodeName(part);
        int next        = openat(fd.value, name.constData(), O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
        if (next < 0 && errno == ENOENT && create) {
            if (mkdirat(fd.value, name.constData(), 0700) != 0 && errno != EEXIST)
                return -1;
            next = openat(fd.value, name.constData(), O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
        }
        struct stat stamp{};
        if (fstat(next, &stamp) != 0 || (stamp.st_uid != 0 && stamp.st_uid != geteuid()) || ((stamp.st_mode & 0022) && !(stamp.st_mode & S_ISVTX))) {
            if (next >= 0)
                close(next);
            return -1;
        }
        close(fd.value);
        fd.value = next;
    }
    const int result = fd.value;
    fd.value         = -1;
    return result;
}

bool strictId(const QString &id) {
    return QRegularExpression("\\A[a-z0-9][a-z0-9_-]{0,127}\\z").match(id).hasMatch();
}

bool validIcs(const QByteArray &bytes) {
    return parseCalendar(std::string_view(bytes.constData(), size_t(bytes.size()))).error.empty();
}

bool validLocal(const QByteArray &bytes, const QString &id) {
    const auto document = QJsonDocument::fromJson(bytes).object();
    const auto version  = document.value("version");
    if (document.size() != 2 || (version != 1 && version != 2 && version != 3) || !document.value("events").isArray())
        return false;
    QSet<QString> uids;
    QString error;
    for (const auto &value : document.value("events").toArray()) {
        const auto event = value.toObject();
        const auto uid   = event.value("uid").toString();
        if (uids.contains(uid) || event.value("calendarId") != id || !event.value("reminders").isArray() || !validateRecurrenceMaster(event, error))
            return false;
        for (const auto *key : {"title", "description", "location"})
            if (!event.value(key).isString())
                return false;
        int fieldCount = 9;
        for (const auto *key : {"recurrence", "timezone"}) {
            if (event.contains(key)) {
                if (version == 1 || (QString::fromLatin1(key) == "timezone" && event.value(key).toString().isEmpty()))
                    return false;
                ++fieldCount;
            }
        }
        if (event.contains("readOnly")) {
            if (version != 3 || event.value("readOnly") != true)
                return false;
            ++fieldCount;
        }
        if (event.contains("ical")) {
            if (event.value("readOnly") != true || event.contains("timezone") || event.value("ical").toString().size() > 16 * MiB)
                return false;
            ++fieldCount;
        }
        if (event.size() != fieldCount)
            return false;
        QSet<double> minutes;
        for (const auto &value : event.value("reminders").toArray()) {
            const auto reminder = value.toObject();
            const auto count    = reminder.value("minutesBefore").toDouble(-1);
            if (reminder.size() != 1 || count < 0 || count > 9007199254740991.0 || std::floor(count) != count || minutes.contains(count))
                return false;
            minutes.insert(count);
        }
        uids.insert(uid);
    }
    return true;
}

bool readZip(const QString &fileUrl, const QString &privateStage, Input &out, QString &error) {
    out = {};
    const QUrl url(fileUrl, QUrl::StrictMode);
    const auto path = url.toLocalFile();
    const QFileInfo info(path);
    error = "Choose an owned local ZIP file, not a link or special file.";
    if (!url.isValid() || !url.isLocalFile() || !url.authority().isEmpty() || url.hasQuery() || url.hasFragment() || !path.startsWith('/') || path != QDir::cleanPath(path) || !path.endsWith(".zip", Qt::CaseInsensitive) || path.contains(QRegularExpression("[\\x00-\\x1f\\x7f]")))
        return false;
    Fd directory{openDirectory(info.path())};
    const auto name = QFile::encodeName(info.fileName());
    struct stat before{}, current{};
    if (fstatat(directory.value, name.constData(), &before, AT_SYMLINK_NOFOLLOW) != 0 || !S_ISREG(before.st_mode) || before.st_uid != geteuid() || before.st_nlink != 1 || (before.st_mode & 0022))
        return false;
    Fd file{openat(directory.value, name.constData(), O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)};
    if (fstat(file.value, &current) != 0 || !sameFile(before, current))
        return false;
    if (before.st_size < 0 || before.st_size > 640 * MiB) {
        error = "ZIP exceeds the input size limit.";
        return false;
    }
    error = invalidArchive;
    std::unique_ptr<archive, decltype(&archive_read_free)> zip(archive_read_new(), archive_read_free);
    if (!zip || archive_read_support_format_zip_seekable(zip.get()) != ARCHIVE_OK || archive_read_open_fd(zip.get(), file.value, 65536) != ARCHIVE_OK)
        return false;
    QMap<QString, qint64> members;
    QSet<QString> invalid;
    QJsonObject manifest;
    bool foundManifest    = false;
    qint64 total          = 0;
    archive_entry *header = nullptr;
    char chunk[65536];
    const QRegularExpression layout("\\Acalendars/([a-z0-9][a-z0-9_-]{0,127})/(data\\.json|source\\.ics|password|resources/[^./][^/]*\\.ics)\\z");
    const QRegularExpression unsafe("[\\\\:\\x00-\\x1f\\x7f]");
    int next;
    while ((next = archive_read_next_header(zip.get(), &header)) == ARCHIVE_OK) {
        const QByteArray raw(archive_entry_pathname_utf8(header));
        const auto member     = QString::fromUtf8(raw);
        const bool isManifest = member == "manifest.json";
        const auto match      = layout.match(member);
        if (raw.isEmpty() || member.toUtf8() != raw || member.contains(unsafe) || raw.size() > 405 || (isManifest ? foundManifest : (!match.hasMatch() || members.contains(member) || members.size() >= 50000)) || archive_entry_filetype(header) != AE_IFREG || archive_entry_symlink(header) || archive_entry_hardlink(header) || archive_entry_is_encrypted(header) != 0 || !archive_entry_size_is_set(header))
            return false;
        const auto id = match.captured(1), relative = match.captured(2);
        const auto size    = archive_entry_size(header);
        const qint64 limit = isManifest || relative == "data.json" ? 64 * MiB : relative == "password" ? 65536
                                                                                                       : 16 * MiB;
        if (size < 0 || size > limit || (!isManifest && size > 512 * MiB - total))
            return false;
        QByteArray bytes;
        la_ssize_t got;
        while ((got = archive_read_data(zip.get(), chunk, sizeof(chunk))) > 0) {
            if (got > size - bytes.size())
                return false;
            bytes.append(chunk, got);
        }
        if (got < 0 || bytes.size() != size)
            return false;
        if (isManifest) {
            manifest      = QJsonDocument::fromJson(bytes).object();
            foundManifest = true;
            continue;
        }
        total += size;
        members[member] = size;
        if ((relative == "data.json" && !validLocal(bytes, id)) || (relative.endsWith(".ics") && (bytes.contains('\0') || !validIcs(bytes))))
            invalid.insert(id);
        if (!privateStage.isEmpty()) {
            const auto staged = privateStage + '/' + QString::number(members.size());
            QString detail;
            if (!SubscriptionBackend::writeFile(staged, bytes, detail, true)) {
                error = "Could not stage the validated ZIP privately.";
                return false;
            }
            out.stagedFiles[member] = staged;
        }
    }
    if (next != ARCHIVE_EOF || archive_read_close(zip.get()) != ARCHIVE_OK || !foundManifest || !inventory(manifest, members, out))
        return false;
    for (auto &entry : out.entries)
        if (invalid.contains(entry.profile.value("id").toString()))
            entry.skipReason = "Archived calendar data is invalid.";
    QCryptographicHash hash(QCryptographicHash::Sha256);
    for (qint64 offset = 0; offset < before.st_size;) {
        const auto got = pread(file.value, chunk, size_t(qMin<qint64>(sizeof(chunk), before.st_size - offset)), offset);
        if (got < 0 && errno == EINTR)
            continue;
        if (got <= 0)
            return false;
        hash.addData(QByteArrayView(chunk, got));
        offset += got;
    }
    Fd latest{openDirectory(info.path())};
    if (fstat(file.value, &current) != 0 || !sameFile(before, current) || fstatat(latest.value, name.constData(), &current, AT_SYMLINK_NOFOLLOW) != 0 || !sameFile(before, current)) {
        error = "ZIP changed while reading; choose it again.";
        return false;
    }
    out.source = path;
    hash.addData(QByteArray::number(qulonglong(before.st_dev)) + ':' + QByteArray::number(qulonglong(before.st_ino)) + ':' + QByteArray::number(qlonglong(before.st_mtim.tv_sec)) + ':' + QByteArray::number(qlonglong(before.st_mtim.tv_nsec)) + ':' + QByteArray::number(qlonglong(before.st_ctim.tv_sec)) + ':' + QByteArray::number(qlonglong(before.st_ctim.tv_nsec)));
    out.revision = QString::fromLatin1(hash.result().toHex());
    error.clear();
    return true;
}
}
