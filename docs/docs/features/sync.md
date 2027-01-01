---
sidebar_position: 8
---

# Sync

Sync keeps your hosts, identities and keys the same on all your devices. It needs a
[sync server](/docs/sync-server) that you host yourself.

:::warning[Early version]

Sync is an early version and not reliable yet. Each sync replaces the whole vault with the latest copy, so changes made on another device in the meantime can be lost.

Back up your data regularly by [exporting it](/docs/features/import-export), in addition to
syncing.

:::

## What gets synced

- hosts and groups;
- identities and their credentials;
- SSH keys;
- known host fingerprints;
- the custom color schemes your hosts use.

App settings, such as the appearance and shortcuts, stay on each device.

## Encryption

The app encrypts your data on the device before uploading it. The server stores only the
encrypted vault. Logging in uses the SRP protocol, so your password is never sent to the server.

## Set up sync

1. Open **Settings › Sync** and choose **Setup Sync**.
2. Enter the **Sync Server URL**, such as `https://sync.example.com`, and click **Test Sync Server
   URL**.
3. Choose **Create an Account**, or **I already have an Account** to log in.
4. If the server sends email, enter the verification code it sent you.

Use HTTPS for the server. cliq warns you if the URL uses plain HTTP.

## Vaults

cliq stores your data in vaults. Without sync, everything is in the **Local Vault** on your
device. Logging in adds a synced vault, **My Vault**.

Data in the local vault is not synced. To sync it, transfer it to your synced vault: choose
**Transfer to another vault** on a host, identity or key. Items it depends on, such as the
identity of a host, move with it.

## Syncing

cliq syncs on its own after each change. **Sync Now** in **Settings › Sync** syncs right away, and
the status shows when the vault was last updated.

Next to **Sync Now**, icons show how many hosts, identities, keys, known hosts and color
schemes are in your synced vault.

![The Sync settings with the account, Sync Now and the number of synced items](/img/screenshots/sync.webp)

## Log out

Logging out removes all synced data from this device. It stays on the server, and you get it
back when you log in again.
