import { ArrowUpRight } from 'lucide-react';
import type { Props } from '@theme/Icon/ExternalLink';

import styles from './styles.module.css';

export default function IconExternalLink({ width = 14, height = 14 }: Props) {
  return (
    <ArrowUpRight
      width={width}
      height={height}
      aria-hidden="true"
      className={styles.iconExternalLink}
    />
  );
}
