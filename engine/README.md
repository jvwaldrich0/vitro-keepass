# The engine

`keepassxc/` is a part of the source of [KeePassXC](https://github.com/keepassxreboot/keepassxc) 2.8.0: `core`, `crypto`, `format`, `keys`, `streams` and `zxcvbn`. **Its files are byte for byte the ones of that release**, whose signature was checked. To check them again, or to change to a newer release:

```sh
curl -LO https://github.com/keepassxreboot/keepassxc/releases/download/2.8.0/keepassxc-2.8.0-src.tar.xz{,.sig}
gpg --verify keepassxc-2.8.0-src.tar.xz.sig    # KeePassXC Release, BF5A669F2272CF4324C1FDA8CFB4C2166397D0D2
tar xf keepassxc-2.8.0-src.tar.xz
for f in core crypto format keys streams; do diff -r keepassxc/$f keepassxc-2.8.0/src/$f; done; diff -r keepassxc/zxcvbn keepassxc-2.8.0/src/thirdparty/zxcvbn
```

Only `Only in keepassxc-2.8.0` lines should come out: what isn't needed was left there.

`shim/` stands in for what was left out: the settings (KeePassXC's own are never read), the resources, and hardware keys, which always answer that there are none.

`i18n/` has the messages of these files, from the translations of KeePassXC. The messages for its logs are compiled out, because some of them name entries.

License: GPL-2.0 or GPL-3.0 (`keepassxc/COPYING`). With the rest of the program, which is GPL-3.0-or-later, the whole is GPL-3.0.
