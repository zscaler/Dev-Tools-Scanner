#!/usr/bin/env bash
# dev_tool_scanner.sh
# Zscaler Costa Rica — Professional Services
#
# Bash port of dev_tool_scanner.py (Linux / macOS; works on bash 3.2+).
#
# Scans a developer workstation for common dev tools, collects their versions
# and produces: a colour console report, and optionally a plain-text report,
# a self-contained HTML report and a JSON file.
#
# Usage: dev_tool_scanner.sh [-t [FILE]] [-H [FILE]] [--json [FILE]] [--all|-a]
#                            [--no-console] [--outdir DIR] [--force] [-h]

umask 077
shopt -u patsub_replacement 2>/dev/null   # bash 5.2+: make '&' in replacements literal
PROG=dev_tool_scanner.sh
VERSION_TIMEOUT=10

DEFAULT_TEXT=dev_tool_report.txt
DEFAULT_HTML=dev_tool_report.html
DEFAULT_JSON=dev_tool_report.json

# ---------------------------------------------------------------------------
# Tool definitions: category|name|command|version_arg
# ---------------------------------------------------------------------------
TOOL_TABLE='Languages & Runtimes|Python 3|python3|--version
Languages & Runtimes|Python|python|--version
Languages & Runtimes|Node.js|node|--version
Languages & Runtimes|Deno|deno|--version
Languages & Runtimes|Bun|bun|--version
Languages & Runtimes|Ruby|ruby|--version
Languages & Runtimes|PHP|php|--version
Languages & Runtimes|Go|go|version
Languages & Runtimes|Rust (rustc)|rustc|--version
Languages & Runtimes|Java|java|--version
Languages & Runtimes|Swift|swift|--version
Languages & Runtimes|Kotlin|kotlin|-version
Languages & Runtimes|Perl|perl|--version
Languages & Runtimes|.NET|dotnet|--version
Package Managers|npm|npm|--version
Package Managers|Yarn|yarn|--version
Package Managers|pnpm|pnpm|--version
Package Managers|pip3|pip3|--version
Package Managers|Poetry|poetry|--version
Package Managers|uv|uv|--version
Package Managers|Conda|conda|--version
Package Managers|RubyGems (gem)|gem|--version
Package Managers|Bundler|bundle|--version
Package Managers|Cargo|cargo|--version
Package Managers|Composer|composer|--version
Package Managers|Homebrew|brew|--version
Package Managers|Chocolatey|choco|--version
Package Managers|winget|winget|--version
Package Managers|Maven|mvn|--version
Package Managers|Gradle|gradle|--version
Version Managers|nvm|nvm|--version
Version Managers|pyenv|pyenv|--version
Version Managers|rbenv|rbenv|--version
Version Managers|rustup|rustup|--version
Source Control|Git|git|--version
Source Control|GitHub CLI|gh|--version
Source Control|GitLab CLI|glab|--version
Containers|Docker|docker|--version
Containers|Podman|podman|--version
Containers|kubectl|kubectl|version
Containers|Helm|helm|version
Containers|Minikube|minikube|version
Cloud & IaC CLIs|AWS CLI|aws|--version
Cloud & IaC CLIs|Azure CLI|az|--version
Cloud & IaC CLIs|gcloud|gcloud|--version
Cloud & IaC CLIs|Terraform|terraform|--version
Cloud & IaC CLIs|Pulumi|pulumi|version
Cloud & IaC CLIs|Ansible|ansible|--version
Cloud & IaC CLIs|Firebase CLI|firebase|--version
Cloud & IaC CLIs|Vercel CLI|vercel|--version
Cloud & IaC CLIs|Netlify CLI|netlify|--version
Editors & IDEs|VS Code|code|--version
Editors & IDEs|Cursor|cursor|--version
Security & Network|OpenSSL|openssl|version
Security & Network|curl|curl|--version
Security & Network|wget|wget|--version
Security & Network|Snyk|snyk|--version
Databases|PostgreSQL (psql)|psql|--version
Databases|MySQL|mysql|--version
Databases|MongoDB Shell|mongosh|--version
Databases|Redis CLI|redis-cli|--version
Databases|SQLite|sqlite3|--version'

