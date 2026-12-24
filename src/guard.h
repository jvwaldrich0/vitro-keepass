// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <QObject>
#include <QTimer>

// Nobody else reads the memory of the program, and nothing of it goes to a file when it crashes. Before anything else.
void harden();

// Tells when the vault should be locked: nobody uses the window, the screen locks or the computer sleeps.
class Guard : public QObject
{
    Q_OBJECT

public:
    explicit Guard(QObject *parent = nullptr);
    void setMinutes(int minutes); // 0 is never
    void setWithScreen(bool on) { m_withScreen = on; }
    void used(); // counts again

Q_SIGNALS:
    void away();

protected:
    bool eventFilter(QObject *object, QEvent *event) override;

private Q_SLOTS:
    void screen(bool locked);
    void sleep(bool before);

private:
    QTimer m_idle{this};
    bool m_withScreen = true;
};
