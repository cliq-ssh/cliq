import Link from '@docusaurus/Link';
import GitHubIcon from '@theme/Icon/Socials/GitHub';
import AsciiLogo from '@site/src/components/AsciiLogo/AsciiLogo';

import styles from './Hero.module.css';

export default function Hero() {
  return (
    <header className={styles.hero}>
      <div className="container">
        <AsciiLogo />
        <h1 className={styles.srOnly}>cliq</h1>
        <p className={styles.lead}>
          Open source SSH and SFTP client for desktop and mobile, with{' '}
          <Link to="/docs/backend/quickstart" className={`${styles.leadLink} cliq-link`}>
            sync through your own server
          </Link>
          .
        </p>
        <div className={styles.actions}>
          <Link className="button button--primary" to="/docs/welcome">
            Get started
          </Link>
          <Link
            className={`button button--secondary button--outline ${styles.iconButton}`}
            href="https://github.com/cliq-ssh/cliq"
            aria-label="GitHub"
            title="GitHub">
            <GitHubIcon aria-hidden="true" />
          </Link>
        </div>
      </div>
    </header>
  );
}
