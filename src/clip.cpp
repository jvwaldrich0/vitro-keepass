// SPDX-License-Identifier: GPL-3.0-or-later
#include "clip.h"

#include <KSystemClipboard>
#include <QMimeData>
#include <QUuid>

using namespace Qt::StringLiterals;

namespace
{
const QString markType = u"application/x-vitro-keepass"_s;
}

Clip::Clip(QObject *parent)
    : QObject(parent)
{
    m_timer.setInterval(250);
    connect(&m_timer, &QTimer::timeout, this, [this] {
        if (m_until.hasExpired())
            clear();
        else
            Q_EMIT ticked();
    });
}

int Clip::left() const
{
    return m_mark.isEmpty() ? 0 : int((m_until.remainingTime() + 999) / 1000);
}

void Clip::copy(const QString &secret, const QString &what, int seconds)
{
    m_mark = QUuid::createUuid().toByteArray();
    m_what = what;
    m_seconds = seconds;
    m_until.setRemainingTime(seconds * 1000);
    auto *data = new QMimeData;
    data->setText(secret);
    data->setData(u"x-kde-passwordManagerHint"_s, "secret");
    data->setData(markType, m_mark);
    // on Wayland this one also works without the focus, for the island
    KSystemClipboard::instance()->setMimeData(data, QClipboard::Clipboard);
    m_timer.start();
    Q_EMIT ticked();
    Q_EMIT copied();
}

bool Clip::mine() const
{
    const QMimeData *data = KSystemClipboard::instance()->mimeData(QClipboard::Clipboard);
    return data && !m_mark.isEmpty() && data->data(markType) == m_mark;
}

void Clip::clear()
{
    if (m_mark.isEmpty())
        return;
    const bool there = mine();
    if (there)
        KSystemClipboard::instance()->clear(QClipboard::Clipboard);
    m_timer.stop();
    m_mark.clear();
    m_what.clear();
    Q_EMIT ticked();
    if (there) // else something else was copied, and stays
        Q_EMIT cleared();
}
