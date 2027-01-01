<p align="center">
<img src=".github/assets/banner.gif" width="2500">
</p>
<h3 align="center">cliq: Open source SSH and SFTP client for desktop and mobile</h3>
<br/>

<p>
  <a href="https://www.cliq.sh/docs/welcome"><img src="https://img.shields.io/badge/docs-cliq.sh-blue.svg" alt="Documentation"></a>
  <a href="https://github.com/cliq-ssh/cliq"><img src="https://img.shields.io/github/stars/cliq-ssh/cliq.svg?style=flat&logo=github&colorB=deeppink&label=stars" alt="Star on Github"></a>
  <a href="https://opensource.org/licenses/AGPL"><img src="https://img.shields.io/badge/license-AGPL-purple.svg" alt="License: AGPL"></a>
  <a href="https://i18n.cliq.sh/engage/cliq/"><img src="https://i18n.cliq.sh/widget/cliq/svg-badge.svg" alt="Weblate Project"></a>
</p>

# Documentation

You can find downloads, guides and all features on **[www.cliq.sh](https://www.cliq.sh/docs/welcome)**.

- [Download](https://www.cliq.sh/docs/install) cliq for your platform and learn how to install it.
- [Make your first connection](https://www.cliq.sh/docs/getting-started) to a host.
- [Host your own sync server](https://www.cliq.sh/docs/sync-server) to sync your devices.
- [Get help](https://www.cliq.sh/docs/help) or report a problem.

> [!IMPORTANT]
> cliq has no stable release yet. The current builds come from the
> [edge release](https://github.com/cliq-ssh/cliq/releases/tag/edge), which follows the latest
> development state. Expect bugs and changes between builds.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/static/img/features/terminal-dark.webp">
  <img src="docs/static/img/features/terminal-light.webp" alt="An SSH session in the cliq terminal">
</picture>

# What is cliq?

cliq is an open source SSH and SFTP client for macOS, Windows, Linux, iOS and Android. It keeps your
hosts, identities and keys in one place. If you want, it syncs them between your devices through a
server you host yourself.

# Features

- **[Terminal](https://www.cliq.sh/docs/features/terminal):** SSH sessions in a terminal built on
  [libghostty](https://github.com/ghostty-org/ghostty)
- **[SFTP](https://www.cliq.sh/docs/features/sftp):** browse, copy and move files, and edit remote
  files in your local apps. Switch a tab between SSH and SFTP at any time.
- **[Tabs and split view](https://www.cliq.sh/docs/features/tabs-and-split-view):** every session in
  its own tab, and several side by side on desktop.
  ([Multiple windows](https://www.cliq.sh/docs/features/multiple-windows) are experimental)
- **[Hosts](https://www.cliq.sh/docs/features/hosts):** group them, give them icons and colors, and
  check their fingerprints against known hosts.
- **[Identities and keys](https://www.cliq.sh/docs/features/identities-and-keys):** save a login once
  and reuse it on many hosts. Generate or import ED25519, ECDSA and RSA keys.
- **[Color schemes](https://www.cliq.sh/docs/features/terminal#color-schemes):** pick from the iTerm2
  Color Schemes collection or import your own, per host if you like.
- **[Shortcuts](https://www.cliq.sh/docs/features/shortcuts):** rebind any shortcut on desktop.
- **[Import and export](https://www.cliq.sh/docs/features/import-export):** save your data to a file,
  as a backup or to move it to another device.
- **[Sync](https://www.cliq.sh/docs/features/sync):** use your hosts, identities and keys on all
  your devices, encrypted on your device before they are uploaded.

# Platforms

| Platform | Status                                                       | Notes                                         |
|----------|--------------------------------------------------------------|-----------------------------------------------|
| macOS    | [Edge build](https://www.cliq.sh/docs/install/macos)         | Apple silicon only. Full and sandboxed build. |
| Windows  | [Edge build](https://www.cliq.sh/docs/install/windows)       | x64 and ARM64.                                |
| Linux    | [Edge build](https://www.cliq.sh/docs/install/linux)         | AppImage, deb and rpm, for x64 and ARM64.     |
| iOS      | TestFlight for selected testers                              | The App Store is planned.                     |
| Android  | No build yet                                                 | Google Play is planned.                       |

# Sync server

The sync server is a small, optional service. It stores your encrypted vault so all your devices
stay up to date.

Your vault is encrypted before it leaves your device, and logins use SRP, so the server never sees
your data or your password.

The [quickstart](https://www.cliq.sh/docs/sync-server/quickstart) shows how to run one with Docker
Compose.

> [!WARNING]
> Sync is still early and not reliable yet. Every sync uploads your whole vault and overwrites the
> previous copy, which means changes made on another device in the meantime can get lost.
> [Export your data](https://www.cliq.sh/docs/features/import-export) regularly as a backup.

# Translations

cliq is available in English, German and Polish. To translate it into your language, or to improve
a translation, join the project on [Weblate](https://i18n.cliq.sh/engage/cliq/).

<a href="https://i18n.cliq.sh/engage/cliq/">
<img src="https://i18n.cliq.sh/widget/cliq/multi-auto.svg" alt="Translation status" />
</a>

# Feedback and contributing

- Report bugs and request features on [GitHub Issues](https://github.com/cliq-ssh/cliq/issues).
  If something goes wrong, use **Copy error details** in cliq and paste them into the issue. You can
  also save the app's logs in **Settings › Logs** and attach them.
- Ask questions and share ideas in [GitHub Discussions](https://github.com/cliq-ssh/cliq/discussions).

This repository holds all parts of cliq:

| Folder                  | Contents                                             |
|-------------------------|------------------------------------------------------|
| [`frontend`](frontend/) | The app, built with Flutter.                         |
| [`backend`](backend/)   | The sync server.                                     |
| [`docs`](docs/)         | The website and documentation, built with Docusaurus. |

# License

cliq is licensed under the [GNU Affero General Public License v3.0](LICENSE).
