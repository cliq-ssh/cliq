---
sidebar_position: 6
---

# Identities and keys

## Identities

An identity is a username with one or more credentials, saved under a label. Select it on as
many hosts as you like, and change it in one place when your login changes.

Manage identities in **Settings › Identities**, or create them while adding a host.

Credentials can be:

- a **password**;
- a **private key** from your [keys](#keys).

## Keys

**Settings › Keys** holds your SSH keys. Click **Add Key** to generate a new key or import an
existing one.

### Generate a key

| Type    | Sizes                       | Works with   |
|---------|-----------------------------|--------------|
| ED25519 | -                           | OpenSSH 6.5+ |
| ECDSA   | 256, 384 or 521 bits        | OpenSSH 5.7+ |
| RSA     | 1024, 2048 or 4096 bits     | All servers  |

ED25519 is a good choice for most servers. If you use RSA, choose at least 2048 bits.

You can protect a new key with a passphrase.

### Import a key

Paste the **private key** in PEM format, for example the contents of `~/.ssh/id_ed25519`. If the
key has a passphrase, enter it as well. Adding the **public key** is optional.

### Use a key on a server

Open the key in **Settings › Keys**, copy its public key and add it to `~/.ssh/authorized_keys` on the
server.
