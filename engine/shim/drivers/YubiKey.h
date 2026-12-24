// SPDX-License-Identifier: GPL-3.0-or-later
// Hardware keys aren't supported here. The engine only needs the type of a slot to be built.
#pragma once
#include <QMetaType>
#include <QPair>
#include <botan/secmem.h>

typedef QPair<unsigned int, int> YubiKeySlot;
Q_DECLARE_METATYPE(YubiKeySlot);