# ---------------------------------------------------------------------------
# Zscaler SSL certificate guidance (static markup, intentionally not escaped)
# Sets CERT_NEEDS (1/0) and CERT_INSTR for the given command name.
# ---------------------------------------------------------------------------
cert_lookup() {
  case $1 in
    python3) CERT_NEEDS=1; CERT_INSTR='Set <code>REQUESTS_CA_BUNDLE</code> and <code>SSL_CERT_FILE</code> env vars to the Zscaler CA bundle path. For pip: <code>pip config set global.cert /path/to/zscaler.pem</code>' ;;
    python) CERT_NEEDS=1; CERT_INSTR='Set <code>REQUESTS_CA_BUNDLE</code> and <code>SSL_CERT_FILE</code> env vars to the Zscaler CA bundle path. For pip: <code>pip config set global.cert /path/to/zscaler.pem</code>' ;;
    node) CERT_NEEDS=1; CERT_INSTR='Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code> env var. Applies to Node.js and all npm/yarn/pnpm operations.' ;;
    deno) CERT_NEEDS=1; CERT_INSTR='Set <code>DENO_CERT=/path/to/zscaler.pem</code> env var.' ;;
    bun) CERT_NEEDS=1; CERT_INSTR='Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code> (Bun respects this variable).' ;;
    ruby) CERT_NEEDS=1; CERT_INSTR='Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. Also append the cert to the Ruby OpenSSL store: <code>gem cert --add zscaler.pem</code>.' ;;
    php) CERT_NEEDS=1; CERT_INSTR='In <code>php.ini</code> set <code>curl.cainfo=/path/to/zscaler.pem</code> and <code>openssl.cafile=/path/to/zscaler.pem</code>.' ;;
    go) CERT_NEEDS=1; CERT_INSTR='Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code> or add the cert to the system trust store. Go uses the system store by default.' ;;
    rustc) CERT_NEEDS=1; CERT_INSTR='Add the Zscaler cert to the system trust store. Rust/Cargo uses <code>SSL_CERT_FILE</code> or the system store.' ;;
    java) CERT_NEEDS=1; CERT_INSTR='Import into the JDK trust store: <code>keytool -import -trustcacerts -alias zscaler -file zscaler.crt -keystore $JAVA_HOME/lib/security/cacerts</code> (password: <em>changeit</em>).' ;;
    swift) CERT_NEEDS=1; CERT_INSTR='Add the Zscaler root CA to the macOS Keychain and trust it for SSL. Swift uses the system keychain.' ;;
    kotlin) CERT_NEEDS=1; CERT_INSTR='Uses JVM trust store. Import with <code>keytool -import -trustcacerts -alias zscaler -file zscaler.crt -keystore $JAVA_HOME/lib/security/cacerts</code>.' ;;
    perl) CERT_NEEDS=1; CERT_INSTR='Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. Install <code>Mozilla::CA</code> and point <code>IO::Socket::SSL</code> to the bundle.' ;;
    dotnet) CERT_NEEDS=1; CERT_INSTR='Add the Zscaler root CA to the system certificate store (Windows: certmgr, macOS: Keychain). .NET uses the OS trust store.' ;;
    npm) CERT_NEEDS=1; CERT_INSTR='Run: <code>npm config set cafile /path/to/zscaler.pem</code>. Or set <code>NODE_EXTRA_CA_CERTS</code>.' ;;
    yarn) CERT_NEEDS=1; CERT_INSTR='Run: <code>yarn config set cafile /path/to/zscaler.pem</code>. Or set <code>NODE_EXTRA_CA_CERTS</code>.' ;;
    pnpm) CERT_NEEDS=1; CERT_INSTR='Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code>. pnpm inherits Node.js CA settings.' ;;
    pip3) CERT_NEEDS=1; CERT_INSTR='Run: <code>pip config set global.cert /path/to/zscaler.pem</code>. Or set <code>REQUESTS_CA_BUNDLE</code>.' ;;
    poetry) CERT_NEEDS=1; CERT_INSTR='Set <code>REQUESTS_CA_BUNDLE=/path/to/zscaler.pem</code>. Poetry uses Python requests under the hood.' ;;
    uv) CERT_NEEDS=1; CERT_INSTR='Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code> or <code>REQUESTS_CA_BUNDLE</code>. uv respects standard Python SSL env vars.' ;;
    conda) CERT_NEEDS=1; CERT_INSTR='Run: <code>conda config --set ssl_verify /path/to/zscaler.pem</code>.' ;;
    gem) CERT_NEEDS=1; CERT_INSTR='Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. You can also run <code>gem cert --add zscaler.pem</code>.' ;;
    bundle) CERT_NEEDS=1; CERT_INSTR='Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code> (Bundler uses Ruby'\''s OpenSSL).' ;;
    cargo) CERT_NEEDS=1; CERT_INSTR='Add the Zscaler cert to the system store or set <code>SSL_CERT_FILE</code>. In <code>~/.cargo/config.toml</code>: <code>[http] cainfo = "/path/to/zscaler.pem"</code>.' ;;
    composer) CERT_NEEDS=1; CERT_INSTR='Run: <code>composer config --global cafile /path/to/zscaler.pem</code>. Or set <code>SSL_CERT_FILE</code>.' ;;
    brew) CERT_NEEDS=1; CERT_INSTR='Add the Zscaler root CA to the macOS Keychain and trust it for SSL. Homebrew uses the system curl/OpenSSL.' ;;
    choco) CERT_NEEDS=1; CERT_INSTR='Add the Zscaler cert to the Windows certificate store (Trusted Root CAs). Chocolatey uses the Windows SSL stack.' ;;
    winget) CERT_NEEDS=0; CERT_INSTR='Uses Windows TLS stack — add Zscaler root CA to Windows Trusted Root Certificate Authorities store via certmgr.msc.' ;;
    mvn) CERT_NEEDS=1; CERT_INSTR='Import into JDK trust store: <code>keytool -import -trustcacerts -alias zscaler -file zscaler.crt -keystore $JAVA_HOME/lib/security/cacerts</code>. Maven uses the JVM trust store.' ;;
    gradle) CERT_NEEDS=1; CERT_INSTR='Import into JDK trust store: <code>keytool -import -trustcacerts -alias zscaler -file zscaler.crt -keystore $JAVA_HOME/lib/security/cacerts</code>. Gradle uses the JVM trust store.' ;;
    nvm) CERT_NEEDS=1; CERT_INSTR='Set <code>NODE_EXTRA_CA_CERTS</code> before using nvm. Also set <code>NVM_NO_PROGRESS=1</code> if needed. nvm uses curl internally: <code>export NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code>.' ;;
    pyenv) CERT_NEEDS=1; CERT_INSTR='Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. pyenv uses curl/wget to download Python builds.' ;;
    rbenv) CERT_NEEDS=1; CERT_INSTR='Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. ruby-build uses curl.' ;;
    rustup) CERT_NEEDS=1; CERT_INSTR='Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. rustup uses the system SSL or OpenSSL.' ;;
    git) CERT_NEEDS=1; CERT_INSTR='Run: <code>git config --global http.sslCAInfo /path/to/zscaler.pem</code>. Or add to system store and run <code>git config --global http.sslBackend schannel</code> (Windows).' ;;
    gh) CERT_NEEDS=1; CERT_INSTR='GitHub CLI uses the system Git config. Set <code>git config --global http.sslCAInfo /path/to/zscaler.pem</code> or add to system trust store.' ;;
    glab) CERT_NEEDS=1; CERT_INSTR='Set <code>GIT_SSL_CAINFO=/path/to/zscaler.pem</code> or configure via <code>git config --global http.sslCAInfo</code>.' ;;
    docker) CERT_NEEDS=1; CERT_INSTR='Add the Zscaler CA to the Docker daemon&#39;s trust store:<br>• <strong>Linux:</strong> copy to <code>/etc/docker/certs.d/</code> or system store + <code>systemctl restart docker</code><br>• <strong>macOS/Windows:</strong> add to Docker Desktop via Settings → Docker Engine or system Keychain/CertStore.' ;;
    podman) CERT_NEEDS=1; CERT_INSTR='Copy the cert to <code>/etc/containers/certs.d/</code> or add to system trust store. Set <code>SSL_CERT_FILE</code> if needed.' ;;
    kubectl) CERT_NEEDS=0; CERT_INSTR='kubectl communicates with the Kubernetes API server — it does not typically make outbound internet SSL calls that Zscaler intercepts. Will work with normal SSL inspection if the cluster API endpoint is not intercepted.' ;;
    helm) CERT_NEEDS=1; CERT_INSTR='Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code> or use <code>helm repo add --ca-file /path/to/zscaler.pem</code>.' ;;
    minikube) CERT_NEEDS=1; CERT_INSTR='Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. Minikube pulls images via Docker — configure Docker trust store as well.' ;;
    aws) CERT_NEEDS=1; CERT_INSTR='Set <code>AWS_CA_BUNDLE=/path/to/zscaler.pem</code>. Or use <code>aws configure set ca_bundle /path/to/zscaler.pem</code>.' ;;
    az) CERT_NEEDS=1; CERT_INSTR='Set <code>REQUESTS_CA_BUNDLE=/path/to/zscaler.pem</code>. Azure CLI uses Python requests.' ;;
    gcloud) CERT_NEEDS=1; CERT_INSTR='Run: <code>gcloud config set core/custom_ca_certs_file /path/to/zscaler.pem</code>. Also set <code>REQUESTS_CA_BUNDLE</code>.' ;;
    terraform) CERT_NEEDS=1; CERT_INSTR='Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code> or <code>TF_CLI_ARGS_apply=-ssl-cert-path=...</code>. Terraform uses the system trust store or SSL_CERT_FILE.' ;;
    pulumi) CERT_NEEDS=1; CERT_INSTR='Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. Pulumi uses the Go HTTP client which respects SSL_CERT_FILE.' ;;
    ansible) CERT_NEEDS=1; CERT_INSTR='In <code>ansible.cfg</code> set: <code>[defaults] ca_file = /path/to/zscaler.pem</code>. Or set <code>SSL_CERT_FILE</code>.' ;;
    firebase) CERT_NEEDS=1; CERT_INSTR='Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code>. Firebase CLI is built on Node.js.' ;;
    vercel) CERT_NEEDS=1; CERT_INSTR='Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code>. Vercel CLI is a Node.js tool.' ;;
    netlify) CERT_NEEDS=1; CERT_INSTR='Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code>. Netlify CLI is a Node.js tool.' ;;
    code) CERT_NEEDS=1; CERT_INSTR='VS Code: Add the Zscaler cert via <code>http.proxyStrictSSL: false</code>. For extension downloads: add the Zscaler cert to the system trust store.' ;;
    cursor) CERT_NEEDS=1; CERT_INSTR='Cursor is Electron/Node-based. Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code> and add to system trust store.' ;;
    openssl) CERT_NEEDS=0; CERT_INSTR='OpenSSL CLI is used to inspect/manage certificates — it does not need the Zscaler cert itself. Works with normal SSL inspection.' ;;
    curl) CERT_NEEDS=1; CERT_INSTR='Use <code>curl --cacert /path/to/zscaler.pem</code> per-call, or set globally: <code>echo ‘cafile=/path/to/zscaler.pem’ >> ~/.curlrc</code>.' ;;
    wget) CERT_NEEDS=1; CERT_INSTR='Add to <code>~/.wgetrc</code>: <code>ca_certificate=/path/to/zscaler.pem</code>. Or use <code>wget --ca-certificate=/path/to/zscaler.pem</code>.' ;;
    snyk) CERT_NEEDS=1; CERT_INSTR='Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code>. Snyk CLI is Node.js-based.' ;;
    psql) CERT_NEEDS=0; CERT_INSTR='psql connects to local/remote DB servers directly — not typically intercepted by Zscaler. Works with normal SSL inspection if connecting to a remote host.' ;;
    mysql) CERT_NEEDS=0; CERT_INSTR='MySQL CLI connects to DB servers directly. Works with normal SSL inspection if connecting to a remote host.' ;;
    mongosh) CERT_NEEDS=0; CERT_INSTR='mongosh connects to MongoDB servers directly. Works with normal SSL inspection if connecting to a remote host.' ;;
    redis-cli) CERT_NEEDS=0; CERT_INSTR='redis-cli connects to Redis servers directly — not typically intercepted by Zscaler.' ;;
    sqlite3) CERT_NEEDS=0; CERT_INSTR='SQLite is a local file-based database — no network connections. No SSL inspection involved.' ;;
    *) CERT_NEEDS=0; CERT_INSTR='This tool typically uses the system SSL trust store. Add the Zscaler root CA certificate to the OS trust store (macOS Keychain / Windows Certificate Store / Linux ca-certificates) and it will work automatically.' ;;
  esac
}

