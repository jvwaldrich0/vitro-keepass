// SPDX-License-Identifier: GPL-3.0-or-later
// Instead of the settings of KeePassXC, whose file belongs to KeePassXC: every option that the engine
// looks at is off, and nothing is read or written.
#pragma once
#include <QVariant>

class Config
{
public:
    enum ConfigKey {
        AutoTypeEntryTitleMatch,
        AutoTypeEntryURLMatch,
        UseGroupIconOnEntryCreation,
        PasswordGenerator_LowerCase,
        PasswordGenerator_UpperCase,
        PasswordGenerator_Numbers,
        PasswordGenerator_EASCII,
        PasswordGenerator_AdvancedMode,
        PasswordGenerator_SpecialChars,
        PasswordGenerator_AdditionalChars,
        PasswordGenerator_Braces,
        PasswordGenerator_Punctuation,
        PasswordGenerator_Quotes,
        PasswordGenerator_Dashes,
        PasswordGenerator_Math,
        PasswordGenerator_Logograms,
        PasswordGenerator_ExcludedChars,
        PasswordGenerator_ExcludeAlike,
        PasswordGenerator_EnsureEvery,
        PasswordGenerator_Length,
    };
    QVariant get(ConfigKey) const { return {}; }
};

inline const Config *config()
{
    static const Config none;
    return &none;
}
