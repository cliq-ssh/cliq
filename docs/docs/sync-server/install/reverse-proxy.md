# Reverse proxy

Administrators should put the sync server behind a reverse proxy to handle HTTPS and
forward requests to the sync server. The sync server is configured to honor the `X-Forwarded-*` request headers from a proxy.

:::info
All reverse proxies must be configured to set the `X-Forwarded-Host` and `X-Forwarded-Proto` headers to the original
request values.
:::

:::warning
Cliq does not support being served on a sub-path such as `/cliq`. It has to be served on the root path of a domain or
subdomain.
:::

:::warning
The default compose file publishes `8080:8080` on every interface. If the sync server is hosted on a public server reachable
from the internet, it remains accessible over plain HTTP at `http://<server-ip>:8080`, bypassing the proxy and
TLS.

If you're using a reverse proxy in such a setup, publish it only on loopback, `127.0.0.1:8080:8080` and point the proxy
at `127.0.0.1:8080`.
:::

## Example configurations

We provide a few example configurations for popular reverse proxies. These are maintained on a best-effort basis and may
not be up to date with the latest versions of the sync server or reverse proxies. Please refer to the documentation of your
reverse proxy for the most accurate configuration.

You need to adapt the example configurations:

- Replace `<domain>` with your domain name or subdomain.
- Replace `<sync_server_url>` with your sync server URL, for example `http://127.0.0.1:8080`.

### Caddy example config

```caddyfile
<domain> {
    reverse_proxy <sync_server_url>
}
```

### Nginx example config

```nginx
server {
    listen 443 ssl;
    server_name <domain>;

    # SSL configuration
    ssl_certificate /etc/letsencrypt/live/<domain>/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/<domain>/privkey.pem;

    # set timeout
    proxy_read_timeout 600s;
    proxy_send_timeout 600s;
    send_timeout       600s;

    location / {
        proxy_pass <sync_server_url>;
        
        # Set headers
        proxy_set_header Host $http_host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-Host $http_host;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    }
}
```

### Apache example config

Enable Apache's `mod_ssl`, `mod_headers`, `mod_proxy`, and `mod_proxy_http` modules, then configure a TLS virtual host:

```apacheconf
<VirtualHost *:443>
    ServerName <domain>

    SSLEngine on
    SSLCertificateFile /etc/letsencrypt/live/<domain>/fullchain.pem
    SSLCertificateKeyFile /etc/letsencrypt/live/<domain>/privkey.pem

    ProxyPreserveHost On
    ProxyPass / <sync_server_url>/
    ProxyPassReverse / <sync_server_url>/

    RequestHeader set X-Forwarded-Host "%{Host}i"
    RequestHeader set X-Forwarded-Proto "https"
</VirtualHost>
```
