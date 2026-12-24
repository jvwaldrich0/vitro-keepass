<div align="center">

<img src="data/icon.svg" alt="" width="96">

# Vitro KeePass

**Your KeePass vault in dark and light glass, for KDE Plasma 6. With the engine of KeePassXC inside.**

![KDE Plasma 6](https://img.shields.io/badge/KDE_Plasma-6-1D99F3?logo=kde&logoColor=white)
![Qt 6](https://img.shields.io/badge/Qt-6-41CD52?logo=qt&logoColor=white)
[![GPL-3.0-or-later](https://img.shields.io/badge/license-GPL--3.0--or--later-green)](LICENSE)

<a href="docs/demo.mp4"><img src="docs/demo.webp" alt="24-second tour: a vault is unlocked, an entry is found by typing, its password is copied and cleared from the clipboard, a new password is generated, the weak ones are listed, the window gets narrow, and the dark and light glass" width="100%"></a>

<img src="docs/dark.webp" alt="All entries in dark glass, with the open one beside the list" width="860">
<img src="docs/light.webp" alt="All entries in light glass" width="860">

</div>

Made to sit next to [Vitro](https://github.com/jvwaldrich0/vitro), [Vitro Tasks](https://github.com/jvwaldrich0/vitro-tasks) and [Vitro Connect](https://github.com/jvwaldrich0/vitro-connect). It works with any Plasma theme, and follows your colors and accent.

- **The same file**: opens and saves the KDBX vaults of KeePassXC and KeePass, with a password, a key file or both. You can go back at any time.
- **Find it as you type**, and copy with `Ctrl+C`. The clipboard is cleared after 15 seconds, and clipboard managers are asked not to keep it.
- **One-time codes** (TOTP) beside the password.
- **Generator** of letters or of words, with its strength.
- **What needs attention**: weak, repeated and expired passwords.
- **Groups, tags, notes, attachments and your own fields**, hidden or not.
- **Earlier versions** of each entry, and a bin.
- **It locks itself** after 5 minutes without use, with the screen and before the computer sleeps.
- **Another program changed the vault?** It reloads, and puts your changes together with the others if there are any.
- **Any width**: in a narrow window, the groups, the list and the open entry take turns.

## Your vault

Each change is saved at once, to a new file that only then takes the place of the old one. Before that, the old one is copied to `~/.local/share/vitro-keepass/backups/`: the last save, and the first of each of the last 14 days. If a vault can't be saved when it locks, an encrypted copy goes to `rescued/`, there too. All of them open with the password that the vault had at that time.

New vaults are KDBX 4 with AES-256 and Argon2d, tuned to take about a second on your computer, as KeePassXC makes them.

## Security

The cryptography and the reading and writing of vaults are **not mine**: they are the files of [KeePassXC 2.8.0](https://github.com/keepassxreboot/keepassxc), unchanged, in [`engine/`](engine/README.md). The rest is new code, **that nobody has audited**.

**What it protects from**

| | |
|---|---|
| Someone gets the file, or a backup | It is only as good as your password. The program tells its strength |
| Someone sits at your unlocked computer | It locks by itself, and nothing hidden shows before you ask |
| Clipboard history | Copies are marked as secret, and cleared if they are still there |
| Logs, crashes, other programs that read its memory | No secret and no name of an entry is printed, there are no core dumps, and other programs of your user can't attach to it. The QML debugger isn't built in |
| Titles of windows and screen readers | The title never says which vault or entry is open. Hidden passwords aren't read out |
| A vault made to harm you | Only `http` and `https` addresses open. Commands and files in addresses don't |

**What it doesn't**

- A program that runs as you can still log your keys, look at the screen, or read the clipboard while a password is there. Nothing on a desktop protects from that.
- While the vault is open, its passwords are in the memory of the program. Qt and QML make copies that can't be erased with certainty. Turn off or encrypt the swap.
- The names of the last vaults, and where their key files are, stay in `~/.config/vitro-keepass/`.

`tests/secrets.py` looks for sample passwords in what the program prints, says on D-Bus, writes and shows to screen readers.

### Dynamic Island

[Dynamic Island](https://github.com/jvwaldrich0/dynamic-island) can find an entry and have its password copied while the vault is open. The island only gets titles, usernames, sites and groups. It never gets the password: this program puts it in the clipboard. **It is off until you allow it in the preferences**, because any other program of your session could then ask for a copy the same way.

## Not here

These need more than could be done and tested well: browser integration, SSH agent, quick unlock, hardware keys as YubiKey, Auto-Type, importing from other formats, several vaults at once, choosing the icon of an entry, opening an attachment without saving it first. A vault that needs a hardware key doesn't open. KeePassXC has all of them, and works on the same file.

Vitro KeePass is not made by, affiliated with or supported by the KeePassXC Team or KeePass.

## Install

You need Qt 6.9 or later, KWindowSystem 6, KGuiAddons 6, Botan 3, zlib, CMake and a C++20 compiler. On Arch Linux:

```sh
sudo pacman -S --needed base-devel git cmake qt6-declarative qt6-svg qt6-tools kwindowsystem kguiaddons botan zlib
git clone https://github.com/jvwaldrich0/vitro-keepass
cd vitro-keepass
./install.sh
```

It installs for your user only, in `~/.local`, and doesn't become the program that opens `.kdbx` files. `./install.sh --remove` takes it out and leaves your vaults, backups and preferences.

## Keyboard

| Keys | |
|---|---|
| Any letter, `Ctrl+F` | Search. `user:`, `url:`, `tag:` and `group:` look in one place |
| `Ctrl+C`, `Ctrl+B`, `Ctrl+T` | Copy the password, the username, the one-time code |
| `Ctrl+U` | Open the website |
| `Enter`, `Ctrl+E`, `Delete` | Open, edit or delete the selected entry |
| `Ctrl+N`, `Ctrl+S` | New entry, save it |
| `Ctrl+G` | Generate a password |
| `Ctrl+1`, `Ctrl+2`, `Ctrl+3` | Everything, one-time codes, needs attention |
| `Ctrl+L` | Lock |
| `Ctrl+,` | Preferences |
| `Alt+Left` | Back, in a narrow window |
| `Ctrl+W`, `Ctrl+Q` | Close: it locks and ends, unless the preferences say otherwise |

## Status

Early, and developed on one machine: Arch Linux, Plasma 6.7, Qt 6.12. **Keep another copy of your vault while you try it.**

- Tested with `keepassxc-cli` 2.8.0 in both directions, with sample vaults only: passwords, key files, attachments, one-time codes, fields, groups.
- Tested on X11 and on Wayland (KWin) in virtual screens. The signals of the screen locker and of sleep were simulated; a real suspend wasn't tried.
- A vault of 5,000 entries opens, searches and lists its weak passwords without waits.
- The Passwords tab of Dynamic Island is in [a pull request](https://github.com/jvwaldrich0/dynamic-island/pull/49), not in a release yet. Tried with this program on X11 only.
- Not tried: vaults on network drives, and files saved by KeePass 2 for Windows or by phone apps.

The interface is in English, Portuguese and Spanish; the languages are in `i18n/`. To run the tests: `cmake --build build --target tst_vault && ctest --test-dir build`.

## License

[GPL-3.0-or-later](LICENSE) for this code. The engine is GPL-2.0 or GPL-3.0, so the program as a whole is GPL-3.0. See [AUTHORS](AUTHORS).
