// SPDX-License-Identifier: GPL-3.0-or-later
#include "keys/ChallengeResponseKey.h"

#include <QCoreApplication>

QUuid ChallengeResponseKey::UUID("e092495c-e77d-498b-84a1-05ae0d955508"); // the one of KeePassXC

ChallengeResponseKey::ChallengeResponseKey(YubiKeySlot slot)
    : Key(UUID)
    , m_keySlot(slot)
{
}
QByteArray ChallengeResponseKey::rawKey() const { return {}; }
void ChallengeResponseKey::setRawKey(const QByteArray &) {}
YubiKeySlot ChallengeResponseKey::slotData() const { return m_keySlot; }
QString ChallengeResponseKey::error() const { return QCoreApplication::translate("ChallengeResponseKey", "Hardware keys aren't supported"); }
bool ChallengeResponseKey::challenge(const QByteArray &) { return false; }
QByteArray ChallengeResponseKey::serialize() const { return {}; }
void ChallengeResponseKey::deserialize(const QByteArray &) {}
