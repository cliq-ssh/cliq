export type Screenshot = { light: string; dark: string };

// TODO: implement actual features & documentation for them. this is just a stub for now

export type Feature = {
  title: string;
  to: string;
  text: string;
  image?: Screenshot;
};

const img = (slug: string): Screenshot => ({
  light: `/img/features/${slug}-light.png`,
  dark: `/img/features/${slug}-dark.png`,
});

export const HIGHLIGHTS: Required<Feature>[] = [
  {
    title: 'SSH terminal',
    to: '/docs/frontend/terminal',
    text: 'Terminal emulator built on libghostty.',
    image: img('terminal'),
  },
  {
    title: 'SFTP',
    to: '/docs/frontend/sftp',
    text: 'Browse, copy and move files. Edit remote files in your local apps.',
    image: img('sftp'),
  },
  {
    title: 'Tabs, splits and windows',
    to: '/docs/frontend/sessions',
    text: 'Split a tab into panes and drag tabs between windows.',
    image: img('sessions'),
  },
  {
    title: 'Self-hosted sync',
    to: '/docs/backend/quickstart',
    text: 'Sync hosts, identities and keys through your own server. Data is encrypted on the device.',
    image: img('sync'),
  },
];

export const MORE: Feature[] = [
  {
    title: 'Hosts and identities',
    to: '/docs/frontend/connections',
    text: 'Group hosts, give them icons and colors, and reuse credentials across them.',
  },
  {
    title: 'SSH keys',
    to: '/docs/frontend/keys',
    text: 'Generate or import RSA, ECDSA and Ed25519 keys. Host fingerprints are checked against known hosts.',
  },
  {
    title: 'Themes',
    to: '/docs/frontend/themes',
    text: 'Pick from the iTerm2 color scheme collection or import your own, per host if you like.',
  },
  {
    title: 'Shortcuts',
    to: '/docs/frontend/shortcuts',
    text: 'Rebind any shortcut.',
  },
];
