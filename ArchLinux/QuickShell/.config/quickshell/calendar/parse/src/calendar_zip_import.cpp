#include "calendar_zip_import.h"
#include "caldav.h"
#include "caldav_remote.h"
#include "calendar_zip_input.h"
#include "helper.h"
#include "removal_files.h"
#include "subscriptions.h"
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QRegularExpression>
#include <QSet>
#include <QTemporaryDir>
#include <QUrl>
#include <QUuid>
#include <cerrno>
#include <iostream>
#include <sys/resource.h>
#include <sys/stat.h>

namespace CalendarZipImport {
namespace {
using namespace SubscriptionBackend;
constexpr qint64 MiB        = 1024 * 1024;
constexpr qint64 frameLimit = 16 * MiB;

bool exists(const QString &path) {
    struct stat stamp{};
    return lstat(QFile::encodeName(path).constData(), &stamp) == 0 || (errno != ENOENT && errno != ENOTDIR);
}

struct State {
    const Paths sub = SubscriptionBackend::paths(), remote = CalDavBackend::paths();
    QJsonObject registry;
    QMap<QString, QJsonObject> profiles;
    QByteArray registryBytes;
    Config subs;
    CalDavBackend::Config dav;
    bool configsOk = false;

    QString registryPath() const { return sub.data + "/profiles.json"; }
    bool load(QString &error) {
        if (!loadRegistry(sub, registry, error) || !readFile(registryPath(), registryBytes, error) || QJsonDocument::fromJson(registryBytes).object() != registry) {
            error = "Calendar settings are unavailable or changed.";
            return false;
        }
        for (const auto &item : registry.value("profiles").toArray())
            profiles[item.toObject().value("id").toString()] = item.toObject();
        QString detail;
        configsOk = loadConfig(sub, subs, detail) && CalDavBackend::loadConfig(remote, dav, detail) && subs.original == dav.original;
        return true;
    }
    bool occupied(const QString &id) const {
        if (profiles.contains(id) || id == "profiles" || id == "holidays_fr")
            return true;
        const auto data = sub.data + '/' + id;
        const QStringList targetPaths{data, data + ".json", data + ".sync.json",
                                      sub.units + "/quickshell-calendar-caldav-" + id + ".timer",
                                      sub.units + "/timers.target.wants/quickshell-calendar-caldav-" + id + ".timer",
                                      QFileInfo(remote.state).path() + "/conflicts-" + id + ".json"};
        for (const auto &path : targetPaths)
            if (exists(path))
                return true;
        for (const auto &prefix : {"qs_caldav_", "qs_subscription_"})
            for (const auto &suffix : {"", "-wal", "-shm", "-journal"})
                if (exists(sub.status + '/' + prefix + id + ".status" + suffix))
                    return true;
        for (const auto &r : subs.records)
            if (r.id == id)
                return true;
        for (const auto &r : dav.records)
            if (r.id == id)
                return true;
        QString ignored;
        return !CalDavBackend::conversionAllowed(remote, id, ignored);
    }
    bool publish(const QJsonObject &profile, bool &published, QString &error) {
        const auto id = profile.value("id");
        QJsonArray profiles;
        bool found = false;
        for (const auto &item : registry.value("profiles").toArray()) {
            if (item.toObject().value("id") == id) {
                profiles.append(profile);
                found = true;
            } else
                profiles.append(item);
        }
        if (!found)
            profiles.append(profile);
        auto next        = registry;
        next["profiles"] = profiles;
        const auto bytes = QJsonDocument(next).toJson(QJsonDocument::Compact);
        if (bytes.size() > MiB) {
            error = "Calendar settings would exceed the size limit.";
            return false;
        }
        return replaceFile(registryPath(), registryBytes, bytes, error, &published);
    }
};

CalDavBackend::Record caldavRecord(const Entry &entry, const QString &id) {
    auto object  = entry.connection;
    object["id"] = id;
    return CalDavBackend::recordFromJson(object);
}

QString subscriptionIdentity(const Record &record) {
    auto url = QUrl(record.url).adjusted(QUrl::NormalizePathSegments);
    if (url.path().isEmpty())
        url.setPath("/");
    if ((url.scheme() == "https" && url.port() == 443) || (url.scheme() == "http" && url.port() == 80))
        url.setPort(-1);
    return QString::fromUtf8(url.toEncoded());
}

QString colorKey(const QString &color) {
    return (color.size() == 7 ? "#ff" + color.mid(1) : color).toLower();
}

QJsonObject classify(const State &state, const Entry &entry, const QSet<QString> &planned, QString &identity) {
    auto row      = entry.profile;
    const auto id = row.value("id").toString(), type = row.value("type").toString();
    const auto skip = [&](const QString &reason) {
        row["disposition"] = "skip";
        row["reason"]      = reason;
        return row;
    };
    if (!entry.skipReason.isEmpty())
        return skip(entry.skipReason);
    if (type == "synced" || type == "subscription") {
        if (!state.configsOk)
            return skip("Existing connection settings could not be verified.");
        QString existing, detail;
        QUrl origin;
        if (type == "synced") {
            auto target = caldavRecord(entry, id);
            if (!CalDavBackend::validIdentity(target) || !CalDavBackend::validateEndpoint(target, detail) || target.username.contains(':'))
                return skip("Archived CalDAV connection is invalid.");
            if (!CalDavBackend::zipConnectionAllowed(state.remote, target, detail))
                return skip("This remote calendar has pending ZIP restore recovery.");
            origin            = QUrl(target.url);
            const auto remote = CalDavBackend::remoteIdentity(target);
            identity          = "caldav:" + remote.section('\n', 0, 0);
            for (auto record : state.dav.records) {
                if (!CalDavBackend::validateEndpoint(record, detail))
                    continue;
                const auto key = CalDavBackend::remoteIdentity(record);
                if (key.section('\n', 0, 0) != remote.section('\n', 0, 0))
                    continue;
                if (key != remote || record.remoteId != target.remoteId || !existing.isEmpty())
                    return skip("Another managed connection may use this remote calendar.");
                existing = record.id;
            }
            const auto unmanaged = state.dav.prefix + state.dav.suffix;
            if (existing.isEmpty() && (CalDavBackend::hasManualCalDav(state.dav) || unmanaged.contains(CalDavBackend::quoted(target.url).toUtf8()) || unmanaged.contains(("url " + target.url).toUtf8())))
                return skip("Manual configuration may already manage this remote calendar.");
        } else {
            Record target{id, entry.connection.value("url").toString(), entry.connection.value("intervalSeconds").toInt()};
            if (!validateRecord(target, detail))
                return skip("Archived subscription settings are invalid.");
            origin         = QUrl(target.url);
            const auto url = subscriptionIdentity(target);
            identity       = "subscription:" + url;
            for (const auto &record : state.subs.records) {
                if (subscriptionIdentity(record) != url)
                    continue;
                if (!existing.isEmpty())
                    return skip("Several connections match this subscription.");
                existing = record.id;
            }
            if (existing.isEmpty() && (state.subs.prefix + state.subs.suffix).contains(CalDavBackend::quoted(target.url).toUtf8()))
                return skip("Manual configuration may already use this subscription.");
        }
        row["origin"] = origin.toString(QUrl::RemoveUserInfo | QUrl::RemovePath | QUrl::RemoveFragment | QUrl::RemoveQuery);
        if (!existing.isEmpty()) {
            const auto profile = state.profiles.value(existing);
            if (profile.value("type") != type)
                return skip("The matching connection has no verified calendar profile.");
            row["disposition"] = "duplicate";
            row["existingId"]  = existing;
            const auto current = profile.value("color").toString();
            if (colorKey(current) != colorKey(row.value("color").toString()))
                row["currentColor"] = current;
            row["reason"] = "This online connection is already managed.";
            return row;
        }
        if (planned.contains(identity))
            return skip("This online connection appears earlier in the ZIP.");
    }
    if (state.occupied(id)) {
        row["disposition"] = "id-conflict";
        row["reason"]      = "This calendar ID is already in use.";
    } else
        row["disposition"] = "restore";
    return row;
}

bool preview(const Input &zip, const State &state, QJsonArray &rows, QString &receipt) {
    QSet<QString> planned, colorTargets;
    for (const auto &entry : zip.entries) {
        QString identity;
        auto row               = classify(state, entry, planned, identity);
        const auto disposition = row.value("disposition");
        if ((disposition == "restore" || disposition == "id-conflict") && !identity.isEmpty())
            planned.insert(identity);
        if (row.contains("currentColor")) {
            const auto target = row.value("existingId").toString();
            if (colorTargets.contains(target))
                row.remove("currentColor");
            else
                colorTargets.insert(target);
        }
        rows.append(row);
    }
    receipt = revision(zip.revision.toLatin1() + '\n' + revision(state.registryBytes).toLatin1() + '\n' + revision(state.subs.original).toLatin1() + '\n' + revision(state.dav.original).toLatin1() + '\n' + QJsonDocument(rows).toJson(QJsonDocument::Compact));
    return QJsonDocument(rows).toJson(QJsonDocument::Compact).size() < frameLimit - 16384;
}

void send(const QJsonObject &frame) {
    std::cout << QJsonDocument(frame).toJson(QJsonDocument::Compact).constData() << '\n'
              << std::flush;
}
bool decisions(const QJsonArray &rows, const QJsonArray &choices, const State &state, QMap<QString, QJsonObject> &out) {
    for (const auto &value : choices) {
        const auto item = value.toObject();
        const auto id   = item.value("id").toString();
        if (!strictId(id) || out.contains(id))
            return false;
        out[id] = item;
    }
    QSet<QString> targets;
    for (const auto &value : rows)
        if (value.toObject().value("disposition") == "restore")
            targets.insert(value.toObject().value("id").toString());
    qsizetype used = 0;
    for (const auto &value : rows) {
        const auto row    = value.toObject();
        const auto id     = row.value("id").toString();
        const auto choice = out.value(id);
        if (row.value("disposition") == "id-conflict") {
            ++used;
            if (choice.size() == 2 && choice.value("action") == "skip")
                continue;
            const auto target = choice.value("newId").toString();
            if (choice.size() != 3 || choice.value("action") != "rename" || !strictId(target) || targets.contains(target) || state.occupied(target))
                return false;
            targets.insert(target);
        } else if (row.contains("currentColor") && !choice.isEmpty()) {
            ++used;
            if (choice.size() != 3 || choice.value("action") != "color" || (choice.value("choice") != "current" && choice.value("choice") != "imported"))
                return false;
        }
    }
    return used == out.size();
}

bool restoreLocal(State &state, const QJsonObject &profile, const QString &archiveId, const QByteArray &source, QString &error) {
    const auto id = profile.value("id").toString();
    auto document = QJsonDocument::fromJson(source).object();
    QSet<QString> used;
    for (const auto &other : state.profiles) {
        if (other.value("type") != "local")
            continue;
        QByteArray bytes;
        const auto path = state.sub.data + '/' + other.value("id").toString() + ".json";
        if (!readFile(path, bytes, error, true, 64 * MiB))
            return false;
        const auto previous = QJsonDocument::fromJson(bytes).object();
        if (!bytes.isEmpty() && !previous.value("events").isArray()) {
            error = "Could not verify existing local event keys.";
            return false;
        }
        for (const auto &value : previous.value("events").toArray())
            used.insert(value.toObject().value("uid").toString());
    }
    QJsonArray events;
    for (const auto &value : document.value("events").toArray()) {
        auto event          = value.toObject();
        const auto original = event.value("uid").toString();
        auto logical        = original.startsWith(archiveId + ':') ? original.mid(archiveId.size() + 1) : original;
        if (event.contains("ical")) {
            const auto raw    = event.value("ical").toString().toUtf8();
            const auto parsed = parseCalendar(raw.toStdString());
            if (raw.contains('\0') || !parsed.error.empty() || parsed.events.size() != 1) {
                error = "Retained event has invalid iCalendar data.";
                return false;
            }
            logical = QString::fromStdString(parsed.events.front().uid);
            if (original != logical && original != archiveId + ':' + logical) {
                error = "Retained event UID does not match its iCalendar data.";
                return false;
            }
        }
        const auto uid = id + ':' + logical;
        if (logical.isEmpty() || used.contains(uid)) {
            error = "Restored event keys collide.";
            return false;
        }
        used.insert(uid);
        event["uid"]        = uid;
        event["calendarId"] = id;
        events.append(event);
    }
    document["events"] = events;
    const auto bytes   = QJsonDocument(document).toJson(QJsonDocument::Compact);
    if (bytes.size() > 64 * MiB || !validLocal(bytes, id)) {
        error = "Restored calendar data is invalid or too large.";
        return false;
    }
    QTemporaryDir staging(state.sub.data + "/.zip-local-XXXXXX");
    const auto file = staging.path() + "/source", target = state.sub.data + '/' + id + ".json";
    QJsonObject original;
    if (!staging.isValid() || !writeFile(file, bytes, error, true) || !CalDavBackend::remoteFileStamp(file, original, error) || !CalendarRemoval::move(file, target, error))
        return false;
    bool published = false;
    const bool ok  = state.publish(profile, published, error);
    if (ok || published || error.contains("recovery files:"))
        return ok;
    QString cleanup;
    QJsonObject claimed;
    if (CalendarRemoval::move(target, file, cleanup) && CalDavBackend::remoteFileStamp(file, claimed, cleanup) && original.value("digest") == claimed.value("digest") && original.value("identity") == claimed.value("identity"))
        return false;
    if (exists(file) && !CalendarRemoval::move(file, target, cleanup)) {
        staging.setAutoRemove(false);
        error += " Recovery files: " + staging.path();
    }
    return false;
}

bool restoreSynced(QFile &control, const Input &zip, const Entry &entry, const QJsonObject &profile, QJsonObject &report, QString &error) {
    using namespace CalDavBackend;
    const auto archiveId = entry.profile.value("id").toString(), id = profile.value("id").toString();
    auto record         = caldavRecord(entry, id);
    record.passwordFile = zip.stagedFiles.value(entry.connection.value("password").toString());
    if (!validateConnection(record, error)) {
        error = "Archived CalDAV credential or connection is unsafe.";
        return false;
    }
    const auto prefix = "calendars/" + archiveId + "/resources/";
    QMap<QString, QByteArray> resources;
    qint64 total = 0;
    for (const auto &member : entry.files) {
        if (!member.startsWith(prefix))
            continue;
        QByteArray bytes;
        if (!readFile(zip.stagedFiles.value(member), bytes, error, false, 16 * MiB) || bytes.size() > 64 * MiB - total) {
            error = "Archived CalDAV resources exceed the safe review limit or changed.";
            return false;
        }
        total += bytes.size();
        const auto parsed = parseCalendar(bytes.toStdString());
        if (!parsed.error.empty() || parsed.events.size() != 1) {
            error = "Archived CalDAV resource is not one complete event or series.";
            return false;
        }
        resources[member.mid(prefix.size())] = std::move(bytes);
    }
    QJsonObject review;
    QJsonArray conflicts, choices;
    RemoteSnapshot snapshot;
    if (!snapshotRemote(record, snapshot, error, true) || !buildRemoteReview(record, resources, snapshot, review, conflicts, error, ReviewMode::ZipRestore))
        return false;
    for (;;) {
        if (choices.size() != conflicts.size()) {
            const auto token = QUuid::createUuid().toString(QUuid::Id128);
            const QJsonObject frame{{"type", "review"}, {"id", archiveId}, {"token", token}, {"conflicts", conflicts}, {"choices", choices}};
            if (QJsonDocument(frame).toJson(QJsonDocument::Compact).size() >= frameLimit) {
                error = "Too many differences to review safely.";
                return false;
            }
            send(frame);
            const auto bytes = control.readLine(frameLimit + 1);
            const auto reply = QJsonDocument::fromJson(bytes).object();
            if (bytes.size() > frameLimit || reply.value("token") != token || reply.value("type") != "choice") {
                error = "CalDAV review was interrupted.";
                return false;
            }
            if (reply.size() == 3 && reply.value("skip") == true) {
                error = "CalDAV review skipped.";
                return false;
            }
            if (reply.size() != 3 || !reply.value("choices").isArray()) {
                error = "Invalid CalDAV review response.";
                return false;
            }
            choices = reply.value("choices").toArray();
            QMap<QString, QByteArray> selected;
            if (!projectRemoteSources(id, review, choices, selected, error, ReviewMode::ZipRestore))
                return false;
        }
        Lease lease;
        State state;
        QString identity;
        if (!lease.acquire(state.sub, error) || !state.load(error))
            return false;
        const auto allowed = classify(state, entry, {}, identity).value("disposition");
        if (state.occupied(id) || (allowed != "restore" && allowed != "id-conflict")) {
            error = "The CalDAV destination or connection changed before import.";
            return false;
        }
        RemoteSnapshot fresh;
        if (!snapshotRemote(record, fresh, error, true))
            return false;
        if (fresh.homeHref != snapshot.homeHref) {
            error = "The remote account changed; no events uploaded.";
            return false;
        }
        if (fresh.fingerprint != snapshot.fingerprint) {
            const auto previousMatches = review.value("matched").toArray();
            if (!buildRemoteReview(record, resources, fresh, review, conflicts, error, ReviewMode::ZipRestore))
                return false;
            QSet<QString> matched;
            for (const auto &match : review.value("matched").toArray())
                matched.insert(match.toString());
            for (const auto &match : previousMatches)
                if (!matched.contains(match.toString())) {
                    error = "A matching server event disappeared during review; no events uploaded.";
                    return false;
                }
            QJsonArray retained;
            for (const auto &item : choices)
                for (const auto &conflict : conflicts)
                    if (item.toObject().value("uid") == conflict.toObject().value("uid") && item.toObject().value("revision") == conflict.toObject().value("revision")) {
                        retained.append(item);
                        break;
                    }
            choices  = retained;
            snapshot = fresh;
            if (choices.size() != conflicts.size())
                continue;
        }
        QJsonObject result;
        const bool ok = commitZipAttachment(state.remote, profile, record, fresh, review, choices, result, error);
        if (result.contains("recoveryPaths"))
            report["recoveryPaths"] = result.value("recoveryPaths");
        if (result.value("remoteWriteAttempted").toBool()) {
            report["outcome"] = "sync-uncertain";
            error             = "Server changes may already have occurred. Calendar restore did not finish.";
        }
        if (result.value("localRecovery").toBool())
            error += " Local recovery files: see report.";
        return ok;
    }
}

bool restoreZip(QFile &control, const QJsonObject &request, QString &error) {
    const auto p   = SubscriptionBackend::paths();
    const int data = openDirectory(p.data);
    struct stat stamp{};
    const bool safe = fstat(data, &stamp) == 0 && stamp.st_uid == geteuid() && !(stamp.st_mode & 0022);
    if (data >= 0)
        close(data);
    if (!safe) {
        error = "Calendar data directory is unavailable or unsafe.";
        return false;
    }
    QTemporaryDir staging(p.data + "/.zip-import-XXXXXX");
    Input zip;
    if (!staging.isValid()) {
        error = "Could not create private restore staging.";
        return false;
    }
    if (!readZip(request.value("url").toString(), staging.path(), zip, error))
        return false;
    QJsonArray rows;
    QMap<QString, QJsonObject> choices;
    {
        Lease lease;
        State state;
        QString receipt;
        if (!lease.acquire(p, error) || !state.load(error))
            return false;
        if (!preview(zip, state, rows, receipt) || receipt != request.value("revision") || !decisions(rows, request.value("decisions").toArray(), state, choices)) {
            error = "ZIP, calendar settings, or choices changed; preview the backup again.";
            return false;
        }
    }
    for (qsizetype i = 0; i < zip.entries.size(); ++i) {
        const auto &entry   = zip.entries[i];
        const auto approved = rows[i].toObject();
        const auto id = entry.profile.value("id").toString(), type = entry.profile.value("type").toString();
        const auto choice = choices.value(id);
        const auto target = choice.value("action") == "rename" ? choice.value("newId").toString() : id;
        auto profile      = entry.profile;
        profile["id"]     = target;
        QJsonObject report{{"type", "calendar"}, {"id", id}, {"name", profile.value("name")}, {"outcome", "skipped"}};
        QString detail;
        if (approved.value("disposition") == "skip" || choice.value("action") == "skip") {
            detail = choice.value("action") == "skip" ? QString("Calendar ID conflict skipped.") : approved.value("reason").toString();
        } else if (type == "synced" && approved.value("disposition") != "duplicate") {
            if (restoreSynced(control, zip, entry, profile, report, detail)) {
                report["outcome"]    = "imported";
                report["restoredId"] = target;
            }
        } else {
            Lease lease;
            State state;
            QString identity;
            if (lease.acquire(p, detail) && state.load(detail)) {
                const auto fresh = classify(state, entry, {}, identity);
                if (approved.value("disposition") == "duplicate") {
                    if (fresh != approved)
                        detail = "The existing connection changed; preview again.";
                    else if (choice.value("choice") == "imported") {
                        auto existing     = state.profiles.value(approved.value("existingId").toString());
                        existing["color"] = profile.value("color");
                        bool published    = false;
                        if (state.publish(existing, published, detail))
                            report["outcome"] = "color-updated";
                    } else
                        detail = approved.value("reason").toString();
                } else if (state.occupied(target) || fresh.value("disposition") == "duplicate" || fresh.value("disposition") == "skip") {
                    detail = "Calendar destination or connection changed; preview again.";
                } else {
                    QByteArray bytes;
                    const auto prefix = "calendars/" + id + '/';
                    bool ok           = false;
                    if (type == "local")
                        ok = readFile(zip.stagedFiles.value(prefix + "data.json"), bytes, detail, false, 64 * MiB) && restoreLocal(state, profile, id, bytes, detail);
                    else if (type == "imported")
                        ok = readFile(zip.stagedFiles.value(prefix + "source.ics"), bytes, detail, false, 16 * MiB) && installImportedLocked(p, profile, bytes, detail);
                    else if (type == "subscription") {
                        const Record record{target, entry.connection.value("url").toString(), entry.connection.value("intervalSeconds").toInt()};
                        ok = restoreSubscriptionLocked(p, profile, record, detail);
                    }
                    if (ok) {
                        report["outcome"]    = "imported";
                        report["restoredId"] = target;
                    }
                }
            }
        }
        if (!detail.isEmpty())
            report["reason"] = detail;
        send(report);
        if (detail.contains("recovery files:", Qt::CaseInsensitive)) {
            error = "Restore paused. Inspect the reported recovery files before retrying.";
            return false;
        }
    }
    return true;
}
}

int run(const QStringList &arguments) {
    umask(0077);
    const struct rlimit noCore{0, 0};
    QFile input;
    const bool restoring = arguments == QStringList{"restore"};
    const auto limit     = restoring ? 512 * 1024 : 16384;
    const auto bytes     = input.open(stdin, QIODevice::ReadOnly) ? input.readLine(limit + 1) : QByteArray{};
    const auto request   = QJsonDocument::fromJson(bytes).object();
    Input zip;
    QString error;
    if (setrlimit(RLIMIT_CORE, &noCore) != 0)
        error = "Could not protect credential-bearing process memory.";
    else if ((!restoring && arguments != QStringList{"inspect"}) || bytes.size() > limit || !request.value("url").isString() || (restoring ? (request.size() != 3 || !request.value("revision").isString() || !request.value("decisions").isArray()) : request.size() != 1))
        error = "Invalid ZIP import request.";
    else if (restoring && restoreZip(input, request, error)) {
        send({{"type", "done"}, {"ok", true}});
        return 0;
    } else if (!restoring && readZip(request.value("url").toString(), {}, zip, error)) {
        State state;
        QJsonArray entries;
        QString receipt;
        if (state.load(error) && preview(zip, state, entries, receipt)) {
            send({{"ok", true}, {"source", zip.source}, {"revision", receipt}, {"entries", entries}});
            return 0;
        }
        if (error.isEmpty())
            error = "ZIP preview is too large.";
    }
    auto reply = QJsonObject{{"ok", false}, {"message", error}};
    if (restoring)
        reply["type"] = "done";
    send(reply);
    return 1;
}
}
