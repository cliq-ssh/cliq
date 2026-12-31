import Link from '@docusaurus/Link';
import { ArrowRight } from 'lucide-react';
import type { Feature } from '@site/src/data/features';

import styles from './FeatureCard.module.css';

type Props = Pick<Feature, 'title' | 'to' | 'text'>;

export default function FeatureCard({ title, to, text }: Props) {
  return (
    <Link to={to} className={styles.card}>
      <span className={styles.title}>
        <span className="cliq-link">{title}</span>
        <ArrowRight size={14} aria-hidden="true" />
      </span>
      <span className={styles.text}>{text}</span>
    </Link>
  );
}
