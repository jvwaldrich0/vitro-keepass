// SPDX-License-Identifier: GPL-3.0-or-later
// The word list is inside of the program.
#pragma once
#include <QString>

class Resources
{
public:
    QString wordlistPath(const QString &name) const { return QStringLiteral(":/wordlists/") + name; }
};

inline const Resources *resources()
{
    static const Resources inside;
    return &inside;
}
