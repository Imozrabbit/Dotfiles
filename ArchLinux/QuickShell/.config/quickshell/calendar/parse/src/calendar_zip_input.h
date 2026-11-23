#pragma once

#include <QJsonObject>
#include <QMap>
#include <QStringList>

namespace CalendarZipImport {
struct Entry {
    QJsonObject profile, connection;
    QStringList files;
    QString skipReason;
};
struct Input {
    QString source, revision;
    QList<Entry> entries;
    QMap<QString, QString> stagedFiles;
};

int openDirectory(const QString &path, bool create = false);
bool validLocal(const QByteArray &bytes, const QString &id);
bool validIcs(const QByteArray &bytes);
bool strictId(const QString &id);
bool readZip(const QString &fileUrl, const QString &privateStage, Input &out, QString &error);
}
