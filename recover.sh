#!/usr/bin/env bash
# recover.sh for milon/laravel-todo at 8eed9e665e
# Rebuilds the project on a blank 64-bit Linux machine with git, curl, node and npm. Then: bash ~/revived/run.sh
# Written by Second Wind. It runs old, unpatched software: keep it away from real data and secrets.
set -euo pipefail
ROOT="${ROOT:-$HOME/revived}"; mkdir -p "$ROOT"; cd "$ROOT"

echo "-- runtime: php 5.6"
command -v zstd >/dev/null || { sudo apt-get update -qq && sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends zstd >/dev/null 2>&1; }
# old names of time zones, such as PRC, moved to a package of their own
sudo apt-get install -y -qq tzdata-legacy >/dev/null 2>&1 || true
# Its libraries come from Ubuntu 24.04 and go in a folder of their own. Nothing on this machine is replaced.
mkdir -p "$ROOT/apt/lists/partial" "$ROOT/apt/cache/archives/partial" "$ROOT/php" "$ROOT/php-bin"; : > "$ROOT/apt/status"
echo "deb [signed-by=/usr/share/keyrings/ubuntu-archive-keyring.gpg] http://archive.ubuntu.com/ubuntu noble main universe" > "$ROOT/apt/sources.list"
era() { apt-get -qq -o Dir::State="$ROOT/apt" -o Dir::State::status="$ROOT/apt/status" -o Dir::State::lists="$ROOT/apt/lists" -o Dir::Cache="$ROOT/apt/cache" -o Dir::Etc::sourcelist="$ROOT/apt/sources.list" -o Dir::Etc::sourceparts=- -o Dir::Etc::parts=- -o APT::Install-Recommends=false -o Debug::NoLocking=1 -o Acquire::Languages=none -o APT::Sandbox::User= -o APT::Update::Post-Invoke::= "$@" 2>/dev/null; }
era update || true; era --download-only -y install libxml2 libicu74 libzip4t64 libpq5 libonig5 libargon2-1 libpng16-16t64 libjpeg-turbo8 libfreetype6 libfontconfig1 libtiff6 libwebp7 libwebpmux3 libwebpdemux2 libxpm4 libheif1 libavif16 libimagequant0 libraqm0 libmcrypt4 libcurl4t64 libxslt1.1 libtidy5deb1 libsodium23 libreadline8t64 libedit2 libgmp10 libsasl2-2 >/dev/null; (cd "$ROOT/apt/cache/archives" && era download libmcrypt-dev >/dev/null || true)
for d in "$ROOT"/apt/cache/archives/*.deb; do case "$(basename "$d")" in libc6_*|gcc-*|libgcc*|libstdc*|perl*|dpkg*|debconf*|libssl3*) ;; *) dpkg-deb -x "$d" "$ROOT/php";; esac; done; rm -rf "$ROOT/apt"
curl -fsSL "https://github.com/shivammathur/php-builder/releases/download/5.6/php_5.6%2Bubuntu24.04.tar.zst" | tar --zstd -x -C "$ROOT/php"
L="$ROOT/php/usr/lib/x86_64-linux-gnu:$ROOT/php/lib/x86_64-linux-gnu"; E="$(ls -d "$ROOT"/php/usr/lib/php/20*/ | head -1)"
# this build left out two old extensions, so they are compiled from the source of the same PHP
command -v gcc >/dev/null || sudo apt-get install -y -qq build-essential >/dev/null 2>&1
mkdir -p "$ROOT/ext"; (cd "$ROOT/ext"; for f in mysql/php_mysql.c mysql/php_mysql.h mysql/php_mysql_structs.h mysql/mysql_mysqlnd.h mcrypt/mcrypt.c mcrypt/mcrypt_filter.c mcrypt/php_mcrypt.h mcrypt/php_mcrypt_filter.h; do mkdir -p "$(dirname "$f")"; curl -fsSL "https://raw.githubusercontent.com/php/php-src/php-5.6.40/ext/$f" -o "$f" & done; wait
  I="$(ls -d "$ROOT"/php/usr/include/php/20*/)"; G="gcc -O2 -w -fpermissive -std=gnu11 -shared -fPIC -I$I -I${I}main -I${I}TSRM -I${I}Zend -I${I}ext -I$ROOT/php/usr/include"
  $G -DCOMPILE_DL_MYSQL -DHAVE_MYSQL -DMYSQL_USE_MYSQLND mysql/php_mysql.c -o "$E/mysql.so"; $G -DCOMPILE_DL_MCRYPT -DHAVE_LIBMCRYPT -Imcrypt mcrypt/mcrypt.c mcrypt/mcrypt_filter.c -L"$ROOT/php/usr/lib/x86_64-linux-gnu" -l:libmcrypt.so.4 -o "$E/mcrypt.so")
