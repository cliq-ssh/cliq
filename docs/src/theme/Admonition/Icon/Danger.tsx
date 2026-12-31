import { OctagonAlert } from 'lucide-react';
import type { Props } from '@theme/Admonition/Icon/Danger';

export default function AdmonitionIconDanger(props: Props) {
  return <OctagonAlert aria-hidden="true" {...props} />;
}
