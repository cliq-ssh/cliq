import { useEffect, useState } from 'react';
import { useLocation } from '@docusaurus/router';
import useDocusaurusContext from '@docusaurus/useDocusaurusContext';
import DropdownNavbarItem from '@theme/NavbarItem/DropdownNavbarItem';

// Lives at the domain root, so older archives also list newer releases
const VERSIONS_URL = '/archive/versions.json';
const TAG = /^v\d+\.\d+\.\d+$/;

type Props = {
  mobile?: boolean;
  position?: 'left' | 'right';
};

function versionLabel(version: string): string {
  if (version === 'edge') return 'Edge';
  if (version === 'latest') return 'Latest';
  return version;
}

function escapeHtml(value: string): string {
  return value.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
}

export default function VersionSwitcher({ mobile, position }: Props) {
  const { siteConfig } = useDocusaurusContext();
  const { pathname, hash } = useLocation();
  const [tags, setTags] = useState<string[]>([]);
  const current = String(siteConfig.customFields?.docsVersion ?? 'latest');

  useEffect(() => {
    fetch(VERSIONS_URL)
      .then((res) => (res.ok ? res.json() : []))
      .then((data: unknown) => {
        if (Array.isArray(data)) setTags(data.filter((tag) => TAG.test(String(tag))));
      })
      .catch(() => setTags([]));
  }, []);

  const page = pathname.startsWith(siteConfig.baseUrl)
    ? pathname.slice(siteConfig.baseUrl.length)
    : pathname.replace(/^\//, '');
  const linkClass = mobile ? 'menu__link' : 'dropdown__link';
  const activeClass = mobile ? 'menu__link--active' : 'dropdown__link--active';

  // Before the first stable release the root serves main, so only edge exists
  const items = [
    { version: 'edge', base: '/edge/' },
    ...(tags.length > 0 ? [{ version: 'latest', base: '/' }] : []),
    ...tags.map((tag) => ({ version: tag, base: `/archive/${tag}/` })),
  ].map(({ version, base }) => ({
    type: 'html' as const,
    value: `<a class="${linkClass}${version === current ? ` ${activeClass}` : ''}" href="${escapeHtml(
      base + page + hash,
    )}">${versionLabel(version)}</a>`,
  }));

  return (
    <DropdownNavbarItem
      mobile={mobile}
      position={position}
      label={versionLabel(current)}
      items={items}
    />
  );
}
