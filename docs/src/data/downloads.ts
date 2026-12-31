export const RELEASE = 'edge';

export const releaseUrl = (asset: string): string =>
  `https://github.com/cliq-ssh/cliq/releases/download/${RELEASE}/${asset}`;

export type Platform = 'macos' | 'windows' | 'linux' | 'server';

export type Download = {
  platform: Platform;
  arch: string;
  format: string;
  asset: string;
  note?: string;
};

export const PLATFORM_LABELS: Record<Platform, string> = {
  macos: 'macOS',
  windows: 'Windows',
  linux: 'Linux',
  server: 'Sync server',
};

export const DOWNLOADS: Download[] = [
  { platform: 'macos', arch: 'Apple silicon', format: 'DMG', asset: 'cliq-macos.dmg' },
  {
    platform: 'macos',
    arch: 'Apple silicon',
    format: 'DMG (sandboxed)',
    asset: 'cliq-macos-sandboxed.dmg',
    note: 'No local terminal or local files',
  },
  { platform: 'windows', arch: 'x64', format: 'Installer (EXE)', asset: 'cliq-windows-x64.exe' },
  {
    platform: 'windows',
    arch: 'ARM64',
    format: 'Installer (EXE)',
    asset: 'cliq-windows-arm64.exe',
  },
  { platform: 'linux', arch: 'x64', format: 'AppImage', asset: 'cliq-linux-x64.AppImage' },
  { platform: 'linux', arch: 'x64', format: 'DEB', asset: 'cliq-linux-x64.deb' },
  { platform: 'linux', arch: 'x64', format: 'RPM', asset: 'cliq-linux-x64.rpm' },
  { platform: 'linux', arch: 'ARM64', format: 'AppImage', asset: 'cliq-linux-arm64.AppImage' },
  { platform: 'linux', arch: 'ARM64', format: 'DEB', asset: 'cliq-linux-arm64.deb' },
  { platform: 'linux', arch: 'ARM64', format: 'RPM', asset: 'cliq-linux-arm64.rpm' },
  { platform: 'server', arch: 'Docker Compose', format: 'compose.yaml', asset: 'compose.yaml' },
  { platform: 'server', arch: 'Docker Compose', format: 'example.env', asset: 'example.env' },
  {
    platform: 'server',
    arch: 'Java',
    format: 'JAR',
    asset: 'cliq-backend.jar',
    note: 'Not officially supported',
  },
];
