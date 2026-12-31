---
sidebar_position: 1
---

# Terminal

Connecting to a host over SSH opens a terminal session in a new tab. The terminal is built on
[libghostty](https://github.com/ghostty-org/ghostty), the core of the Ghostty terminal emulator.

![An SSH session in the cliq terminal](/img/screenshots/terminal.webp)

## Local terminal

:::note
Desktop only, and not in the [sandboxed macOS build](/docs/install/macos#which-version-to-choose).
:::

A local terminal runs a shell on your own computer, in a tab next to your SSH sessions. Open one
from the new tab page.

By default it starts your system's default shell. To use another one, set **Local shell** in
**Settings › Terminal & SFTP**.

## Settings

**Settings › Terminal & SFTP** holds the terminal settings:

| Setting                         | What it does                                                         |
|---------------------------------|----------------------------------------------------------------------|
| Default color scheme            | The [color scheme](#color-schemes) of new sessions. |
| Default font family and size    | The font of new sessions.                                            |
| Cursor shape                    | Block, hollow block, bar or underline.                               |
| Cursor blink interval (ms)      | How fast the cursor blinks.                                          |
| Cursor blink timeout (s)        | How long without input before the cursor stops blinking. `0` keeps it blinking. |
| Scrollback                      | How many lines you can scroll back. More lines use more memory.      |
| Bell sound                      | Whether the terminal bell makes a sound.                             |

You can override the color scheme and font for a single host. See
[Hosts](./hosts.md#appearance-per-host).

## Color schemes

Manage color schemes in **Settings › Terminal & SFTP**. **Default color scheme** applies to all
sessions, unless a [host overrides it](./hosts.md#appearance-per-host).

There are three ways to get more color schemes:

- **Browse** the [iTerm2 Color Schemes](https://iterm2colorschemes.com/) collection and add any of
  them. cliq ships them through our own package,
  [iterm2_color_schemes_dart](https://github.com/cliq-ssh/iterm2_color_schemes_dart), which you can
  also use in your own Dart and Flutter projects.
- **Import** a theme file from Windows Terminal (`.json`) or kitty (`.conf`).
- **Add** your own: give it a label and set each color, from the background and cursor to the 16
  terminal colors.

![The color scheme browser with a preview of the selected scheme](/img/screenshots/color-scheme-browser.webp)

## Key bar on mobile

On phones and tablets, a bar above the keyboard adds the keys that touch keyboards lack:
**ESC**, **TAB**, **CTRL**, **ALT** and the arrow keys. It also has a button to show or hide the
keyboard.
