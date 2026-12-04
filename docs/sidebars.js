// @ts-check

// This runs in Node.js - Don't use client-side code here (browser APIs, JSX...)

/**
 * Creating a sidebar enables you to:
 - create an ordered group of docs
 - render a sidebar for each doc of that group
 - provide next/previous navigation

 The sidebars can be generated from the filesystem, or explicitly defined here.

 Create as many sidebars as you want.

 @type {import('@docusaurus/plugin-content-docs').SidebarsConfig}
 */
const sidebars = {
  documentationSidebar: [
    {
      type: 'category',
      label: 'Backend',
      link: {
        type: 'generated-index',
        title: 'Backend',
        description: 'Deployment, configuration, and restrictions for the backend.',
      },
      items: [
        {type: 'doc', id: 'backend/deployment'},
        {type: 'doc', id: 'backend/configuration'},
        {type: 'doc', id: 'backend/restrictions'},
      ],
    },
    {
      type: 'category',
      label: 'Frontend',
      link: {type: 'doc', id: 'frontend/index'},
      items: [],
    },
  ],
};

export default sidebars;
