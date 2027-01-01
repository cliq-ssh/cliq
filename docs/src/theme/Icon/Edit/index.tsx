import clsx from 'clsx';
import { SquarePen } from 'lucide-react';
import type { Props } from '@theme/Icon/Edit';

import styles from './styles.module.css';

export default function IconEdit({ className, ...props }: Props) {
  return (
    <SquarePen
      size={16}
      aria-hidden="true"
      className={clsx(styles.iconEdit, className)}
      {...props}
    />
  );
}
