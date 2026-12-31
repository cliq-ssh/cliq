import Layout from '@theme/Layout';
import Hero from '@site/src/components/Hero/Hero';
import FeatureRow from '@site/src/components/FeatureRow/FeatureRow';
import FeatureGrid from '@site/src/components/FeatureGrid/FeatureGrid';
import { HIGHLIGHTS, MORE } from '@site/src/data/features';

export default function Home() {
  return (
    <Layout
      title="Open source SSH and SFTP client"
      description="cliq is an open source SSH and SFTP client for macOS, Windows, Linux, iOS and Android, with optional self-hosted sync.">
      <Hero />
      <main className="container">
        <section className="margin-top--md">
          {HIGHLIGHTS.map((feature, i) => (
            <FeatureRow key={feature.title} {...feature} reverse={i % 2 === 1} />
          ))}
        </section>
        <FeatureGrid features={MORE} />
      </main>
    </Layout>
  );
}