# ---------------------------------------------------------------------------
# Colours (only when stdout is a TTY)
# ---------------------------------------------------------------------------
if [ -t 1 ]; then
  RESET=$'\033[0m'; BOLD=$'\033[1m'; GREEN=$'\033[92m'; RED=$'\033[91m'
  CYAN=$'\033[96m'; DIM=$'\033[2m'
else
  RESET=''; BOLD=''; GREEN=''; RED=''; CYAN=''; DIM=''
fi

# ---------------------------------------------------------------------------
# Small helpers
# ---------------------------------------------------------------------------
repeat_char() {  # repeat_char CHAR COUNT -> REPEAT_OUT
  local s
  printf -v s '%*s' "$2" ''
  REPEAT_OUT=${s// /$1}
}

spaces() {  # spaces N -> SPACES_OUT (empty when N <= 0)
  if [ "$1" -gt 0 ]; then printf -v SPACES_OUT '%*s' "$1" ''; else SPACES_OUT=''; fi
}

pct_of() {  # pct_of FOUND TOTAL -> PCT_OUT (same float maths as Python int(a/b*100))
  if [ "$2" -gt 0 ]; then
    PCT_OUT=$(awk -v a="$1" -v b="$2" 'BEGIN { printf "%d", a / b * 100 }')
  else
    PCT_OUT=0
  fi
}

lower() {  # lower STRING -> LOWER_OUT (no ${var,,} on bash 3.2)
  LOWER_OUT=$(printf '%s' "$1" | LC_ALL=C tr 'A-Z' 'a-z')
}

# html_escape VALUE -> ESC_OUT : escapes & < > " ' (same as Python html.escape(quote=True))
html_escape() {
  local s=$1 out='' c i n
  case $s in
    *[\&\<\>\"\']*) ;;
    *) ESC_OUT=$s; return 0 ;;
  esac
  n=${#s}
  for ((i = 0; i < n; i++)); do
    c=${s:i:1}
    case $c in
      '&') out+='&amp;' ;;
      '<') out+='&lt;' ;;
      '>') out+='&gt;' ;;
      '"') out+='&quot;' ;;
      "'") out+='&#x27;' ;;
      *) out+=$c ;;
    esac
  done
  ESC_OUT=$out
}

# json_escape VALUE -> JSON_OUT : escapes \ " and all control characters
json_escape() {
  local s=$1 out='' c i n code h
  case $s in
    *[\\\"]* | *[[:cntrl:]]*) ;;
    *) JSON_OUT=$s; return 0 ;;
  esac
  n=${#s}
  for ((i = 0; i < n; i++)); do
    c=${s:i:1}
    case $c in
      '\') out+='\\' ;;
      '"') out+='\"' ;;
      $'\n') out+='\n' ;;
      $'\r') out+='\r' ;;
      $'\t') out+='\t' ;;
      $'\b') out+='\b' ;;
      $'\f') out+='\f' ;;
      *)
        if [[ $c == [[:cntrl:]] ]]; then
          printf -v code '%d' "'$c"
          printf -v h '\\u%04x' "$code"
          out+=$h
        else
          out+=$c
        fi
        ;;
    esac
  done
  JSON_OUT=$out
}

