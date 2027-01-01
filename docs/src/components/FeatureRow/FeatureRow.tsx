import clsx from 'clsx';
import Link from '@docusaurus/Link';
import ThemedImage from '@theme/ThemedImage';
import useBaseUrl from '@docusaurus/useBaseUrl';
import { ArrowRight } from 'lucide-react';
import type { Feature } from '@site/src/data/features';

import styles from './FeatureRow.module.css';

type Props = Required<Feature> & {
  reverse?: boolean;
};

export default function FeatureRow({ title, to, text, image, reverse = false }: Props) {
  const sources = { light: useBaseUrl(image.light), dark: useBaseUrl(image.dark) };
  return (
    <div className={clsx(styles.row, reverse && styles.reverse)}>
      <div>
        <h2 className={styles.title}>{title}</h2>
        <p className={styles.text}>{text}</p>
        <Link to={to} className={styles.link}>
          <span className="cliq-link">Read the docs</span>
          <ArrowRight size={14} aria-hidden="true" />
        </Link>
      </div>
      <div className={styles.media}>
        <ThemedImage
          sources={sources}
          alt={`${title} screenshot`}
          width={1600}
          height={1000}
          loading="lazy"
        />
      </div>
    </div>
  );
}