printf '%s\n' "extension_dir=$E" 'date.timezone=UTC' 'output_buffering=4096' 'short_open_tag=On' 'memory_limit=512M' 'upload_max_filesize=20M' 'post_max_size=25M' 'display_errors=Off' 'log_errors=On' 'error_reporting=E_ALL & ~E_DEPRECATED & ~E_STRICT & ~E_NOTICE & ~E_WARNING' 'mysql.default_socket=/tmp/mysql.sock' 'mysqli.default_socket=/tmp/mysql.sock' 'pdo_mysql.default_socket=/tmp/mysql.sock' 'session.save_path=/tmp' > "$ROOT/php.ini"
for x in json ctype iconv tokenizer mbstring dom simplexml xml xmlreader xmlwriter curl fileinfo gd exif gettext intl bcmath calendar ftp gmp bz2 posix phar sockets soap xsl zip mysqlnd mysqli mysql pdo pdo_mysql sqlite3 pdo_sqlite pgsql pdo_pgsql mcrypt msgpack igbinary redis mongo mongodb tidy shmop sysvsem sysvshm sodium; do [ -f "$E/$x.so" ] && ! LD_LIBRARY_PATH="$L" ldd "$E/$x.so" | grep -q "not found" && echo "extension=$x.so" >> "$ROOT/php.ini"; done; true
printf '#!/bin/sh\nLD_LIBRARY_PATH="%s" PHP_INI_SCAN_DIR= exec "%s" -c "%s" "$@"\n' "$L" "$ROOT/php/usr/bin/php5.6" "$ROOT/php.ini" > "$ROOT/php-bin/php"; chmod +x "$ROOT/php-bin/php"
echo "-- runtime: node 6.17.1"
curl -fsSL https://nodejs.org/dist/v6.17.1/node-v6.17.1-linux-x64.tar.gz | tar xz
OLDBIN="$ROOT/php-bin:$ROOT/node-v6.17.1-linux-x64/bin"
# old CMD runs a command under the old runtime. Plain php, node and npm stay modern.
old() { PATH="$OLDBIN:$PATH" "$@"; }

echo "-- service: mysql 5.6.51"
command -v mariadb >/dev/null || { sudo apt-get update -qq && sudo env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends mariadb-client mariadb-client-compat libnuma1 "$(apt-cache show libaio1t64 >/dev/null 2>&1 && echo libaio1t64 || echo libaio1)" >/dev/null 2>&1; }
printf '[client]\nhost=127.0.0.1\nskip-ssl\n' > "$HOME/.my.cnf"
curl -fsSL https://repo.mysql.com/apt/debian/pool/mysql-5.6/m/mysql-community/mysql-community-server_5.6.51-1debian9_amd64.deb -o "$ROOT/mysql.deb"
dpkg-deb -x "$ROOT/mysql.deb" "$ROOT/mysql-server"; mkdir -p "$ROOT/mysql" "$ROOT/mysql-server/lib"
ln -sf "$(ls /usr/lib/x86_64-linux-gnu/libaio.so.1* | head -1)" "$ROOT/mysql-server/lib/libaio.so.1"; export LD_LIBRARY_PATH="$ROOT/mysql-server/lib"
(echo "create database mysql;"; echo "use mysql;"; cat "$ROOT/mysql-server/usr/share/mysql/mysql_system_tables.sql") | "$ROOT/mysql-server/usr/sbin/mysqld" --no-defaults --bootstrap --basedir="$ROOT/mysql-server/usr" --datadir="$ROOT/mysql" --lower-case-table-names=1 >/dev/null 2>&1
unset LD_LIBRARY_PATH
printf '#!/usr/bin/env bash\nROOT=%q\n' "$ROOT" > "$ROOT/services.sh"
cat >> "$ROOT/services.sh" <<'SERVICES'
pgrep -x mysqld >/dev/null || (LD_LIBRARY_PATH="$ROOT/mysql-server/lib" setsid nohup "$ROOT/mysql-server/usr/sbin/mysqld" --no-defaults --basedir="$ROOT/mysql-server/usr" --datadir="$ROOT/mysql" --socket=/tmp/mysql.sock --bind-address=127.0.0.1 --port=3306 --skip-grant-tables --sql-mode= --lower-case-table-names=1 --innodb-large-prefix=1 --innodb-file-format=Barracuda --secure-file-priv= > "$ROOT/mysql.log" 2>&1 < /dev/null &)
for i in $(seq 1 120); do (exec 3<>/dev/tcp/127.0.0.1/3306) 2>/dev/null && break; sleep 0.25; done
mariadb -h 127.0.0.1 -e 'create database if not exists `app`' || true
SERVICES

