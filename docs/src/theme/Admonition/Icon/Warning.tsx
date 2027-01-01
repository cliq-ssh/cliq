import { TriangleAlert } from 'lucide-react';
import type { Props } from '@theme/Admonition/Icon/Warning';

export default function AdmonitionIconWarning(props: Props) {
  return <TriangleAlert aria-hidden="true" {...props} />;
}
