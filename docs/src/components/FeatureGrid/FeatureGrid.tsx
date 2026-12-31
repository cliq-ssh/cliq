import FeatureCard from '@site/src/components/FeatureCard/FeatureCard';
import type { Feature } from '@site/src/data/features';

import styles from './FeatureGrid.module.css';

type Props = {
  features: Feature[];
};

export default function FeatureGrid({ features }: Props) {
  return (
    <ul className={styles.grid}>
      {features.map((feature) => (
        <li key={feature.title}>
          <FeatureCard {...feature} />
        </li>
      ))}
    </ul>
  );
}
