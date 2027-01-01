---
sidebar_position: 3
---

# First connection

This guide connects you to a server over SSH. You need its address, a username, and a password or
an SSH key.

## 1. Add a host

![The empty dashboard with the Add Host button](/img/screenshots/dashboard-empty.webp)

1. On the dashboard, click **Add Host**.
2. Enter the **Address** of the server, and the **Port** if it is not `22`.
3. Optionally, give the host a **Label**, a **Group** and an icon and color, so you can find it
   later.

## 2. Add your login

Enter the **Username** and add an authentication method: a **Password**, or a **Private Key**.
If you don't have a key yet, you can create one right there, or [import an existing
one](/docs/features/identities-and-keys#keys).

If you use the same login on several servers, save it as an
[identity](/docs/features/identities-and-keys#identities) instead, and select it on each host.

![The Add Host form with label, address, port, username and password](/img/screenshots/add-host.webp)

Click **Save**.

## 3. Connect

Open the host and choose **Connect via SSH** for a terminal, or **Connect via SFTP** to browse its
files.

The first time you connect, cliq shows the server's fingerprint and asks whether to accept it.
If it matches the fingerprint you expect, choose **Save & Accept**: cliq remembers it and warns you
if it ever changes. **Accept** connects this time only. See
[Host fingerprints](/docs/features/hosts#host-fingerprints).

![The dialog asking to accept the fingerprint of a new server](/img/screenshots/accept-fingerprint.webp)

Once connected, the session opens in a new tab:

![A connected SSH session in the cliq terminal](/img/screenshots/terminal.webp)

## Next steps

- Learn the [terminal](/docs/features/terminal) and [SFTP](/docs/features/sftp).
- Pick a [color scheme](/docs/features/terminal#color-schemes) for your terminal.
- [Sync](/docs/features/sync) your hosts to your other devices.