echo "-- source"
git clone -q https://github.com/milon/laravel-todo.git app
cd app
git checkout -q 8eed9e665e5715fa932d0d74b76712528ce3a1d0

echo "-- packages"
curl -fsSL https://github.com/composer/composer/releases/download/2.2.25/composer.phar -o "$ROOT/composer.phar"; printf '#!/bin/sh\nexec php "%s" "$@"\n' "$ROOT/composer.phar" > "$ROOT/php-bin/composer"; chmod +x "$ROOT/php-bin/composer"
export COMPOSER_ALLOW_SUPERUSER=1 COMPOSER_MEMORY_LIMIT=-1 COMPOSER_NO_AUDIT=1
# the address GitHub rations is swapped for the one it does not
[ -f composer.lock ] && sed -i -E 's#https://api.github.com/repos/([^/]+/[^/]+)/zipball/#https://codeload.github.com/\1/legacy.zip/#' composer.lock || true
{ old composer install --no-interaction --no-scripts --ignore-platform-reqs > "$ROOT/composer.log" 2>&1; } || { tail -n 40 "$ROOT/composer.log"; exit 1; }
old composer run-script post-autoload-dump --no-interaction >/dev/null 2>&1 || true
cat > "$ROOT/router.php" <<'ROUTER'
<?php
// Written by Second Wind. PHP's own web server does not read .htaccess, so this follows the rewrite rules in it.
$sw = array('root' => rtrim(str_replace('\\', '/', $_SERVER['DOCUMENT_ROOT']), '/'), 'path' => ltrim(urldecode(parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH)), '/'));
if (preg_match('#(^|/)\\.(ht|git|env)#', $sw['path'])) { http_response_code(404); return true; }
if ($sw['path'] !== '' && is_file($sw['root'] . '/' . $sw['path'])) return false;
$sw['dir'] = trim($sw['path'], '/'); while ($sw['dir'] !== '' && !is_file($sw['root'] . '/' . $sw['dir'] . '/.htaccess')) $sw['dir'] = strpos($sw['dir'], '/') ? substr($sw['dir'], 0, strrpos($sw['dir'], '/')) : '';
$sw['file'] = $sw['root'] . ($sw['dir'] === '' ? '' : '/' . $sw['dir']) . '/.htaccess'; $sw['to'] = null; $sw['skip'] = false; $sw['cond'] = true; $sw['any'] = false; $sw['on'] = false;
$sw['here'] = $sw['dir'] === '' ? $sw['path'] : (string) substr($sw['path'], strlen($sw['dir']) + 1); $sw['q'] = isset($_SERVER['QUERY_STRING']) ? $_SERVER['QUERY_STRING'] : '';
if (is_file($sw['file']) && !is_file($sw['root'] . '/' . rtrim($sw['path'], '/') . '/index.php') || ($sw['path'] === '' && is_file($sw['file']) && !is_file($sw['root'] . '/index.php') && !is_file($sw['root'] . '/index.html'))) foreach (file($sw['file']) as $sw['line']) {
  $sw['p'] = preg_split('/\\s+/', trim($sw['line'])); $sw['w'] = strtolower($sw['p'][0]);
  if ($sw['w'] === 'rewriteengine') $sw['on'] = strtolower($sw['p'][1]) === 'on';
  if (!$sw['on']) continue;
  if ($sw['w'] === 'rewritecond' && count($sw['p']) > 2) {
    $sw['full'] = $sw['root'] . '/' . $sw['path']; $sw['subject'] = strtr(trim($sw['p'][1], '"'), array('%{REQUEST_FILENAME}' => $sw['full'], '%{SCRIPT_FILENAME}' => $sw['full'], '%{DOCUMENT_ROOT}' => $sw['root'], '%{REQUEST_URI}' => '/' . $sw['path'], '%{QUERY_STRING}' => $sw['q'], '%{HTTP_HOST}' => $_SERVER['HTTP_HOST'], '%{REQUEST_METHOD}' => $_SERVER['REQUEST_METHOD'], '%{HTTPS}' => 'off'));
    $sw['t'] = trim($sw['p'][2], '"'); $sw['not'] = $sw['t'][0] === '!'; if ($sw['not']) $sw['t'] = substr($sw['t'], 1);
    $sw['yes'] = $sw['t'] === '-f' ? is_file($sw['subject']) : ($sw['t'] === '-d' ? is_dir($sw['subject']) : ($sw['t'] === '-l' ? is_link($sw['subject']) : ($sw['t'] === '-s' ? is_file($sw['subject']) && filesize($sw['subject']) > 0 : (bool) @preg_match('#' . str_replace('#', '\\#', $sw['t']) . '#' . (isset($sw['p'][3]) && stripos($sw['p'][3], 'NC') !== false ? 'i' : ''), $sw['subject'])))); if ($sw['not']) $sw['yes'] = !$sw['yes'];
    $sw['or'] = isset($sw['p'][3]) && stripos($sw['p'][3], 'OR') !== false; if ($sw['yes']) $sw['any'] = true; if (!$sw['or']) { $sw['cond'] = $sw['cond'] && $sw['any']; $sw['any'] = false; }
  }
  if ($sw['w'] === 'rewriterule' && count($sw['p']) > 2) {
    $sw['flags'] = isset($sw['p'][3]) ? strtoupper($sw['p'][3]) : ''; $sw['t'] = trim($sw['p'][1], '"'); $sw['not'] = $sw['t'][0] === '!'; if ($sw['not']) $sw['t'] = substr($sw['t'], 1);
    $sw['yes'] = (bool) @preg_match('#' . str_replace('#', '\\#', $sw['t']) . '#' . (strpos($sw['flags'], 'NC') !== false ? 'i' : ''), $sw['here'], $sw['m']); if ($sw['not']) { $sw['yes'] = !$sw['yes']; $sw['m'] = array(); }
    if ($sw['cond'] && $sw['yes'] && $sw['p'][2] !== '-') {
      $sw['new'] = trim($sw['p'][2], '"'); for ($sw['i'] = 9; $sw['i'] >= 0; $sw['i']--) $sw['new'] = str_replace(array('$' . $sw['i'], '%{QUERY_STRING}'), array(isset($sw['m'][$sw['i']]) ? $sw['m'][$sw['i']] : '', $sw['q']), $sw['new']);
      if (preg_match('/\\bR(=\\d+)?\\b/', $sw['flags'])) { header('Location: ' . (preg_match('#^(https?:|/)#', $sw['new']) ? $sw['new'] : '/' . ($sw['dir'] === '' ? '' : $sw['dir'] . '/') . $sw['new']), true, 302); return true; }
      $sw['abs'] = $sw['new'] !== '' && $sw['new'][0] === '/'; $sw['b'] = explode('?', $sw['new'], 2); $sw['here'] = $sw['b'][0]; if (isset($sw['b'][1])) $sw['q'] = $sw['b'][1] . (strpos($sw['flags'], 'QSA') !== false && $sw['q'] !== '' ? '&' . $sw['q'] : ''); $sw['to'] = $sw['here'];
      if (strpos($sw['flags'], 'L') !== false || strpos($sw['flags'], 'END') !== false) break;
    } elseif ($sw['cond'] && $sw['yes'] && strpos($sw['flags'], 'L') !== false) break;
    $sw['cond'] = true; $sw['any'] = false;
  }
}
if ($sw['to'] === null) return false;
$sw['to'] = ltrim($sw['to'], '/'); $sw['info'] = ''; $sw['base'] = $sw['root'] . (($sw['dir'] === '' || $sw['abs']) ? '' : '/' . $sw['dir']);
if (preg_match('#^(.*?\\.php)(/.*)$#', $sw['to'], $sw['m'])) { $sw['to'] = $sw['m'][1]; $sw['info'] = $sw['m'][2]; }
if (is_dir($sw['base'] . '/' . $sw['to'])) $sw['to'] = rtrim($sw['to'], '/') . '/index.php';
$sw['run'] = $sw['base'] . '/' . ltrim($sw['to'], '/'); if (!is_file($sw['run'])) { http_response_code(404); echo 'Not found'; return true; }
if (strtolower(substr($sw['run'], -4)) !== '.php') { readfile($sw['run']); return true; }
$_SERVER['QUERY_STRING'] = $sw['q']; parse_str($sw['q'], $sw['get']); $_GET = $sw['get']; $_REQUEST = $_GET + $_POST + $_REQUEST;
$_SERVER['SCRIPT_FILENAME'] = $sw['run']; $_SERVER['SCRIPT_NAME'] = $_SERVER['PHP_SELF'] = substr($sw['run'], strlen($sw['root'])); if ($sw['info'] !== '') { $_SERVER['PATH_INFO'] = $sw['info']; $_SERVER['PHP_SELF'] .= $sw['info']; } else unset($_SERVER['PATH_INFO']);
chdir(dirname($sw['run'])); require $sw['run'];
ROUTER

