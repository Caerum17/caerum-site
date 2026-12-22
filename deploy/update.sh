#!/usr/bin/env bash
# 把 caerum-site 分支部署到 www.caerum.top。可重复运行：第一次会加 Caddy 站点，以后只更新文件。
#   curl -fsSL https://raw.githubusercontent.com/Caerum17/yaoyibei/caerum-site/deploy/update.sh | bash
set -euo pipefail
D=www.caerum.top; DIR=/var/www/caerum; C=/etc/caddy/Caddyfile
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
curl -fsSL --retry 3 -m 60 https://codeload.github.com/Caerum17/yaoyibei/tar.gz/refs/heads/caerum-site | tar xz -C "$T" --strip-components=1
rm -rf "$T/deploy"
grep -q '<title>Caerum' "$T/index.html"; [ "$(ls "$T/img" | wc -l)" -ge 10 ]
install -d -m 755 "$DIR"
rsync -rlc --delete --chmod=D755,F644 "$T/" "$DIR/"
echo "files: $(find "$DIR" -type f | wc -l)  sha: $(cd "$DIR" && cat index.html img/* | sha256sum | cut -c1-16)"
if ! grep -q "^$D {" "$C"; then
  B="$C.bak-$(date +%Y%m%d-%H%M%S)"; cp -p "$C" "$B"; N=$(mktemp); cp "$C" "$N"
  cat >> "$N" <<CADDY

# >>> caerum $D >>>
$D {
	root * $DIR
	encode zstd gzip
	header Cache-Control "no-cache"
	header X-Content-Type-Options nosniff
	@hidden path /.*
	respond @hidden 403
	file_server
}
# <<< caerum $D <<<
CADDY
  caddy validate --adapter caddyfile --config "$N" >/tmp/caerum-caddy.log 2>&1 || { tail -5 /tmp/caerum-caddy.log; echo "validate failed, nothing changed"; exit 1; }
  cat "$N" > "$C"; rm -f "$N"
  systemctl reload caddy || { cp -p "$B" "$C"; systemctl reload caddy; echo "reload failed, restored"; exit 1; }
  echo "caddy updated, backup $B"
fi
if ! grep -q "^caerum.top {" "$C"; then
  B="$C.bak-$(date +%Y%m%d-%H%M%S)"; cp -p "$C" "$B"; N=$(mktemp); cp "$C" "$N"
  cat >> "$N" <<'CADDY'

# >>> caerum.top 跳转到 www >>>
caerum.top {
	redir https://www.caerum.top{uri} permanent
}
# <<< caerum.top 跳转到 www <<<
CADDY
  caddy validate --adapter caddyfile --config "$N" >/tmp/caerum-caddy.log 2>&1 || { tail -5 /tmp/caerum-caddy.log; echo "validate failed, nothing changed"; exit 1; }
  cat "$N" > "$C"; rm -f "$N"
  systemctl reload caddy || { cp -p "$B" "$C"; systemctl reload caddy; echo "reload failed, restored"; exit 1; }
  echo "redirect added, backup $B"
fi
for i in 1 2 3 4 5 6 7 8; do curl -sS -o /dev/null -m 8 -w 'root %{http_code} %{redirect_url}\n' --resolve caerum.top:443:127.0.0.1 https://caerum.top/ 2>/dev/null && break; sleep 5; done
for i in 1 2 3 4 5 6 7 8; do curl -fsS -o /dev/null -m 8 --resolve "$D:443:127.0.0.1" "https://$D/" 2>/dev/null && { echo "https ok"; break; }; sleep 4; done
for h in www op drink; do curl -sS -o /dev/null -m 8 -w "$h %{http_code}\n" --resolve "$h.caerum.top:443:127.0.0.1" "https://$h.caerum.top/" || true; done
