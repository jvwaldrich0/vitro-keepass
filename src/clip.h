// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <QDeadlineTimer>
#include <QObject>
#include <QTimer>
#include <QtQmlIntegration/qqmlintegration.h>

// What was copied, until it is cleared. It is marked as a secret, so that Klipper and others don't keep it.
class Clip : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    QML_UNCREATABLE("There is one, made by the program")
    Q_PROPERTY(int left READ left NOTIFY ticked) // seconds, 0 without anything
    Q_PROPERTY(int seconds READ seconds NOTIFY ticked) // it was given
    Q_PROPERTY(QString what READ what NOTIFY ticked) // the name of it, never the thing

public:
    explicit Clip(QObject *parent = nullptr);
    void copy(const QString &secret, const QString &what, int seconds);
    int left() const;
    int seconds() const { return m_seconds; }
    QString what() const { return m_what; }
    Q_INVOKABLE void clear();

Q_SIGNALS:
    void ticked();
    void copied();
    void cleared();

private:
    bool mine() const;

    QTimer m_timer;
    QDeadlineTimer m_until;
    QByteArray m_mark; // tells ours from what another program copied later
    QString m_what;
    int m_seconds = 0;
};
