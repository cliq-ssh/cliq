// @ts-check
// `@type` JSDoc annotations allow editor autocompletion and type checking
// (when paired with `@ts-check`).
// There are various equivalent ways to declare your Docusaurus config.
// See: https://docusaurus.io/docs/api/docusaurus-config

import {themes as prismThemes} from 'prism-react-renderer';

// This runs in Node.js - Don't use client-side code here (browser APIs, JSX...)

// Set by CI for archived releases, served at /archive/<tag>/
const baseUrl = process.env.DOCS_BASE_URL || '/';
const docsVersion = process.env.DOCS_VERSION || 'latest';

/** @type {import('@docusaurus/types').Config} */
const config = {
  title: 'cliq',
  tagline: 'cliq - Open source SSH & SFTP client',
  favicon: 'img/favicon.svg',

  // Future flags, see https://docusaurus.io/docs/api/docusaurus-config#future
  future: {
    v4: true, // Improve compatibility with the upcoming Docusaurus v4
  },

  // Set the production url of your site here
  url: 'https://www.cliq.sh',
  baseUrl,
  // Archives stay out of search engines
  noIndex: baseUrl !== '/',
  customFields: {docsVersion},

  // GitHub pages deployment config.
  // If you aren't using GitHub pages, you don't need these.
  organizationName: 'cliq-ssh', // Usually your GitHub org/user name.
  projectName: 'cliq', // Usually your repo name.
  trailingSlash: false,

  onBrokenLinks: 'throw',

  clientModules: ['./src/fonts.ts'],

  headTags: [
    {
      tagName: 'link',
      attributes: {rel: 'alternate icon', href: `${baseUrl}img/favicon.ico`},
    },
    {
      tagName: 'link',
      attributes: {rel: 'apple-touch-icon', href: `${baseUrl}img/apple-touch-icon.png`},
    },
  ],

  // Even if you don't use internationalization, you can use this field to set
  // useful metadata like html lang. For example, if your site is Chinese, you
  // may want to replace "en" with "zh-Hans".
  i18n: {
    defaultLocale: 'en',
    locales: ['en'],
  },

  presets: [
    [
      'classic',
      /** @type {import('@docusaurus/preset-classic').Options} */
      ({
        docs: {
          sidebarPath: './sidebars.js',
          editUrl: 'https://github.com/cliq-ssh/cliq/tree/main/docs',
        },
        blog: {
          showReadingTime: true,
          feedOptions: {
            type: ['rss', 'atom'],
            xslt: true,
          },
          editUrl: 'https://github.com/cliq-ssh/cliq/tree/main/docs',
          // Useful options to enforce blogging best practices
          onInlineTags: 'warn',
          onInlineAuthors: 'warn',
          onUntruncatedBlogPosts: 'warn',
        },
        theme: {
          customCss: './src/css/custom.css',
        },
      }),
    ],
  ],

  themes: [
    [
      '@easyops-cn/docusaurus-search-local',
      {
        language: ['en'],
        hashed: true,
      },
    ],
  ],

  themeConfig:
  /** @type {import('@docusaurus/preset-classic').ThemeConfig} */
    ({
      // Replace with your project's social card
      image: 'img/cliq-banner.gif',
      metadata: [
        {property: 'og:image:type', content: 'image/gif'},
        {property: 'og:image:width', content: '2000'},
        {property: 'og:image:height', content: '1000'},
        {property: 'og:image:alt', content: 'cliq'},
      ],
      colorMode: {
        respectPrefersColorScheme: true,
      },
      navbar: {
        title: 'cliq',
        logo: {
          alt: 'cliq logo',
          src: 'img/logo-light.svg',
          srcDark: 'img/logo-dark.svg',
        },
        items: [
          {
            type: 'docSidebar',
            sidebarId: 'documentationSidebar',
            position: 'right',
            label: 'Documentation',
          },
          {to: '/blog', label: 'Blog', position: 'right'},
          {type: 'custom-versionSwitcher', position: 'right'},
          {
            href: 'https://github.com/cliq-ssh/cliq',
            label: 'GitHub',
            position: 'right',
          },
        ],
      },
      footer: {
        style: 'light',
        links: [
          {
            title: 'Docs',
            items: [
              {
                label: 'Download',
                to: '/docs/install',
              },
              {
                label: 'Sync Server',
                to: '/docs/sync-server',
              },
            ],
          },
          {
            title: 'Community',
            items: [
              {
                label: 'GitHub Discussions',
                href: 'https://github.com/cliq-ssh/cliq/discussions',
              },
            ],
          },
          {
            title: 'More',
            items: [
              {
                label: 'Blog',
                to: '/blog',
              },
              {
                label: 'GitHub',
                href: 'https://github.com/cliq-ssh/cliq',
              },
              {
                label: 'Edge Release',
                href: 'https://github.com/cliq-ssh/cliq/releases/tag/edge'
              }
            ],
          },
        ],
        copyright: `Copyright © ${new Date().getFullYear()} cliq, Built with Docusaurus.`,
      },
      prism: {
        theme: prismThemes.github,
        darkTheme: prismThemes.dracula,
        additionalLanguages: ['bash', 'yaml', 'nginx', 'apacheconf'],
      },
    }),
};

export default config;
