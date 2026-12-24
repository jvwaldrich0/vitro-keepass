// SPDX-License-Identifier: GPL-3.0-or-later
#include "guard.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QEvent>
#include <sys/prctl.h>
#include <sys/resource.h>

using namespace Qt::StringLiterals;

void harden()
{
#ifdef NDEBUG // a debugger needs what this takes away
    const rlimit none{0, 0};
    if (setrlimit(RLIMIT_CORE, &none) != 0 || prctl(PR_SET_DUMPABLE, 0) != 0)
        qWarning("The memory of the program couldn't be protected from other programs");
#endif
}

Guard::Guard(QObject *parent)
    : QObject(parent)
{
    m_idle.setSingleShot(true);
    connect(&m_idle, &QTimer::timeout, this, &Guard::away);
    QCoreApplication::instance()->installEventFilter(this);
    auto session = QDBusConnection::sessionBus();
    session.connect({}, u"/org/freedesktop/ScreenSaver"_s, u"org.freedesktop.ScreenSaver"_s, u"ActiveChanged"_s, this, SLOT(screen(bool)));
    session.connect({}, u"/ScreenSaver"_s, u"org.freedesktop.ScreenSaver"_s, u"ActiveChanged"_s, this, SLOT(screen(bool)));
    auto system = QDBusConnection::systemBus();
    system.connect(u"org.freedesktop.login1"_s, u"/org/freedesktop/login1"_s, u"org.freedesktop.login1.Manager"_s, u"PrepareForSleep"_s, this, SLOT(sleep(bool)));
}

void Guard::setMinutes(int minutes)
{
    m_idle.stop();
    m_idle.setInterval(minutes * 60'000);
    used();
}

void Guard::used()
{
    if (m_idle.interval() > 0)
        m_idle.start();
}

void Guard::screen(bool locked)
{
    if (locked && m_withScreen)
        Q_EMIT away();
}

void Guard::sleep(bool before)
{
    if (before && m_withScreen)
        Q_EMIT away();
}

bool Guard::eventFilter(QObject *object, QEvent *event)
{
    switch (event->type()) {
    case QEvent::KeyPress:
    case QEvent::MouseButtonPress:
    case QEvent::MouseMove:
    case QEvent::Wheel:
    case QEvent::TouchBegin:
        if (object->isWindowType())
            used();
        break;
    default:
        break;
    }
    return QObject::eventFilter(object, event);
}