export PGHOST=127.0.0.1 PGUSER=postgres MYSQL_HOST=127.0.0.1 MYSQL_UNIX_PORT=/tmp/mysql.sock USER="${USER:-$(id -un)}"
bash "$ROOT/services.sh"

export DB_HOST='127.0.0.1'
export DB_DATABASE='app'
export DB_USERNAME='root'
export DB_PASSWORD='root'

echo '-- setup: It ships .env.example for you to copy to .env'
cp -n '.env.example' '.env'
cd "$ROOT/app"

echo '-- setup: Laravel makes its own secret key'
old php artisan key:generate
cd "$ROOT/app"

echo '-- setup: Laravel creates its database tables'
old php artisan migrate --no-interaction --force
cd "$ROOT/app"

echo "-- front door: the app is told it is on localhost, as it was for its author"
cat > "$ROOT/front.cjs" <<'FRONT'
const http = require('http'), net = require('net'), fs = require('fs'), path = require('path'), main = 8000, routes = [], home = true;
// With "home" on, addresses are rewritten both ways, so an app that only trusts localhost can be opened from anywhere.
const ask = (h, port) => { if (!home) return h; const o = { ...h, host: 'localhost:' + port }; for (const k of ['origin', 'referer']) if (o[k]) o[k] = o[k].replace(/^https?:\/\/[^\/]+/, 'http://localhost:' + port); delete o['x-forwarded-host']; delete o['accept-encoding']; delete o['x-forwarded-proto']; return o; };
const reply = (h) => { if (home && h.location) h.location = h.location.replace(/^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?(?=\/|$)/, '') || '/'; return h; };
const to = (url, ws) => ((ws && routes.find((r) => r.path === 'ws')) || routes.find((r) => r.port && r.path !== 'ws' && url.startsWith(r.path)) || { port: main }).port;
// Folders of plain files. Whatever is not a file there is a question for the app.
// Pages often spell out their own address. Anywhere but on the author's machine that leads nowhere, so it is taken out.
const own = new RegExp('https?://(?:localhost|127[.]0[.]0[.]1):' + main + '(?=([/"\']))', 'g'), tidy = (t) => t.replace(own, (m, next, i) => (next !== '/' && /(href|action|src)=["\']?$/i.test(t.slice(Math.max(0, i - 8), i)) ? '/' : ''));
const page = (a, s) => { const h = reply(a.headers), whole = h['content-length']; if (!home || !/text\/html/.test(h['content-type'] || '') || h['content-encoding']) return false; delete h['content-length']; delete h['transfer-encoding'];
  if (!whole) { s.writeHead(a.statusCode, h); a.on('data', (d) => s.write(Buffer.from(tidy(d.toString('latin1')), 'latin1'))); a.on('end', () => s.end()); return true; }
  const all = []; a.on('data', (d) => all.push(d)); a.on('end', () => { const b = Buffer.from(tidy(Buffer.concat(all).toString('latin1')), 'latin1'); if (b.length || Number(whole) === 0) h['content-length'] = b.length; else h['content-length'] = whole; s.writeHead(a.statusCode, h); s.end(b); }); return true; };
const TYPES = { html: 'text/html', htm: 'text/html', js: 'text/javascript', css: 'text/css', json: 'application/json', svg: 'image/svg+xml', png: 'image/png', jpg: 'image/jpeg', jpeg: 'image/jpeg', gif: 'image/gif', ico: 'image/x-icon', mp3: 'audio/mpeg', ogg: 'audio/ogg', wav: 'audio/wav', woff: 'font/woff', woff2: 'font/woff2', ttf: 'font/ttf', appcache: 'text/cache-manifest' };
const file = (q, s) => { if (!/^(GET|HEAD)$/.test(q.method)) return false; for (const r of routes) { if (!r.dir || !q.url.startsWith(r.path)) continue; let want; try { want = decodeURIComponent(q.url.split('?')[0].slice(r.path.length)); } catch { return false; }
  const top = path.join(__dirname, 'app', r.dir), is = (f) => { try { return fs.statSync(f); } catch { return null; } }; let f = path.join(top, want), st = f === top || f.startsWith(top + path.sep) || f + path.sep === top ? is(f) : null;
  if (st && st.isDirectory()) { const page = is(path.join(f, 'index.html')); if (page && !q.url.split('?')[0].endsWith('/')) { s.writeHead(302, { location: q.url.split('?')[0] + '/' }); s.end(); return true; }
    if (!page && !want.replace(/\//g, '')) { const sub = fs.readdirSync(top).find((d) => /^(client|public|www|app|web|site|html)$/i.test(d) && is(path.join(top, d, 'index.html'))); if (sub) { s.writeHead(302, { location: r.path.replace(/\/$/, '') + '/' + sub + '/' }); s.end(); return true; } }
    f = path.join(f, 'index.html'); st = page; }
  if (!st || !st.isFile() || f.includes('/.git/')) continue; s.writeHead(200, { 'content-type': TYPES[f.split('.').pop().toLowerCase()] || 'application/octet-stream', 'content-length': st.size }); if (q.method === 'HEAD') s.end(); else fs.createReadStream(f).pipe(s); return true; } return false; };
const door = http.createServer((q, s) => { if (file(q, s)) return; const port = to(q.url), p = http.request({ agent: false, host: 'localhost', port, path: q.url, method: q.method, headers: ask(q.headers, port) }, (a) => { a.on('error', () => s.destroy()); if (page(a, s)) return; s.writeHead(a.statusCode, reply(a.headers)); a.pipe(s); }); p.on('error', () => { if (!s.headersSent) s.writeHead(502); s.end('The app is not answering'); }); q.on('error', () => p.destroy()); s.on('error', () => p.destroy()); q.pipe(p); });
// One broken connection must not take the door down with it.
process.on('uncaughtException', (e) => console.error('front door:', e.message));
door.on('upgrade', (q, a, head) => { const b = net.connect({ port: to(q.url, true), host: 'localhost' }, () => { b.write(q.method + ' ' + q.url + ' HTTP/1.1\r\n' + (home ? Object.entries(ask(q.headers, to(q.url, true))).flat() : q.rawHeaders).reduce((t, v, i) => t + v + (i % 2 ? '\r\n' : ': '), '') + '\r\n'); b.write(head); a.pipe(b); b.pipe(a); }); a.on('error', () => b.destroy()); b.on('error', () => a.destroy()); });
door.listen(8088);
FRONT

printf '#!/usr/bin/env bash\nROOT=%q\nOLDBIN=%q\n' "$ROOT" "$OLDBIN" > "$ROOT/run.sh"
cat >> "$ROOT/run.sh" <<'RUN'
pkill -f front.cjs; setsid node "$ROOT/front.cjs" >> "$HOME/app.log" 2>&1 < /dev/null &
export PATH="$OLDBIN:$PATH"
export ROOT
cd "$ROOT"
bash "$ROOT/services.sh"
export PGHOST=127.0.0.1 PGUSER=postgres MYSQL_HOST=127.0.0.1 MYSQL_UNIX_PORT=/tmp/mysql.sock USER="${USER:-$(id -un)}"
cd "$ROOT/app"
export PATH="$PWD/node_modules/.bin:$PATH"
export PORT='8000'
export DB_HOST='127.0.0.1'
export DB_DATABASE='app'
export DB_USERNAME='root'
export DB_PASSWORD='root'
exec bash -c 'php -S 0.0.0.0:8000 -t '\''public'\'' "$ROOT/router.php"'
RUN
echo "-- built"