# ---------------------------------------------------------------------------
# Cleanup of temporary files on any exit path
# ---------------------------------------------------------------------------
VT_OUT=''; VT_ERR=''; VT_FLAG=''; WRITE_TMP=''
cleanup() {
  [ -n "$VT_OUT" ] && rm -f "$VT_OUT" "$VT_ERR" "$VT_FLAG"
  [ -n "$WRITE_TMP" ] && rm -f "$WRITE_TMP"
  return 0
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# ---------------------------------------------------------------------------
# Core scanner
# ---------------------------------------------------------------------------
# get_tool_path CMD -> TOOL_PATH (absolute path of an executable *file*, or '')
# Uses `command -v`; anything that is not an absolute path to an executable
# regular file (alias, function, builtin, relative PATH entry) is 'not found'.
get_tool_path() {
  local p
  TOOL_PATH=''
  p=$(command -v "$1" 2>/dev/null) || return 0
  case $p in
    /*) [ -f "$p" ] && [ -x "$p" ] && TOOL_PATH=$p ;;
  esac
  return 0
}

# get_tool_version PATH ARG -> VERSION_RESULT
# Runs the absolute path directly (no shell string eval), 10 s timeout, captures
# stdout followed by stderr, returns the first non-empty line (max 120 chars).
get_tool_version() {
  local pid wd line first='' seen=0 more=0 combined
  : >"$VT_OUT"; : >"$VT_ERR"; rm -f "$VT_FLAG"
  "$1" "$2" >"$VT_OUT" 2>"$VT_ERR" </dev/null &
  pid=$!
  (
    sp=''
    trap 'kill "$sp" 2>/dev/null; exit 0' TERM
    sleep "$VERSION_TIMEOUT" & sp=$!
    wait "$sp"
    : >"$VT_FLAG"
    kill -TERM "$pid" 2>/dev/null
    sleep 2 & sp=$!
    wait "$sp"
    kill -KILL "$pid" 2>/dev/null
    exit 0
  ) >/dev/null 2>&1 &
  wd=$!
  { wait "$pid"; } 2>/dev/null
  kill "$wd" 2>/dev/null
  { wait "$wd"; } 2>/dev/null
  if [ -e "$VT_FLAG" ]; then
    VERSION_RESULT='timed out'
    return 0
  fi
  combined=$(cat "$VT_OUT" "$VT_ERR" 2>/dev/null | head -c 65536 | LC_ALL=C tr -d '\000' | LC_ALL=C tr '\r' '\n')
  while IFS= read -r line || [ -n "$line" ]; do
    if [[ $line =~ [^[:space:]] ]]; then
      if [ "$seen" -eq 0 ]; then
        first=$line; seen=1
      else
        more=1; break
      fi
    fi
  done <<<"$combined"
  # Python: output.strip() then first non-empty line
  first=${first#"${first%%[![:space:]]*}"}
  if [ "$more" -eq 0 ]; then first=${first%"${first##*[![:space:]]}"}; fi
  VERSION_RESULT=${first:0:120}
}

R_CAT=(); R_NAME=(); R_CMD=(); R_FOUND=(); R_VER=(); R_PATH=(); CAT_LIST=()

scan_tools() {
  local cat name cmd arg seen c
  while IFS='|' read -r cat name cmd arg; do
    [ -n "$cmd" ] || continue
    R_CAT[${#R_CAT[@]}]=$cat
    R_NAME[${#R_NAME[@]}]=$name
    R_CMD[${#R_CMD[@]}]=$cmd
    seen=0
    for c in "${CAT_LIST[@]}"; do [ "$c" = "$cat" ] && seen=1; done
    [ "$seen" -eq 0 ] && CAT_LIST[${#CAT_LIST[@]}]=$cat
    get_tool_path "$cmd"
    if [ -n "$TOOL_PATH" ]; then
      get_tool_version "$TOOL_PATH" "$arg"
      R_FOUND[${#R_FOUND[@]}]=1
      R_VER[${#R_VER[@]}]=$VERSION_RESULT
      R_PATH[${#R_PATH[@]}]=$TOOL_PATH
    else
      R_FOUND[${#R_FOUND[@]}]=0
      R_VER[${#R_VER[@]}]='—'
      R_PATH[${#R_PATH[@]}]=''
    fi
  done <<<"$TOOL_TABLE"
  TOTAL=${#R_CMD[@]}
  FOUND=0
  for c in "${R_FOUND[@]}"; do FOUND=$((FOUND + c)); done
}

# cat_counts CATEGORY -> CAT_FOUND CAT_TOTAL
cat_counts() {
  local i
  CAT_FOUND=0; CAT_TOTAL=0
  for ((i = 0; i < TOTAL; i++)); do
    if [ "${R_CAT[i]}" = "$1" ]; then
      CAT_TOTAL=$((CAT_TOTAL + 1))
      CAT_FOUND=$((CAT_FOUND + R_FOUND[i]))
    fi
  done
}

# ---------------------------------------------------------------------------
# System information (parallel arrays, insertion-ordered)
# ---------------------------------------------------------------------------
SI_KEYS=(); SI_VALS=()
si_add() { SI_KEYS[${#SI_KEYS[@]}]=$1; SI_VALS[${#SI_VALS[@]}]=$2; }

get_sys_info() {
  local host os rel ver arch proc dist user home shell p n k v line
  host=$(uname -n 2>/dev/null); os=$(uname -s 2>/dev/null); rel=$(uname -r 2>/dev/null)
  ver=$(uname -v 2>/dev/null); arch=$(uname -m 2>/dev/null); proc=$(uname -p 2>/dev/null)
  case $proc in ''|unknown) proc='—' ;; esac
  dist='—'
  if [ "$os" = Darwin ] && command -v sw_vers >/dev/null 2>&1; then
    dist="$(sw_vers -productName 2>/dev/null) $(sw_vers -productVersion 2>/dev/null) ($(sw_vers -buildVersion 2>/dev/null))"
  else
    for f in /etc/os-release /usr/lib/os-release; do
      if [ -r "$f" ]; then
        # parsed, never sourced
        while IFS='=' read -r k v; do
          if [ "$k" = PRETTY_NAME ]; then v=${v#\"}; v=${v%\"}; v=${v#\'}; v=${v%\'}; dist=$v; break; fi
        done <"$f"
        break
      fi
    done
  fi
  user=${USER:-${USERNAME:-—}}
  home=${HOME:-$(cd ~ 2>/dev/null && pwd)}
  shell=${SHELL:-${COMSPEC:-—}}
  p=$PATH; n=${p//[!:]/}
  si_add 'Hostname' "${host:-—}"
  si_add 'OS' "${os:-—}"
  si_add 'OS Release' "${rel:-—}"
  si_add 'OS Version' "${ver:-—}"
  si_add 'OS Distribution' "$dist"
  si_add 'Architecture' "${arch:-—}"
  si_add 'Processor' "$proc"
  si_add 'Scanner runtime' "bash ${BASH_VERSION%%(*}"
  si_add 'User' "$user"
  si_add 'Home' "${home:-—}"
  si_add 'Shell' "$shell"
  si_add 'PATH entries' "$((${#n} + 1))"
}

# ---------------------------------------------------------------------------
# Console report
# ---------------------------------------------------------------------------
print_console_report() {
  local width=80 sep eq i k pad cat items_found items_total name
  repeat_char '─' $width; sep="${DIM}${REPEAT_OUT}${RESET}"
  repeat_char '=' $width; eq="${CYAN}${BOLD}${REPEAT_OUT}${RESET}"

  echo
  echo "$eq"
  echo "${CYAN}${BOLD}  🔍  Developer Tool Scanner${RESET}"
  echo "${DIM}  Zscaler Costa Rica — Professional Services${RESET}"
  echo "$eq"
  echo
  echo "${BOLD}  System Information${RESET}"
  echo "$sep"
  for ((i = 0; i < ${#SI_KEYS[@]}; i++)); do
    k=${SI_KEYS[i]}:
    spaces $((30 - ${#k}))
    echo "  ${BOLD}${k}${RESET}${SPACES_OUT} ${SI_VALS[i]}"
  done
  echo

  for cat in "${CAT_LIST[@]}"; do
    cat_counts "$cat"
    echo "${BOLD}${CYAN}  📦  ${cat}  (${CAT_FOUND}/${CAT_TOTAL})${RESET}"
    echo "$sep"
    for ((i = 0; i < TOTAL; i++)); do
      [ "${R_CAT[i]}" = "$cat" ] || continue
      name=${R_NAME[i]}
      spaces $((28 - ${#name})); pad=$SPACES_OUT
      if [ "${R_FOUND[i]}" -eq 1 ]; then
        spaces 19
        echo "  ${name}${pad}  ${GREEN}${BOLD}✔ installed${RESET}${SPACES_OUT}  ${GREEN}${R_VER[i]}${RESET}"
        spaces 30
        echo "${SPACES_OUT}  ${DIM}  (${R_PATH[i]})${RESET}"
      else
        echo "  ${name}${pad}  ${RED}✘ not found${RESET}"
      fi
    done
    echo
  done

  pct_of "$FOUND" "$TOTAL"
  echo "$eq"
  echo "${BOLD}  Summary: ${FOUND}/${TOTAL} tools installed (${PCT_OUT}%)${RESET}"
  echo "$eq"
}

# ---------------------------------------------------------------------------
# Text report
# ---------------------------------------------------------------------------
build_text_report() {  # $1 = timestamp ; prints report (no trailing newline)
  local ts=$1 w=80 eq dash t='' nl=$'\n' i k cat name pad stat ver
  repeat_char '=' $w; eq=$REPEAT_OUT
  repeat_char '-' $w; dash=$REPEAT_OUT
  t+="${eq}${nl}  Developer Tool Scanner Report${nl}  Zscaler Costa Rica — Professional Services${nl}"
  t+="  Generated: ${ts}${nl}${eq}${nl}${nl}System Information${nl}${dash}${nl}"
  for ((i = 0; i < ${#SI_KEYS[@]}; i++)); do
    k=${SI_KEYS[i]}:
    spaces $((28 - ${#k}))
    t+="  ${k}${SPACES_OUT} ${SI_VALS[i]}${nl}"
  done
  t+="${nl}"
  for cat in "${CAT_LIST[@]}"; do
    cat_counts "$cat"
    t+="${cat}  (${CAT_FOUND}/${CAT_TOTAL})${nl}${dash}${nl}"
    for ((i = 0; i < TOTAL; i++)); do
      [ "${R_CAT[i]}" = "$cat" ] || continue
      name=${R_NAME[i]}
      spaces $((28 - ${#name})); pad=$SPACES_OUT
      if [ "${R_FOUND[i]}" -eq 1 ]; then stat='installed    '; ver=${R_VER[i]}; else stat='NOT FOUND    '; ver=''; fi
      # status column is 14 wide (installed=9 chars, NOT FOUND=9 chars)
      stat="${stat}     "; stat=${stat:0:14}
      t+="  ${name}${pad}  ${stat}  ${ver}${nl}"
      if [ -n "${R_PATH[i]}" ]; then
        spaces 28
        t+="  ${SPACES_OUT}  path: ${R_PATH[i]}${nl}"
      fi
    done
    t+="${nl}"
  done
  t+="${eq}${nl}  Total: ${FOUND}/${TOTAL} tools installed${nl}${eq}"
  printf '%s' "$t"
}

# ---------------------------------------------------------------------------
# HTML report
# ---------------------------------------------------------------------------
CSS_TEXT='
    *, *::before, *::after { box-sizing: border-box; margin: 0; padding: 0; }
    :root {
      --bg: #0f172a; --surface: #1e293b; --surface2: #273549;
      --border: #334155; --text: #e2e8f0; --dim: #94a3b8;
      --accent: #38bdf8; --green: #4ade80; --red: #f87171;
      --yellow: #facc15; --radius: 8px;
    }
    body { background: var(--bg); color: var(--text); font-family: '\''Segoe UI'\'', system-ui, sans-serif; font-size: 14px; }

    /* Navbar */
    .navbar { background: var(--surface); border-bottom: 1px solid var(--border);
      display: flex; align-items: center; gap: 24px; padding: 0 24px;
      position: sticky; top: 0; z-index: 100; flex-wrap: wrap; min-height: 56px; }
    .navbar .brand { display: flex; flex-direction: column; }
    .navbar .brand-title { font-size: 16px; font-weight: 700; color: var(--accent); }
    .navbar .brand-sub   { font-size: 11px; color: var(--dim); }
    .navbar .nav-links   { display: flex; gap: 12px; flex-wrap: wrap; flex: 1; }
    .navbar .nav-links a { color: var(--dim); text-decoration: none; font-size: 12px;
      padding: 4px 8px; border-radius: 4px; transition: all .15s; white-space: nowrap; }
    .navbar .nav-links a:hover { color: var(--accent); background: rgba(56,189,248,.08); }
    .navbar .search-wrap { margin-left: auto; }
    #search { background: var(--surface2); border: 1px solid var(--border); border-radius: 20px;
      color: var(--text); padding: 6px 14px; font-size: 13px; outline: none; width: 220px;
      transition: border-color .15s; }
    #search:focus { border-color: var(--accent); }

    /* Hero */
    .hero { padding: 40px 24px 24px; max-width: 1100px; margin: 0 auto; }
    .hero h1 { font-size: 28px; font-weight: 800; color: var(--accent); margin-bottom: 4px; }
    .hero .sub { color: var(--dim); font-size: 13px; margin-bottom: 24px; }

    /* Summary pills */
    .summary-pills { display: flex; gap: 12px; flex-wrap: wrap; margin-bottom: 28px; }
    .pill { padding: 8px 20px; border-radius: 24px; font-size: 13px; font-weight: 600; }
    .pill-green  { background: rgba(74,222,128,.15); color: var(--green); border: 1px solid rgba(74,222,128,.3); }
    .pill-red    { background: rgba(248,113,113,.15); color: var(--red);   border: 1px solid rgba(248,113,113,.3); }
    .pill-accent { background: rgba(56,189,248,.15);  color: var(--accent);border: 1px solid rgba(56,189,248,.3); }

    /* Stat cards */
    .stat-grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(220px,1fr)); gap: 12px; margin-bottom: 36px; }
    .stat-card { background: var(--surface); border: 1px solid var(--border); border-radius: var(--radius); padding: 16px; }
    .stat-cat  { font-size: 11px; color: var(--dim); text-transform: uppercase; letter-spacing: .05em; margin-bottom: 8px; }
    .stat-num  { font-size: 28px; font-weight: 800; color: var(--accent); line-height: 1; margin-bottom: 10px; }
    .stat-total{ font-size: 16px; color: var(--dim); font-weight: 400; }
    .stat-bar  { height: 4px; background: var(--border); border-radius: 2px; overflow: hidden; }
    .stat-fill { height: 100%; background: var(--accent); border-radius: 2px; }

    /* System info */
    .sysinfo-section { background: var(--surface); border: 1px solid var(--border);
      border-radius: var(--radius); padding: 20px; margin-bottom: 32px; max-width: 1100px; margin-left: auto; margin-right: auto; }
    .sysinfo-section h2 { font-size: 15px; margin-bottom: 12px; color: var(--accent); }
    .sysinfo-table { width: 100%; border-collapse: collapse; }
    .sysinfo-table td { padding: 5px 12px; color: var(--dim); font-size: 12px; }
    .sysinfo-table .si-key { color: var(--text); font-weight: 600; width: 180px; }

    /* Tool sections */
    .tool-section { max-width: 1100px; margin: 0 auto 40px; }
    .section-header { display: flex; align-items: center; gap: 12px; margin-bottom: 12px; }
    .section-header h2 { font-size: 18px; font-weight: 700; }
    .section-badge { background: var(--surface2); border: 1px solid var(--border);
      border-radius: 12px; padding: 2px 10px; font-size: 12px; color: var(--dim); }

    /* Table */
    .tool-table { width: 100%; border-collapse: collapse; background: var(--surface);
      border: 1px solid var(--border); border-radius: var(--radius); overflow: hidden; }
    .tool-table thead { background: var(--surface2); }
    .tool-table th { padding: 10px 14px; text-align: left; font-size: 12px; font-weight: 600;
      color: var(--dim); text-transform: uppercase; letter-spacing: .05em; border-bottom: 1px solid var(--border); }
    .tool-table td { padding: 10px 14px; border-bottom: 1px solid rgba(51,65,85,.6); vertical-align: middle; }
    .tool-table tr:last-child td { border-bottom: none; }
    .tool-table tr:hover td { background: rgba(56,189,248,.04); }

    .tool-name { font-weight: 600; display: block; }
    .tool-cmd  { font-size: 11px; color: var(--dim); background: var(--surface2);
      border-radius: 4px; padding: 1px 6px; margin-top: 2px; display: inline-block; }
    .ver-cell  { font-family: monospace; font-size: 12px; color: var(--dim); max-width: 260px;
      overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
    .path-cell code { font-size: 11px; color: var(--dim); word-break: break-all; }

    /* Status badges */
    .status-badge { display: inline-flex; align-items: center; gap: 4px;
      padding: 3px 10px; border-radius: 12px; font-size: 12px; font-weight: 600; white-space: nowrap; }
    .status-found   { background: rgba(74,222,128,.15); color: var(--green); border: 1px solid rgba(74,222,128,.3); }
    .status-missing { background: rgba(248,113,113,.12); color: var(--red);   border: 1px solid rgba(248,113,113,.3); }

    /* Cert badges */
    .badge { display: inline-flex; align-items: center; gap: 4px;
      padding: 3px 10px; border-radius: 12px; font-size: 11px; font-weight: 700;
      cursor: pointer; white-space: nowrap; }
    .cert-required { background: rgba(245,158,11,.18); color: #f59e0b; border: 1px solid rgba(245,158,11,.35); }
    .cert-auto     { background: rgba(16,185,129,.15);  color: #10b981; border: 1px solid rgba(16,185,129,.3); }
    .cert-na       { background: rgba(100,116,139,.15); color: #94a3b8; border: 1px solid rgba(100,116,139,.3); cursor: default; }

    /* Cert details */
    .cert-details summary { list-style: none; cursor: pointer; }
    .cert-details summary::-webkit-details-marker { display: none; }
    .cert-instr {
      margin-top: 8px; padding: 10px 12px;
      background: var(--surface2); border-left: 3px solid #f59e0b;
      border-radius: 0 6px 6px 0; font-size: 12px; color: var(--dim);
      line-height: 1.6; max-width: 420px;
    }
    .cert-auto + .cert-instr, details.cert-details[open] .cert-instr { border-left-color: #10b981; }

    /* Hidden rows */
    tr.hidden { display: none; }

    /* Footer */
    .footer { text-align: center; padding: 32px 24px; color: var(--dim); font-size: 12px;
      border-top: 1px solid var(--border); margin-top: 40px; }
    '

JS_TEXT='
    const searchBox = document.getElementById('\''search'\'');
    searchBox.addEventListener('\''input'\'', () => {
      const q = searchBox.value.toLowerCase().trim();
      document.querySelectorAll('\''.tool-table tbody tr'\'').forEach(row => {
        if (!q) { row.classList.remove('\''hidden'\''); return; }
        const name   = row.dataset.name  || '\'''\'';
        const cmd    = row.dataset.cmd   || '\'''\'';
        const status = row.dataset.status|| '\'''\'';
        const cells  = Array.from(row.querySelectorAll('\''td'\'')).map(td => td.textContent.toLowerCase()).join('\'' '\'');
        row.classList.toggle('\''hidden'\'', !name.includes(q) && !cmd.includes(q) && !cells.includes(q));
      });
    });
    '

cert_cell() {  # cert_cell INDEX -> CELL_OUT
  if [ "${R_FOUND[$1]}" -ne 1 ]; then
    CELL_OUT='<td><span class="badge cert-na">— Not Installed</span></td>'
    return 0
  fi
  cert_lookup "${R_CMD[$1]}"
  local badge
  if [ "$CERT_NEEDS" -eq 1 ]; then
    badge='<span class="badge cert-required">⚠ Cert Required</span>'
  else
    badge='<span class="badge cert-auto">✔ Auto</span>'
  fi
  CELL_OUT="<td><details class=\"cert-details\"><summary>${badge}</summary><div class=\"cert-instr\">${CERT_INSTR}</div></details></td>"
}

build_html_report() {  # $1 = timestamp ; prints report (no trailing newline)
  local ts=$1 nl=$'\n' h='' nav='' stat_cards='' sysrows='' tables='' cat anchor i cf ct cp rows
  local missing=$((TOTAL - FOUND)) pct name_l cmd_l ver path icon text cls st
  pct_of "$FOUND" "$TOTAL"; pct=$PCT_OUT

  local first=1
  for cat in "${CAT_LIST[@]}"; do
    anchor=${cat// /-}; lower "$anchor"; anchor=${LOWER_OUT//&/and}
    html_escape "$anchor"; local a=$ESC_OUT
    html_escape "$cat"
    [ "$first" -eq 1 ] || nav+=$nl
    first=0
    nav+="<a href=\"#${a}\">${ESC_OUT}</a>"
  done

  for cat in "${CAT_LIST[@]}"; do
    cat_counts "$cat"; cf=$CAT_FOUND; ct=$CAT_TOTAL
    pct_of "$cf" "$ct"; cp=$PCT_OUT
    html_escape "$cat"
    stat_cards+="<div class=\"stat-card\"><div class=\"stat-cat\">${ESC_OUT}</div><div class=\"stat-num\">${cf}<span class=\"stat-total\">/${ct}</span></div><div class=\"stat-bar\"><div class=\"stat-fill\" style=\"width:${cp}%\"></div></div></div>${nl}"
  done

  for cat in "${CAT_LIST[@]}"; do
    anchor=${cat// /-}; lower "$anchor"; anchor=${LOWER_OUT//&/and}
    cat_counts "$cat"; cf=$CAT_FOUND; ct=$CAT_TOTAL
    rows=''
    for ((i = 0; i < TOTAL; i++)); do
      [ "${R_CAT[i]}" = "$cat" ] || continue
      if [ "${R_FOUND[i]}" -eq 1 ]; then
        cls=status-found; icon='✔'; text=Installed; st=found; ver=${R_VER[i]}
      else
        cls=status-missing; icon='✘'; text='Not found'; st=missing; ver='—'
      fi
      path=${R_PATH[i]:-—}
      cert_cell "$i"
      lower "${R_NAME[i]}"; html_escape "$LOWER_OUT"; name_l=$ESC_OUT
      lower "${R_CMD[i]}"; html_escape "$LOWER_OUT"; cmd_l=$ESC_OUT
      rows+="<tr data-name=\"${name_l}\"     data-cmd=\"${cmd_l}\"     data-status=\"${st}\"     data-instr=\"${cmd_l}\">"
      html_escape "${R_NAME[i]}"; rows+="<td><span class=\"tool-name\">${ESC_OUT}</span>"
      html_escape "${R_CMD[i]}"; rows+="    <code class=\"tool-cmd\">${ESC_OUT}</code></td>"
      html_escape "$icon"; local ie=$ESC_OUT
      html_escape "$text"; rows+="<td><span class=\"status-badge ${cls}\">${ie} ${ESC_OUT}</span></td>"
      html_escape "$ver"; rows+="<td class=\"ver-cell\">${ESC_OUT}</td>"
      html_escape "$path"; rows+="<td class=\"path-cell\"><code>${ESC_OUT}</code></td>"
      rows+="${CELL_OUT}</tr>${nl}"
    done
    html_escape "$anchor"; local ea=$ESC_OUT
    html_escape "$cat"; local ec=$ESC_OUT
    tables+="<section id=\"${ea}\" class=\"tool-section\"><div class=\"section-header\"><h2>📦 ${ec}</h2><span class=\"section-badge\">${cf}/${ct}</span></div><table class=\"tool-table\"><thead><tr><th>Tool</th><th>Status</th><th>Version</th><th>Path</th><th>🔒 Zscaler SSL</th></tr></thead><tbody>${rows}</tbody></table></section>${nl}"
  done

  for ((i = 0; i < ${#SI_KEYS[@]}; i++)); do
    html_escape "${SI_KEYS[i]}"; sysrows+="<tr><td class=\"si-key\">${ESC_OUT}</td>"
    html_escape "${SI_VALS[i]}"; sysrows+="<td>${ESC_OUT}</td></tr>"
  done

  html_escape "$ts"; local ets=$ESC_OUT
  h+='<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Dev Tool Scanner Report</title>
<style>'
  h+=$CSS_TEXT
  h+='</style>
</head>
<body>

<nav class="navbar">
  <div class="brand">
    <span class="brand-title">🔍 Dev Tool Scanner</span>
    <span class="brand-sub">Professional Services</span>
  </div>
  <div class="nav-links">'
  h+=$nav
  h+='</div>
  <div class="search-wrap"><input id="search" type="search" placeholder="🔍 Filter tools…"></div>
</nav>

<div class="hero">
  <h1>Developer Tool Scanner</h1>
  <p class="sub">Generated: '
  h+=$ets
  h+='</p>

  <div class="summary-pills">
    <span class="pill pill-green">✔ '
  h+=$FOUND
  h+=' Installed</span>
    <span class="pill pill-red">✘ '
  h+=$missing
  h+=' Missing</span>
    <span class="pill pill-accent">📊 '
  h+=$pct
  h+='% Coverage</span>
  </div>

  <div class="stat-grid">
'
  h+=$stat_cards
  h+='
  </div>
</div>

<div class="sysinfo-section">
  <h2>⚙ System Information</h2>
  <table class="sysinfo-table"><tbody>'
  h+=$sysrows
  h+='</tbody></table>
</div>

'
  h+=$tables
  h+='

<footer class="footer">
  Developer Tool Scanner &nbsp;·&nbsp; Zscaler Costa Rica &nbsp;·&nbsp; Professional Services<br>
  Generated '
  h+=$ets
  h+='
</footer>

<script>'
  h+=$JS_TEXT
  h+='</script>
</body>
</html>'
  printf '%s' "$h"
}

# ---------------------------------------------------------------------------
# JSON report (same layout as Python json.dumps(indent=2))
# ---------------------------------------------------------------------------
build_json_report() {  # $1 = timestamp
  local j='' nl=$'\n' i sep
  json_escape "$1"
  j+="{${nl}  \"timestamp\": \"${JSON_OUT}\",${nl}  \"system\": {${nl}"
  for ((i = 0; i < ${#SI_KEYS[@]}; i++)); do
    sep=','; [ "$i" -eq $((${#SI_KEYS[@]} - 1)) ] && sep=''
    json_escape "${SI_KEYS[i]}"; j+="    \"${JSON_OUT}\": "
    json_escape "${SI_VALS[i]}"; j+="\"${JSON_OUT}\"${sep}${nl}"
  done
  j+="  },${nl}  \"tools\": [${nl}"
  for ((i = 0; i < TOTAL; i++)); do
    sep=','; [ "$i" -eq $((TOTAL - 1)) ] && sep=''
    j+="    {${nl}"
    json_escape "${R_CAT[i]}"; j+="      \"category\": \"${JSON_OUT}\",${nl}"
    json_escape "${R_NAME[i]}"; j+="      \"name\": \"${JSON_OUT}\",${nl}"
    json_escape "${R_CMD[i]}"; j+="      \"cmd\": \"${JSON_OUT}\",${nl}"
    if [ "${R_FOUND[i]}" -eq 1 ]; then
      j+="      \"found\": true,${nl}"
      json_escape "${R_VER[i]}"; j+="      \"version\": \"${JSON_OUT}\",${nl}"
      json_escape "${R_PATH[i]}"; j+="      \"path\": \"${JSON_OUT}\"${nl}"
    else
      j+="      \"found\": false,${nl}"
      j+="      \"version\": \"\\u2014\",${nl}"
      j+="      \"path\": null${nl}"
    fi
    j+="    }${sep}${nl}"
  done
  j+="  ]${nl}}"
  printf '%s' "$j"
}

# ---------------------------------------------------------------------------
# Safe report output
# ---------------------------------------------------------------------------
ERRMSG=''

# realpath_pure PATH -> REALPATH_RESULT : portable realpath (works on stock macOS,
# which has no `readlink -f`); resolves symlinks component by component and
# processes '..' after symlink expansion, like Python's os.path.realpath.
realpath_pure() {
  local path=$1 cur='' rest comp next target depth=0
  case $path in /*) ;; *) path=$PWD/$path ;; esac
  rest=${path#/}
  while [ -n "$rest" ]; do
    comp=${rest%%/*}
    if [ "$comp" = "$rest" ]; then rest=''; else rest=${rest#*/}; fi
    case $comp in
      '' | .) continue ;;
      ..) cur=${cur%/*}; continue ;;
    esac
    next=$cur/$comp
    if [ -L "$next" ]; then
      depth=$((depth + 1))
      [ "$depth" -le 40 ] || return 1
      target=$(readlink "$next") || return 1
      case $target in
        /*) cur=''; rest=${target#/}${rest:+/$rest} ;;
        *) rest=$target${rest:+/$rest} ;;
      esac
    else
      cur=$next
    fi
  done
  REALPATH_RESULT=${cur:-/}
}

# resolve_output_path OUTDIR REQUESTED -> RESOLVED (returns 1 + ERRMSG if unsafe)
resolve_output_path() {
  local outdir=$1 req=$2 root cand res
  realpath_pure "$outdir" || { ERRMSG="cannot resolve output directory: '$outdir'"; return 1; }
  root=$REALPATH_RESULT
  case $req in /*) cand=$req ;; *) cand=${root%/}/$req ;; esac
  realpath_pure "$cand" || { ERRMSG="cannot resolve output path: '$req'"; return 1; }
  res=$REALPATH_RESULT
  if [ "$res" = "$root" ]; then ERRMSG="output path escapes output directory: '$req'"; return 1; fi
  case $res in
    "${root%/}"/*) ;;
    *) ERRMSG="output path escapes output directory: '$req'"; return 1 ;;
  esac
  if [ -L "$cand" ]; then ERRMSG="refusing to write through symlink: '$req'"; return 1; fi
  RESOLVED=$res
}

file_mode() {  # file_mode PATH -> MODE_OUT (octal, GNU or BSD stat)
  MODE_OUT=$(stat -c %a "$1" 2>/dev/null) || MODE_OUT=$(stat -f %Lp "$1" 2>/dev/null) || MODE_OUT=''
}

# safe_write OUTDIR REQUESTED CONTENT FORCE -> SAVED_PATH
safe_write() {
  local outdir=$1 req=$2 content=$3 force=$4 target dir
  resolve_output_path "$outdir" "$req" || return 1
  target=$RESOLVED
  if [ "$force" -ne 1 ] && { [ -e "$target" ] || [ -L "$target" ]; }; then
    ERRMSG="'$req' already exists (use --force to overwrite)"; return 1
  fi
  if [ -d "$target" ]; then ERRMSG="'$req' is a directory"; return 1; fi
  dir=${target%/*}; [ -n "$dir" ] || dir=/
  mkdir -p "$dir" 2>/dev/null || { ERRMSG="cannot create directory for '$req'"; return 1; }
  # mkdir -p may have followed new links; re-verify containment
  resolve_output_path "$outdir" "$req" || return 1
  WRITE_TMP=$(mktemp "${dir%/}/.tmp_scanner_XXXXXX") || { WRITE_TMP=''; ERRMSG="cannot create temporary file for '$req'"; return 1; }
  chmod 600 "$WRITE_TMP" 2>/dev/null
  if ! printf '%s' "$content" >"$WRITE_TMP"; then
    ERRMSG="write failed for '$req'"; return 1
  fi
  if [ -L "$target" ]; then ERRMSG="refusing to write through symlink: '$req'"; return 1; fi
  if [ -e "$target" ]; then
    file_mode "$target"
    [ -n "$MODE_OUT" ] && chmod "$MODE_OUT" "$WRITE_TMP" 2>/dev/null   # keep existing perms
  fi
  if ! mv -f "$WRITE_TMP" "$target" 2>/dev/null; then
    ERRMSG="cannot move report into place: '$req'"; return 1
  fi
  WRITE_TMP=''
  SAVED_PATH=$target
}

# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------
usage() {
  cat <<EOF
usage: $PROG [-h] [-t [FILE]] [-H [FILE]] [--no-console] [--json [FILE]]
                           [--all] [--outdir DIR] [--force]

Scan a developer workstation for common dev tools and report their versions
and installation paths.

Produced by Zscaler Costa Rica — Professional Services.

options:
  -h, --help            show this help message and exit
  -t, --text [FILE]     Write plain-text report to FILE (default: $DEFAULT_TEXT)
  -H, --html [FILE]     Write HTML report to FILE (default: $DEFAULT_HTML)
  --no-console          Suppress the terminal output
  --json [FILE]         Write JSON results to FILE (default: $DEFAULT_JSON)
  --all, -a             Shortcut: write text, HTML, and JSON reports with default filenames
  --outdir DIR          Directory all report files must stay inside (default: current directory)
  --force               Allow overwriting existing report files
EOF
}

usage_error() {
  usage | head -n 2 >&2
  echo "$PROG: error: $1" >&2
  exit 2
}

OPT_TEXT=''; OPT_HTML=''; OPT_JSON=''; OPT_ALL=0; OPT_NOCONSOLE=0; OPT_FORCE=0; OUTDIR=''

# optional_value DEFAULT NEXT_ARG... ; sets OPT_VALUE and OPT_SHIFT (1 if NEXT consumed)
parse_args() {
  local v d val
  while [ $# -gt 0 ]; do
    case $1 in
      -h | --help) usage; exit 0 ;;
      -t | --text | -H | --html | --json)
        case $1 in -t | --text) v=OPT_TEXT; d=$DEFAULT_TEXT ;; -H | --html) v=OPT_HTML; d=$DEFAULT_HTML ;; *) v=OPT_JSON; d=$DEFAULT_JSON ;; esac
        val=$d
        if [ $# -gt 1 ]; then
          case $2 in -*) ;; *) val=$2; shift ;; esac
        fi
        printf -v "$v" '%s' "$val"
        ;;
      --text=*) OPT_TEXT=${1#--text=} ;;
      --html=*) OPT_HTML=${1#--html=} ;;
      --json=*) OPT_JSON=${1#--json=} ;;
      -t=*) OPT_TEXT=${1#-t=} ;;
      -H=*) OPT_HTML=${1#-H=} ;;
      -t?*) OPT_TEXT=${1#-t} ;;
      -H?*) OPT_HTML=${1#-H} ;;
      --no-console) OPT_NOCONSOLE=1 ;;
      --all | -a) OPT_ALL=1 ;;
      --force) OPT_FORCE=1 ;;
      --outdir)
        if [ $# -lt 2 ]; then usage_error 'argument --outdir: expected one argument'; fi
        case $2 in -*) usage_error 'argument --outdir: expected one argument' ;; esac
        OUTDIR=$2; shift
        ;;
      --outdir=*) OUTDIR=${1#--outdir=} ;;
      *) usage_error "unrecognized arguments: $1" ;;
    esac
    shift
  done
}

main() {
  parse_args "$@"
  [ -n "$OUTDIR" ] || OUTDIR=$PWD
  if [ "$OPT_ALL" -eq 1 ]; then
    OPT_TEXT=${OPT_TEXT:-$DEFAULT_TEXT}
    OPT_HTML=${OPT_HTML:-$DEFAULT_HTML}
    OPT_JSON=${OPT_JSON:-$DEFAULT_JSON}
  fi

  # Validate every output path up front, before the (slow) scan
  local name
  for name in "$OPT_TEXT" "$OPT_HTML" "$OPT_JSON"; do
    [ -n "$name" ] || continue
    resolve_output_path "$OUTDIR" "$name" || usage_error "$ERRMSG"
    if [ "$OPT_FORCE" -ne 1 ] && { [ -e "$RESOLVED" ] || [ -L "$RESOLVED" ]; }; then
      usage_error "'$name' already exists (use --force to overwrite)"
    fi
  done

  local timestamp
  timestamp=$(date '+%Y-%m-%d %H:%M:%S')
  get_sys_info

  VT_OUT=$(mktemp "${TMPDIR:-/tmp}/dts_out.XXXXXX") || { echo "$PROG: error: cannot create temporary file" >&2; exit 1; }
  VT_ERR=$(mktemp "${TMPDIR:-/tmp}/dts_err.XXXXXX") || { echo "$PROG: error: cannot create temporary file" >&2; exit 1; }
  VT_FLAG="$VT_OUT.timeout"

  printf '%s\n' "${CYAN}${NL}  Scanning tools…${RESET}"
  scan_tools

  [ "$OPT_NOCONSOLE" -eq 1 ] || print_console_report

  local report
  if [ -n "$OPT_TEXT" ]; then
    report=$(build_text_report "$timestamp")
    safe_write "$OUTDIR" "$OPT_TEXT" "$report" "$OPT_FORCE" || { echo "$PROG: error: $ERRMSG" >&2; exit 1; }
    echo "${GREEN}  ✔ Text report saved → ${SAVED_PATH}${RESET}"
  fi
  if [ -n "$OPT_HTML" ]; then
    report=$(build_html_report "$timestamp")
    safe_write "$OUTDIR" "$OPT_HTML" "$report" "$OPT_FORCE" || { echo "$PROG: error: $ERRMSG" >&2; exit 1; }
    echo "${GREEN}  ✔ HTML report saved → ${SAVED_PATH}${RESET}"
  fi
  if [ -n "$OPT_JSON" ]; then
    report=$(build_json_report "$timestamp")
    safe_write "$OUTDIR" "$OPT_JSON" "$report" "$OPT_FORCE" || { echo "$PROG: error: $ERRMSG" >&2; exit 1; }
    echo "${GREEN}  ✔ JSON report saved → ${SAVED_PATH}${RESET}"
  fi
  echo
}

NL=$'\n'
main "$@"
