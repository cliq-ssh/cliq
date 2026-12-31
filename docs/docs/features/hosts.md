---
sidebar_position: 5
---

# Hosts

A host stores everything needed to connect to a server. Add one with **Add Host** on the
dashboard.

![The Add Host form](/img/screenshots/add-host.webp)

| Field          | What it is                                                                 |
|----------------|----------------------------------------------------------------------------|
| Label          | The name shown in the app.                                                 |
| Address        | The server's hostname or IP address.                                       |
| Port           | The SSH port, `22` by default.                                             |
| Group          | Groups hosts together on the dashboard. Type a new name to create a group. |
| Icon & Color   | An icon, its color and a background color, to tell hosts apart at a glance. |
| Identity       | A saved [identity](./identities-and-keys.md#identities) to log in with.    |
| Username and credentials | Used when the host has no identity.                              |

The dashboard can show hosts as a grid or a list, and you can filter them.

## Appearance per host

Each host can override the terminal color scheme, font family and font size. That helps to
recognize a production server at a glance, for example.

**Settings › Terminal & SFTP** lists all hosts with overrides under **Overrides**. Revert an
override there to go back to the defaults.

## Host fingerprints

Every SSH server has a fingerprint that identifies it. The first time you connect to a server,
cliq shows its fingerprint and asks whether to accept it: **Save & Accept** stores it,
**Accept** connects this time only. Compare it with the fingerprint you
expect, for example from your hosting provider, before accepting.

![The dialog asking to accept the fingerprint of a new server](/img/screenshots/accept-fingerprint.webp)

cliq stores accepted fingerprints as known hosts and checks them on every connection. If a
server's fingerprint has changed, cliq warns you before connecting:

- **Close** does not connect.
- **Accept** connects this time without saving the new fingerprint.
- **Save & Accept** connects and replaces the stored fingerprint.

A changed fingerprint can mean the server was reinstalled, but also that someone is intercepting
the connection. If you did not expect a change, don't connect.

**Settings › Known Hosts** lists all stored fingerprints.
