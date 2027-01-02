# Connection and proxy design

Goal: never hang on “Updating…”. Multiple paths (direct, MTProto fake-TLS
proxies, SOCKS5 with UDP for calls, optional home/VPS relay), real MTProto
handshake health checks per DC (not ping), connection racing only when the current path is unstable (a healthy
direct path is never raced), short timeouts with automatic failover and
direct fallback, circuit breakers for repeatedly failing paths, stuck-sync detection, and a calm Arabic diagnostics screen in
Settings showing the active path, DC, handshake time and last failover
reason. MTProto proxies do not carry call media; SOCKS5 UDP is the call
path and is checked separately. No bundled public proxy list by default.

Handshake score is latency plus a failure penalty; three failures open the
circuit. At launch, if the watchdog is on and the current path has no recent
success, Direct and saved proxies race and the faster healthy path wins.
No external DNS lookup: the proxy host name never leaves the device for
diagnostics. The diagnostics screen shows the active path, DC, handshake
score, and last failover. Telegram's native ProxySettings list is the only
proxy list; deleting in RafGram deletes from the native list too, and the
legacy pool cache is migrated into it exactly once.
