---
sidebar_position: 2
---

# SFTP

Choose **Connect via SFTP** on a host to browse its files. You can switch a tab between SSH and
SFTP at any time, without adding the host again.

![The SFTP file browser](/img/screenshots/sftp-dark.webp)

## Working with files

The file list shows the name, size, kind, permissions and last modified date of each item. You
can:

- create files and folders;
- rename, delete and download files;
- copy, cut and paste files and folders, also from one SFTP tab to another;
- copy the path of an item;
- select all items and act on the whole selection.

Copies and downloads run in the background. The **Transfers** list shows their progress and how
long each took; **Clear finished** removes the completed ones.

## Editing remote files

Open a remote file to edit it in the app your system uses for that file type. cliq downloads the
file to a temporary folder and uploads it again when you save it.

To remove the downloaded copies, use **Clear temporary files** in **Settings › Terminal & SFTP**.

## Local files

:::note
Desktop only, and not in the [sandboxed macOS build](/docs/install/macos#which-version-to-choose).
:::

You can browse the files on your own computer in a tab, the same way as remote files.

## Settings

In **Settings › Terminal & SFTP**:

| Setting                     | What it does                                                          |
|-----------------------------|-----------------------------------------------------------------------|
| Show hidden files           | Shows files and folders whose names start with a dot.                 |
| "Large download" warning    | Asks before downloading a large file to edit it.                      |
| "Directory not empty" warning | Asks before deleting a folder that still contains files.           |
| Clear temporary files       | Removes local copies of remote files you opened for editing.          |
