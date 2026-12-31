export type Screenshot = { light: string; dark: string };

// TODO: implement actual features & documentation for them. this is just a stub for now

export type Feature = {
  title: string;
  to: string;
  text: string;
  image?: Screenshot;
};

const img = (slug: string): Screenshot => ({
  light: `/img/features/${slug}-light.webp`,
  dark: `/img/features/${slug}-dark.webp`,
});

export const HIGHLIGHTS: Required<Feature>[] = [
  {
    title: 'SSH terminal',
    to: '/docs/features/terminal',
    text: 'Terminal emulator built on libghostty.',
    image: img('terminal'),
  },
  {
    title: 'SFTP',
    to: '/docs/features/sftp',
    text: 'Browse, copy and move files. Edit remote files in your local apps.',
    image: img('sftp'),
  },
  {
    title: 'Tabs, splits and windows',
    to: '/docs/features/tabs-and-split-view',
    text: 'Split a tab into panes on desktop. Multiple windows are experimental.',
    image: img('sessions'),
  },
  {
    title: 'Self-hosted sync',
    to: '/docs/features/sync',
    text: 'Sync hosts, identities and keys through your own server. Data is encrypted on the device.',
    image: img('sync'),
  },
];

export const MORE: Feature[] = [
  {
    title: 'Hosts and identities',
    to: '/docs/features/hosts',
    text: 'Group hosts, give them icons and colors, and reuse credentials across them.',
  },
  {
    title: 'SSH keys',
    to: '/docs/features/identities-and-keys',
    text: 'Generate or import RSA, ECDSA and Ed25519 keys. Host fingerprints are checked against known hosts.',
  },
  {
    title: 'Themes',
    to: '/docs/features/terminal#color-schemes',
    text: 'Pick from the iTerm2 color scheme collection or import your own, per host if you like.',
  },
  {
    title: 'Shortcuts',
    to: '/docs/features/shortcuts',
    text: 'Rebind any shortcut.',
  },
];
