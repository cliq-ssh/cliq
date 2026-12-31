import { Download as DownloadIcon } from 'lucide-react';
import { DOWNLOADS, PLATFORM_LABELS, releaseUrl, type Platform } from '@site/src/data/downloads';

import styles from './DownloadTable.module.css';

type Props = {
  /** Only list these platforms. Lists all desktop platforms when left out. */
  platforms?: Platform[];
};

export default function DownloadTable({ platforms = ['macos', 'windows', 'linux'] }: Props) {
  const rows = DOWNLOADS.filter((d) => platforms.includes(d.platform));
  const showPlatform = platforms.length > 1;

  return (
    <table>
      <thead>
        <tr>
          {showPlatform && <th>Platform</th>}
          <th>Architecture</th>
          <th>Download</th>
        </tr>
      </thead>
      <tbody>
        {rows.map((d) => (
          <tr key={d.asset}>
            {showPlatform && <td>{PLATFORM_LABELS[d.platform]}</td>}
            <td>{d.arch}</td>
            <td>
              <a className={styles.link} href={releaseUrl(d.asset)}>
                <DownloadIcon size={14} aria-hidden="true" />
                {d.format}
              </a>
              {d.note && <span className={styles.note}>{d.note}</span>}
            </td>
          </tr>
        ))}
      </tbody>
    </table>
  );
}
