# Connection and proxy design

Goal: never hang on “Updating…”. Multiple paths (direct, MTProto fake-TLS
proxies, SOCKS5 with UDP for calls, optional home/VPS relay), real MTProto
handshake health checks per DC (not ping), connection racing at launch and
on network change, short timeouts with automatic failover and direct
fallback, circuit breakers for repeatedly failing paths, IPv6/DNS failure
handling, stuck-sync detection, and a calm Arabic diagnostics screen in
Settings showing the active path, DC, handshake time and last failover
reason. MTProto proxies do not carry call media; SOCKS5 UDP is the call
path and is checked separately. No bundled public proxy list by default.

Arabic user-facing doc (accounts screen, proxy merge/rank/auto-switch/
direct failback, honest limits): docs/ACCOUNTS_PROXY_AR.md
