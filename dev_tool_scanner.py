#!/usr/bin/env python3
"""
dev_tool_scanner.py
Zscaler Costa Rica — Professional Services

Scans a developer workstation for common dev tools (languages, package managers,
version managers, CLIs, editors, etc.), collects their versions, and produces
three report formats:
  1. Colour-coded terminal output
  2. Plain-text report file
  3. Self-contained HTML report (single file, no external deps)
"""

import subprocess
import shutil
import sys
import os
import json
import datetime
import platform
import argparse
import html
import tempfile
from pathlib import Path


# ---------------------------------------------------------------------------
# Tool definitions
# ---------------------------------------------------------------------------
TOOLS = [
    # ── Languages & Runtimes ──────────────────────────────────────────────
    {"category": "Languages & Runtimes",  "name": "Python 3",        "cmd": "python3",   "version_arg": "--version"},
    {"category": "Languages & Runtimes",  "name": "Python",          "cmd": "python",    "version_arg": "--version"},
    {"category": "Languages & Runtimes",  "name": "Node.js",         "cmd": "node",      "version_arg": "--version"},
    {"category": "Languages & Runtimes",  "name": "Deno",            "cmd": "deno",      "version_arg": "--version"},
    {"category": "Languages & Runtimes",  "name": "Bun",             "cmd": "bun",       "version_arg": "--version"},
    {"category": "Languages & Runtimes",  "name": "Ruby",            "cmd": "ruby",      "version_arg": "--version"},
    {"category": "Languages & Runtimes",  "name": "PHP",             "cmd": "php",       "version_arg": "--version"},
    {"category": "Languages & Runtimes",  "name": "Go",              "cmd": "go",        "version_arg": "version"},
    {"category": "Languages & Runtimes",  "name": "Rust (rustc)",    "cmd": "rustc",     "version_arg": "--version"},
    {"category": "Languages & Runtimes",  "name": "Java",            "cmd": "java",      "version_arg": "--version"},
    {"category": "Languages & Runtimes",  "name": "Swift",           "cmd": "swift",     "version_arg": "--version"},
    {"category": "Languages & Runtimes",  "name": "Kotlin",          "cmd": "kotlin",    "version_arg": "-version"},
    {"category": "Languages & Runtimes",  "name": "Perl",            "cmd": "perl",      "version_arg": "--version"},
    {"category": "Languages & Runtimes",  "name": ".NET",            "cmd": "dotnet",    "version_arg": "--version"},
    # ── Package Managers ──────────────────────────────────────────────────
    {"category": "Package Managers",      "name": "npm",             "cmd": "npm",       "version_arg": "--version"},
    {"category": "Package Managers",      "name": "Yarn",            "cmd": "yarn",      "version_arg": "--version"},
    {"category": "Package Managers",      "name": "pnpm",            "cmd": "pnpm",      "version_arg": "--version"},
    {"category": "Package Managers",      "name": "pip3",            "cmd": "pip3",      "version_arg": "--version"},
    {"category": "Package Managers",      "name": "Poetry",          "cmd": "poetry",    "version_arg": "--version"},
    {"category": "Package Managers",      "name": "uv",              "cmd": "uv",        "version_arg": "--version"},
    {"category": "Package Managers",      "name": "Conda",           "cmd": "conda",     "version_arg": "--version"},
    {"category": "Package Managers",      "name": "RubyGems (gem)",  "cmd": "gem",       "version_arg": "--version"},
    {"category": "Package Managers",      "name": "Bundler",         "cmd": "bundle",    "version_arg": "--version"},
    {"category": "Package Managers",      "name": "Cargo",           "cmd": "cargo",     "version_arg": "--version"},
    {"category": "Package Managers",      "name": "Composer",        "cmd": "composer",  "version_arg": "--version"},
    {"category": "Package Managers",      "name": "Homebrew",        "cmd": "brew",      "version_arg": "--version"},
    {"category": "Package Managers",      "name": "Chocolatey",      "cmd": "choco",     "version_arg": "--version"},
    {"category": "Package Managers",      "name": "winget",          "cmd": "winget",    "version_arg": "--version"},
    {"category": "Package Managers",      "name": "Maven",           "cmd": "mvn",       "version_arg": "--version"},
    {"category": "Package Managers",      "name": "Gradle",          "cmd": "gradle",    "version_arg": "--version"},
    # ── Version Managers ─────────────────────────────────────────────────
    {"category": "Version Managers",      "name": "nvm",             "cmd": "nvm",       "version_arg": "--version"},
    {"category": "Version Managers",      "name": "pyenv",           "cmd": "pyenv",     "version_arg": "--version"},
    {"category": "Version Managers",      "name": "rbenv",           "cmd": "rbenv",     "version_arg": "--version"},
    {"category": "Version Managers",      "name": "rustup",          "cmd": "rustup",    "version_arg": "--version"},
    # ── Source Control ────────────────────────────────────────────────────
    {"category": "Source Control",        "name": "Git",             "cmd": "git",       "version_arg": "--version"},
    {"category": "Source Control",        "name": "GitHub CLI",      "cmd": "gh",        "version_arg": "--version"},
    {"category": "Source Control",        "name": "GitLab CLI",      "cmd": "glab",      "version_arg": "--version"},
    # ── Containers & Orchestration ────────────────────────────────────────
    {"category": "Containers",            "name": "Docker",          "cmd": "docker",    "version_arg": "--version"},
    {"category": "Containers",            "name": "Podman",          "cmd": "podman",    "version_arg": "--version"},
    {"category": "Containers",            "name": "kubectl",         "cmd": "kubectl",   "version_arg": "version"},
    {"category": "Containers",            "name": "Helm",            "cmd": "helm",      "version_arg": "version"},
    {"category": "Containers",            "name": "Minikube",        "cmd": "minikube",  "version_arg": "version"},
    # ── Cloud CLIs ────────────────────────────────────────────────────────
    {"category": "Cloud & IaC CLIs",      "name": "AWS CLI",         "cmd": "aws",       "version_arg": "--version"},
    {"category": "Cloud & IaC CLIs",      "name": "Azure CLI",       "cmd": "az",        "version_arg": "--version"},
    {"category": "Cloud & IaC CLIs",      "name": "gcloud",          "cmd": "gcloud",    "version_arg": "--version"},
    {"category": "Cloud & IaC CLIs",      "name": "Terraform",       "cmd": "terraform", "version_arg": "--version"},
    {"category": "Cloud & IaC CLIs",      "name": "Pulumi",          "cmd": "pulumi",    "version_arg": "version"},
    {"category": "Cloud & IaC CLIs",      "name": "Ansible",         "cmd": "ansible",   "version_arg": "--version"},
    {"category": "Cloud & IaC CLIs",      "name": "Firebase CLI",    "cmd": "firebase",  "version_arg": "--version"},
    {"category": "Cloud & IaC CLIs",      "name": "Vercel CLI",      "cmd": "vercel",    "version_arg": "--version"},
    {"category": "Cloud & IaC CLIs",      "name": "Netlify CLI",     "cmd": "netlify",   "version_arg": "--version"},
    # ── Editors / IDEs ────────────────────────────────────────────────────
    {"category": "Editors & IDEs",        "name": "VS Code",         "cmd": "code",      "version_arg": "--version"},
    {"category": "Editors & IDEs",        "name": "Cursor",          "cmd": "cursor",    "version_arg": "--version"},
    # ── Security & Network ───────────────────────────────────────────────
    {"category": "Security & Network",    "name": "OpenSSL",         "cmd": "openssl",   "version_arg": "version"},
    {"category": "Security & Network",    "name": "curl",            "cmd": "curl",      "version_arg": "--version"},
    {"category": "Security & Network",    "name": "wget",            "cmd": "wget",      "version_arg": "--version"},
    {"category": "Security & Network",    "name": "Snyk",            "cmd": "snyk",      "version_arg": "--version"},
    # ── Databases ────────────────────────────────────────────────────────
    {"category": "Databases",             "name": "PostgreSQL (psql)","cmd": "psql",     "version_arg": "--version"},
    {"category": "Databases",             "name": "MySQL",           "cmd": "mysql",     "version_arg": "--version"},
    {"category": "Databases",             "name": "MongoDB Shell",   "cmd": "mongosh",   "version_arg": "--version"},
    {"category": "Databases",             "name": "Redis CLI",       "cmd": "redis-cli", "version_arg": "--version"},
    {"category": "Databases",             "name": "SQLite",          "cmd": "sqlite3",   "version_arg": "--version"},
]

# ---------------------------------------------------------------------------
# Zscaler SSL Certificate Guidance
# ---------------------------------------------------------------------------
ZSCALER_CERT_GUIDANCE = {
    # Languages & Runtimes
    "python3":   {"needs_cert": True,  "instructions": "Set <code>REQUESTS_CA_BUNDLE</code> and <code>SSL_CERT_FILE</code> env vars to the Zscaler CA bundle path. For pip: <code>pip config set global.cert /path/to/zscaler.pem</code>"},
    "python":    {"needs_cert": True,  "instructions": "Set <code>REQUESTS_CA_BUNDLE</code> and <code>SSL_CERT_FILE</code> env vars to the Zscaler CA bundle path. For pip: <code>pip config set global.cert /path/to/zscaler.pem</code>"},
    "node":      {"needs_cert": True,  "instructions": "Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code> env var. Applies to Node.js and all npm/yarn/pnpm operations."},
    "deno":      {"needs_cert": True,  "instructions": "Set <code>DENO_CERT=/path/to/zscaler.pem</code> env var."},
    "bun":       {"needs_cert": True,  "instructions": "Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code> (Bun respects this variable)."},
    "ruby":      {"needs_cert": True,  "instructions": "Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. Also append the cert to the Ruby OpenSSL store: <code>gem cert --add zscaler.pem</code>."},
    "php":       {"needs_cert": True,  "instructions": "In <code>php.ini</code> set <code>curl.cainfo=/path/to/zscaler.pem</code> and <code>openssl.cafile=/path/to/zscaler.pem</code>."},
    "go":        {"needs_cert": True,  "instructions": "Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code> or add the cert to the system trust store. Go uses the system store by default."},
    "rustc":     {"needs_cert": True,  "instructions": "Add the Zscaler cert to the system trust store. Rust/Cargo uses <code>SSL_CERT_FILE</code> or the system store."},
    "java":      {"needs_cert": True,  "instructions": "Import into the JDK trust store: <code>keytool -import -trustcacerts -alias zscaler -file zscaler.crt -keystore $JAVA_HOME/lib/security/cacerts</code> (password: <em>changeit</em>)."},
    "swift":     {"needs_cert": True,  "instructions": "Add the Zscaler root CA to the macOS Keychain and trust it for SSL. Swift uses the system keychain."},
    "kotlin":    {"needs_cert": True,  "instructions": "Uses JVM trust store. Import with <code>keytool -import -trustcacerts -alias zscaler -file zscaler.crt -keystore $JAVA_HOME/lib/security/cacerts</code>."},
    "perl":      {"needs_cert": True,  "instructions": "Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. Install <code>Mozilla::CA</code> and point <code>IO::Socket::SSL</code> to the bundle."},
    "dotnet":    {"needs_cert": True,  "instructions": "Add the Zscaler root CA to the system certificate store (Windows: certmgr, macOS: Keychain). .NET uses the OS trust store."},
    # Package Managers
    "npm":       {"needs_cert": True,  "instructions": "Run: <code>npm config set cafile /path/to/zscaler.pem</code>. Or set <code>NODE_EXTRA_CA_CERTS</code>."},
    "yarn":      {"needs_cert": True,  "instructions": "Run: <code>yarn config set cafile /path/to/zscaler.pem</code>. Or set <code>NODE_EXTRA_CA_CERTS</code>."},
    "pnpm":      {"needs_cert": True,  "instructions": "Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code>. pnpm inherits Node.js CA settings."},
    "pip3":      {"needs_cert": True,  "instructions": "Run: <code>pip config set global.cert /path/to/zscaler.pem</code>. Or set <code>REQUESTS_CA_BUNDLE</code>."},
    "poetry":    {"needs_cert": True,  "instructions": "Set <code>REQUESTS_CA_BUNDLE=/path/to/zscaler.pem</code>. Poetry uses Python requests under the hood."},
    "uv":        {"needs_cert": True,  "instructions": "Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code> or <code>REQUESTS_CA_BUNDLE</code>. uv respects standard Python SSL env vars."},
    "conda":     {"needs_cert": True,  "instructions": "Run: <code>conda config --set ssl_verify /path/to/zscaler.pem</code>."},
    "gem":       {"needs_cert": True,  "instructions": "Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. You can also run <code>gem cert --add zscaler.pem</code>."},
    "bundle":    {"needs_cert": True,  "instructions": "Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code> (Bundler uses Ruby's OpenSSL)."},
    "cargo":     {"needs_cert": True,  "instructions": "Add the Zscaler cert to the system store or set <code>SSL_CERT_FILE</code>. In <code>~/.cargo/config.toml</code>: <code>[http] cainfo = \"/path/to/zscaler.pem\"</code>."},
    "composer":  {"needs_cert": True,  "instructions": "Run: <code>composer config --global cafile /path/to/zscaler.pem</code>. Or set <code>SSL_CERT_FILE</code>."},
    "brew":      {"needs_cert": True,  "instructions": "Add the Zscaler root CA to the macOS Keychain and trust it for SSL. Homebrew uses the system curl/OpenSSL."},
    "choco":     {"needs_cert": True,  "instructions": "Add the Zscaler cert to the Windows certificate store (Trusted Root CAs). Chocolatey uses the Windows SSL stack."},
    "winget":    {"needs_cert": False, "instructions": "Uses Windows TLS stack — add Zscaler root CA to Windows Trusted Root Certificate Authorities store via certmgr.msc."},
    "mvn":       {"needs_cert": True,  "instructions": "Import into JDK trust store: <code>keytool -import -trustcacerts -alias zscaler -file zscaler.crt -keystore $JAVA_HOME/lib/security/cacerts</code>. Maven uses the JVM trust store."},
    "gradle":    {"needs_cert": True,  "instructions": "Import into JDK trust store: <code>keytool -import -trustcacerts -alias zscaler -file zscaler.crt -keystore $JAVA_HOME/lib/security/cacerts</code>. Gradle uses the JVM trust store."},
    # Version Managers
    "nvm":       {"needs_cert": True,  "instructions": "Set <code>NODE_EXTRA_CA_CERTS</code> before using nvm. Also set <code>NVM_NO_PROGRESS=1</code> if needed. nvm uses curl internally: <code>export NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code>."},
    "pyenv":     {"needs_cert": True,  "instructions": "Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. pyenv uses curl/wget to download Python builds."},
    "rbenv":     {"needs_cert": True,  "instructions": "Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. ruby-build uses curl."},
    "rustup":    {"needs_cert": True,  "instructions": "Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. rustup uses the system SSL or OpenSSL."},
    # Source Control
    "git":       {"needs_cert": True,  "instructions": "Run: <code>git config --global http.sslCAInfo /path/to/zscaler.pem</code>. Or add to system store and run <code>git config --global http.sslBackend schannel</code> (Windows)."},
    "gh":        {"needs_cert": True,  "instructions": "GitHub CLI uses the system Git config. Set <code>git config --global http.sslCAInfo /path/to/zscaler.pem</code> or add to system trust store."},
    "glab":      {"needs_cert": True,  "instructions": "Set <code>GIT_SSL_CAINFO=/path/to/zscaler.pem</code> or configure via <code>git config --global http.sslCAInfo</code>."},
    # Containers
    "docker":    {"needs_cert": True,  "instructions": "Add the Zscaler CA to the Docker daemon&#39;s trust store:<br>\u2022 <strong>Linux:</strong> copy to <code>/etc/docker/certs.d/</code> or system store + <code>systemctl restart docker</code><br>\u2022 <strong>macOS/Windows:</strong> add to Docker Desktop via Settings \u2192 Docker Engine or system Keychain/CertStore."},
    "podman":    {"needs_cert": True,  "instructions": "Copy the cert to <code>/etc/containers/certs.d/</code> or add to system trust store. Set <code>SSL_CERT_FILE</code> if needed."},
    "kubectl":   {"needs_cert": False, "instructions": "kubectl communicates with the Kubernetes API server \u2014 it does not typically make outbound internet SSL calls that Zscaler intercepts. Will work with normal SSL inspection if the cluster API endpoint is not intercepted."},
    "helm":      {"needs_cert": True,  "instructions": "Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code> or use <code>helm repo add --ca-file /path/to/zscaler.pem</code>."},
    "minikube":  {"needs_cert": True,  "instructions": "Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. Minikube pulls images via Docker \u2014 configure Docker trust store as well."},
    # Cloud CLIs
    "aws":       {"needs_cert": True,  "instructions": "Set <code>AWS_CA_BUNDLE=/path/to/zscaler.pem</code>. Or use <code>aws configure set ca_bundle /path/to/zscaler.pem</code>."},
    "az":        {"needs_cert": True,  "instructions": "Set <code>REQUESTS_CA_BUNDLE=/path/to/zscaler.pem</code>. Azure CLI uses Python requests."},
    "gcloud":    {"needs_cert": True,  "instructions": "Run: <code>gcloud config set core/custom_ca_certs_file /path/to/zscaler.pem</code>. Also set <code>REQUESTS_CA_BUNDLE</code>."},
    "terraform": {"needs_cert": True,  "instructions": "Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code> or <code>TF_CLI_ARGS_apply=-ssl-cert-path=...</code>. Terraform uses the system trust store or SSL_CERT_FILE."},
    "pulumi":    {"needs_cert": True,  "instructions": "Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. Pulumi uses the Go HTTP client which respects SSL_CERT_FILE."},
    "ansible":   {"needs_cert": True,  "instructions": "In <code>ansible.cfg</code> set: <code>[defaults] ca_file = /path/to/zscaler.pem</code>. Or set <code>SSL_CERT_FILE</code>."},
    "firebase":  {"needs_cert": True,  "instructions": "Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code>. Firebase CLI is built on Node.js."},
    "vercel":    {"needs_cert": True,  "instructions": "Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code>. Vercel CLI is a Node.js tool."},
    "netlify":   {"needs_cert": True,  "instructions": "Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code>. Netlify CLI is a Node.js tool."},
    # Editors
    "code":      {"needs_cert": True,  "instructions": "VS Code: Add the Zscaler cert via <code>http.proxyStrictSSL: false</code>. For extension downloads: add the Zscaler cert to the system trust store."},
    "cursor":    {"needs_cert": True,  "instructions": "Cursor is Electron/Node-based. Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code> and add to system trust store."},
    # Security tools
    "openssl":   {"needs_cert": False, "instructions": "OpenSSL CLI is used to inspect/manage certificates \u2014 it does not need the Zscaler cert itself. Works with normal SSL inspection."},
    "curl":      {"needs_cert": True,  "instructions": "Use <code>curl --cacert /path/to/zscaler.pem</code> per-call, or set globally: <code>echo \u2018cafile=/path/to/zscaler.pem\u2019 >> ~/.curlrc</code>."},
    "wget":      {"needs_cert": True,  "instructions": "Add to <code>~/.wgetrc</code>: <code>ca_certificate=/path/to/zscaler.pem</code>. Or use <code>wget --ca-certificate=/path/to/zscaler.pem</code>."},
    "snyk":      {"needs_cert": True,  "instructions": "Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code>. Snyk CLI is Node.js-based."},
    # Databases
    "psql":      {"needs_cert": False, "instructions": "psql connects to local/remote DB servers directly \u2014 not typically intercepted by Zscaler. Works with normal SSL inspection if connecting to a remote host."},
    "mysql":     {"needs_cert": False, "instructions": "MySQL CLI connects to DB servers directly. Works with normal SSL inspection if connecting to a remote host."},
    "mongosh":   {"needs_cert": False, "instructions": "mongosh connects to MongoDB servers directly. Works with normal SSL inspection if connecting to a remote host."},
    "redis-cli": {"needs_cert": False, "instructions": "redis-cli connects to Redis servers directly \u2014 not typically intercepted by Zscaler."},
    "sqlite3":   {"needs_cert": False, "instructions": "SQLite is a local file-based database \u2014 no network connections. No SSL inspection involved."},
    # Default fallback
    "_default":  {"needs_cert": False, "instructions": "This tool typically uses the system SSL trust store. Add the Zscaler root CA certificate to the OS trust store (macOS Keychain / Windows Certificate Store / Linux ca-certificates) and it will work automatically."},
}

# ---------------------------------------------------------------------------
# ANSI colour helpers
# ---------------------------------------------------------------------------
RESET  = "\033[0m"
BOLD   = "\033[1m"
GREEN  = "\033[92m"
YELLOW = "\033[93m"
RED    = "\033[91m"
CYAN   = "\033[96m"
DIM    = "\033[2m"


def colour(text: str, *codes: str) -> str:
    """Wrap text with ANSI codes if stdout is a TTY."""
    if sys.stdout.isatty():
        return "".join(codes) + text + RESET
    return text


# ---------------------------------------------------------------------------
# Core scanner
# ---------------------------------------------------------------------------
def get_tool_path(cmd: str) -> str | None:
    """Return the absolute path of *cmd* if it exists on PATH, else None."""
    return shutil.which(cmd)


def get_tool_version(tool_path: str | None, version_arg: str) -> tuple[bool, str]:
    """
    Run ``tool_path version_arg`` (tool_path = absolute path from shutil.which)
    and return (success, version_string). None means the tool was not found.
    Captures both stdout and stderr since many tools print to stderr.
    """
    if not tool_path:
        return False, "not found"
    try:
        result = subprocess.run(
            [tool_path, version_arg],
            capture_output=True,
            text=True,
            timeout=10,
        )
        output = (result.stdout + result.stderr).strip()
        # Grab first non-empty line
        first_line = next((ln for ln in output.splitlines() if ln.strip()), output)
        return True, first_line[:120]
    except FileNotFoundError:
        return False, "not found"
    except subprocess.TimeoutExpired:
        return False, "timed out"
    except Exception as exc:
        return False, str(exc)[:80]


def scan_tools(tools: list[dict]) -> list[dict]:
    """
    Scan each tool definition and return enriched result dicts with:
      - all original keys
      - found: bool
      - version: str
      - path: str | None
    """
    results = []
    for tool in tools:
        cmd = tool["cmd"]
        path = get_tool_path(cmd)
        if path:
            ok, version = get_tool_version(path, tool["version_arg"])
            results.append({**tool, "found": True, "version": version, "path": path})
        else:
            results.append({**tool, "found": False, "version": "—", "path": None})
    return results


# ---------------------------------------------------------------------------
# Console report
# ---------------------------------------------------------------------------
def print_console_report(results: list[dict], sys_info: dict) -> None:
    """Print a rich colour-coded report to the terminal."""
    width = 80
    sep = colour("─" * width, DIM)

    print()
    print(colour("=" * width, CYAN, BOLD))
    print(colour("  🔍  Developer Tool Scanner", CYAN, BOLD))
    print(colour("  Zscaler Costa Rica — Professional Services", DIM))
    print(colour("=" * width, CYAN, BOLD))
    print()

    # System info block
    print(colour("  System Information", BOLD))
    print(sep)
    for k, v in sys_info.items():
        print(f"  {colour(k + ':', BOLD):<30} {v}")
    print()

    # Group by category
    categories: dict[str, list[dict]] = {}
    for r in results:
        categories.setdefault(r["category"], []).append(r)

    found_count = sum(1 for r in results if r["found"])
    total_count = len(results)

    for cat, items in categories.items():
        cat_found = sum(1 for i in items if i["found"])
        print(colour(f"  📦  {cat}  ({cat_found}/{len(items)})", BOLD, CYAN))
        print(sep)
        for item in items:
            name_col = f"  {item['name']:<28}"
            if item["found"]:
                status = colour("✔ installed", GREEN, BOLD)
                ver    = colour(item["version"], GREEN)
                path   = colour(f"  ({item['path']})", DIM)
                print(f"{name_col}  {status:<30}  {ver}")
                print(f"{'':30}  {path}")
            else:
                status = colour("✘ not found", RED)
                print(f"{name_col}  {status}")
        print()

    # Summary
    pct = int(found_count / total_count * 100) if total_count else 0
    print(colour("=" * width, CYAN, BOLD))
    print(colour(f"  Summary: {found_count}/{total_count} tools installed ({pct}%)", BOLD))
    print(colour("=" * width, CYAN, BOLD))

# ---------------------------------------------------------------------------
# Text report
# ---------------------------------------------------------------------------
def build_text_report(results: list[dict], sys_info: dict, timestamp: str) -> str:
    """Return a plain-text report as a string."""
    lines: list[str] = []
    w = 80

    lines.append("=" * w)
    lines.append("  Developer Tool Scanner Report")
    lines.append("  Zscaler Costa Rica — Professional Services")
    lines.append(f"  Generated: {timestamp}")
    lines.append("=" * w)
    lines.append("")

    lines.append("System Information")
    lines.append("-" * w)
    for k, v in sys_info.items():
        lines.append(f"  {k + ':':<28} {v}")
    lines.append("")

    categories: dict[str, list[dict]] = {}
    for r in results:
        categories.setdefault(r["category"], []).append(r)

    found_count = sum(1 for r in results if r["found"])

    for cat, items in categories.items():
        cat_found = sum(1 for i in items if i["found"])
        lines.append(f"{cat}  ({cat_found}/{len(items)})")
        lines.append("-" * w)
        for item in items:
            status = "installed" if item["found"] else "NOT FOUND"
            ver    = item["version"] if item["found"] else ""
            path   = item["path"] or ""
            lines.append(f"  {item['name']:<28}  {status:<14}  {ver}")
            if path:
                lines.append(f"  {'':28}  path: {path}")
        lines.append("")

    lines.append("=" * w)
    lines.append(f"  Total: {found_count}/{len(results)} tools installed")
    lines.append("=" * w)

    return "\n".join(lines)

# ---------------------------------------------------------------------------
# HTML report
# ---------------------------------------------------------------------------
def esc(value) -> str:
    """HTML-escape any value (quote=True) for safe interpolation."""
    return html.escape(str(value), quote=True)


def build_html_report(results: list[dict], sys_info: dict, timestamp: str) -> str:
    """Return a self-contained single-file HTML report."""

    # ── Categorise ────────────────────────────────────────────────────────
    categories: dict[str, list[dict]] = {}
    for r in results:
        categories.setdefault(r["category"], []).append(r)

    found_count  = sum(1 for r in results if r["found"])
    total_count  = len(results)
    missing_count = total_count - found_count
    pct = int(found_count / total_count * 100) if total_count else 0

    # ── Cert guidance lookup helper ────────────────────────────────────────
    def cert_cell(entry: dict) -> str:
        if not entry["found"]:
            return '<td><span class="badge cert-na">— Not Installed</span></td>'
        guidance = ZSCALER_CERT_GUIDANCE.get(entry["cmd"],
                   ZSCALER_CERT_GUIDANCE.get("_default",
                   {"needs_cert": False, "instructions": "Check system trust store."}))
        instr = guidance["instructions"]
        if guidance["needs_cert"]:
            badge = '<span class="badge cert-required">⚠ Cert Required</span>'
        else:
            badge = '<span class="badge cert-auto">✔ Auto</span>'
        return (
            f'<td>'
            f'<details class="cert-details">'
            f'<summary>{badge}</summary>'
            f'<div class="cert-instr">{instr}</div>'
            f'</details>'
            f'</td>'
        )

    # ── Nav category links ────────────────────────────────────────────────
    nav_links = "\n".join(
        f'<a href="#{esc(cat.lower().replace(" ", "-").replace("&", "and"))}">{esc(cat)}</a>'
        for cat in categories
    )

    # ── Category stat cards ───────────────────────────────────────────────
    stat_cards = ""
    for cat, items in categories.items():
        cf = sum(1 for i in items if i["found"])
        ct = len(items)
        cp = int(cf / ct * 100) if ct else 0
        stat_cards += (
            f'<div class="stat-card">'
            f'<div class="stat-cat">{esc(cat)}</div>'
            f'<div class="stat-num">{esc(cf)}<span class="stat-total">/{esc(ct)}</span></div>'
            f'<div class="stat-bar"><div class="stat-fill" style="width:{esc(cp)}%"></div></div>'
            f'</div>\n'
        )

    # ── Tool tables ───────────────────────────────────────────────────────
    tables_html = ""
    for cat, items in categories.items():
        anchor = cat.lower().replace(" ", "-").replace("&", "and")
        cf = sum(1 for i in items if i["found"])
        rows = ""
        for item in items:
            status_cls  = "status-found" if item["found"] else "status-missing"
            status_icon = "✔" if item["found"] else "✘"
            status_text = "Installed" if item["found"] else "Not found"
            ver  = item["version"] if item["found"] else "—"
            path = item["path"] or "—"
            cert = cert_cell(item)
            rows += (
                f'<tr data-name="{esc(item["name"].lower())}" '
                f'    data-cmd="{esc(item["cmd"].lower())}" '
                f'    data-status="{"found" if item["found"] else "missing"}" '
                f'    data-instr="{esc(item["cmd"].lower())}">'
                f'<td><span class="tool-name">{esc(item["name"])}</span>'
                f'    <code class="tool-cmd">{esc(item["cmd"])}</code></td>'
                f'<td><span class="status-badge {status_cls}">{esc(status_icon)} {esc(status_text)}</span></td>'
                f'<td class="ver-cell">{esc(ver)}</td>'
                f'<td class="path-cell"><code>{esc(path)}</code></td>'
                f'{cert}'
                f'</tr>\n'
            )
        tables_html += (
            f'<section id="{esc(anchor)}" class="tool-section">'
            f'<div class="section-header">'
            f'<h2>📦 {esc(cat)}</h2>'
            f'<span class="section-badge">{esc(cf)}/{esc(len(items))}</span>'
            f'</div>'
            f'<table class="tool-table">'
            f'<thead><tr>'
            f'<th>Tool</th><th>Status</th><th>Version</th><th>Path</th><th>🔒 Zscaler SSL</th>'
            f'</tr></thead>'
            f'<tbody>{rows}</tbody>'
            f'</table>'
            f'</section>\n'
        )

    # ── Sys info rows ─────────────────────────────────────────────────────
    sysinfo_rows = "".join(
        f'<tr><td class="si-key">{esc(k)}</td><td>{esc(v)}</td></tr>'
        for k, v in sys_info.items()
    )

    css = """
    *, *::before, *::after { box-sizing: border-box; margin: 0; padding: 0; }
    :root {
      --bg: #0f172a; --surface: #1e293b; --surface2: #273549;
      --border: #334155; --text: #e2e8f0; --dim: #94a3b8;
      --accent: #38bdf8; --green: #4ade80; --red: #f87171;
      --yellow: #facc15; --radius: 8px;
    }
    body { background: var(--bg); color: var(--text); font-family: 'Segoe UI', system-ui, sans-serif; font-size: 14px; }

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
    """

    js = r"""
    const searchBox = document.getElementById('search');
    searchBox.addEventListener('input', () => {
      const q = searchBox.value.toLowerCase().trim();
      document.querySelectorAll('.tool-table tbody tr').forEach(row => {
        if (!q) { row.classList.remove('hidden'); return; }
        const name   = row.dataset.name  || '';
        const cmd    = row.dataset.cmd   || '';
        const status = row.dataset.status|| '';
        const cells  = Array.from(row.querySelectorAll('td')).map(td => td.textContent.toLowerCase()).join(' ');
        row.classList.toggle('hidden', !name.includes(q) && !cmd.includes(q) && !cells.includes(q));
      });
    });
    """

    html = f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Dev Tool Scanner Report</title>
<style>{css}</style>
</head>
<body>

<nav class="navbar">
  <div class="brand">
    <span class="brand-title">🔍 Dev Tool Scanner</span>
    <span class="brand-sub">Professional Services</span>
  </div>
  <div class="nav-links">{nav_links}</div>
  <div class="search-wrap"><input id="search" type="search" placeholder="🔍 Filter tools…"></div>
</nav>

<div class="hero">
  <h1>Developer Tool Scanner</h1>
  <p class="sub">Generated: {esc(timestamp)}</p>

  <div class="summary-pills">
    <span class="pill pill-green">✔ {esc(found_count)} Installed</span>
    <span class="pill pill-red">✘ {esc(missing_count)} Missing</span>
    <span class="pill pill-accent">📊 {esc(pct)}% Coverage</span>
  </div>

  <div class="stat-grid">
{stat_cards}
  </div>
</div>

<div class="sysinfo-section">
  <h2>⚙ System Information</h2>
  <table class="sysinfo-table"><tbody>{sysinfo_rows}</tbody></table>
</div>

{tables_html}

<footer class="footer">
  Developer Tool Scanner &nbsp;·&nbsp; Zscaler Costa Rica &nbsp;·&nbsp; Professional Services<br>
  Generated {esc(timestamp)}
</footer>

<script>{js}</script>
</body>
</html>"""

    return html

# ---------------------------------------------------------------------------
# System information
# ---------------------------------------------------------------------------
def get_sys_info() -> dict:
    """Collect basic system information."""
    info = {
        "Hostname":        platform.node(),
        "OS":              platform.system(),
        "OS Release":      platform.release(),
        "OS Version":      platform.version(),
        "Architecture":    platform.machine(),
        "Processor":       platform.processor() or "—",
        "Python (scanner)":sys.version.split()[0],
        "User":            os.environ.get("USER") or os.environ.get("USERNAME") or "—",
        "Home":            str(Path.home()),
        "Shell":           os.environ.get("SHELL") or os.environ.get("COMSPEC") or "—",
        "PATH entries":    str(len(os.environ.get("PATH", "").split(os.pathsep))),
    }
    return info



# ---------------------------------------------------------------------------
# Safe report output
# ---------------------------------------------------------------------------
class OutputPathError(Exception):
    """Raised when a report output path is unsafe or not allowed."""


def resolve_output_path(outdir: str, requested: str) -> str:
    """
    Resolve *requested* (relative to *outdir*) with realpath and make sure it
    stays inside *outdir*. Rejects '..' escapes, absolute paths outside outdir
    and symlinks that point outside. Returns the resolved path.
    """
    root = os.path.realpath(outdir)
    candidate = requested if os.path.isabs(requested) else os.path.join(root, requested)
    resolved = os.path.realpath(candidate)
    if os.path.commonpath([root, resolved]) != root or resolved == root:
        raise OutputPathError(f"output path escapes output directory: {requested!r}")
    # Refuse to write through a symlink at the target itself
    if os.path.islink(candidate):
        raise OutputPathError(f"refusing to write through symlink: {requested!r}")
    return resolved


def safe_write(outdir: str, requested: str, content: str, force: bool = False) -> str:
    """
    Atomically write *content* to *requested* inside *outdir*.
    Temp file in same dir, flush+fsync, os.replace; temp removed on failure.
    New files are created 0600 (POSIX). Returns the final path.
    """
    target = resolve_output_path(outdir, requested)
    if os.path.lexists(target) and not force:
        raise OutputPathError(f"{requested!r} already exists (use --force to overwrite)")
    if os.path.isdir(target):
        raise OutputPathError(f"{requested!r} is a directory")
    directory = os.path.dirname(target)
    os.makedirs(directory, exist_ok=True)
    # makedirs may have followed new links; re-verify containment
    resolve_output_path(outdir, requested)
    fd, tmp = tempfile.mkstemp(dir=directory, prefix=".tmp_scanner_")  # mode 0600
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            fh.write(content)
            fh.flush()
            os.fsync(fh.fileno())
        if os.path.islink(target):
            raise OutputPathError(f"refusing to write through symlink: {requested!r}")
        if os.name == "posix" and os.path.exists(target):
            os.chmod(tmp, os.stat(target).st_mode & 0o777)  # keep existing perms
        os.replace(tmp, target)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise
    return target


# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------
def main() -> None:
    """
    Developer Tool Scanner — entry point.

    Scans for installed developer tools, then outputs:
      • colour console report  (always)
      • plain-text report file (--text / -t)
      • HTML report file       (--html / -H)
    """
    parser = argparse.ArgumentParser(
        prog="dev_tool_scanner",
        description=(
            "Scan a developer workstation for common dev tools and report "
            "their versions and installation paths.\n\n"
            "Produced by Zscaler Costa Rica — Professional Services."
        ),
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument(
        "-t", "--text",
        metavar="FILE",
        nargs="?",
        const="dev_tool_report.txt",
        help="Write plain-text report to FILE (default: dev_tool_report.txt)",
    )
    parser.add_argument(
        "-H", "--html",
        metavar="FILE",
        nargs="?",
        const="dev_tool_report.html",
        help="Write HTML report to FILE (default: dev_tool_report.html)",
    )
    parser.add_argument(
        "--no-console",
        action="store_true",
        help="Suppress the terminal output",
    )
    parser.add_argument(
        "--json",
        metavar="FILE",
        nargs="?",
        const="dev_tool_report.json",
        help="Write JSON results to FILE (default: dev_tool_report.json)",
    )
    parser.add_argument(
        "--all", "-a",
        action="store_true",
        help="Shortcut: write text, HTML, and JSON reports with default filenames",
    )
    parser.add_argument(
        "--outdir",
        metavar="DIR",
        default=os.getcwd(),
        help="Directory all report files must stay inside (default: current directory)",
    )
    parser.add_argument(
        "--force",
        action="store_true",
        help="Allow overwriting existing report files",
    )
    args = parser.parse_args()

    if args.all:
        args.text = args.text or "dev_tool_report.txt"
        args.html = args.html or "dev_tool_report.html"
        args.json = args.json or "dev_tool_report.json"

    # Validate all output paths up front, before the (slow) scan
    try:
        for name in (args.text, args.html, args.json):
            if name:
                resolve_output_path(args.outdir, name)
                if os.path.lexists(resolve_output_path(args.outdir, name)) and not args.force:
                    raise OutputPathError(f"{name!r} already exists (use --force to overwrite)")
    except OutputPathError as exc:
        parser.error(str(exc))

    timestamp = datetime.datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    sys_info  = get_sys_info()

    print(colour("\n  Scanning tools…", CYAN), flush=True)
    results = scan_tools(TOOLS)

    if not args.no_console:
        print_console_report(results, sys_info)

    if args.text:
        report = build_text_report(results, sys_info, timestamp)
        saved = safe_write(args.outdir, args.text, report, args.force)
        print(colour(f"  ✔ Text report saved → {saved}", GREEN))

    if args.html:
        report = build_html_report(results, sys_info, timestamp)
        saved = safe_write(args.outdir, args.html, report, args.force)
        print(colour(f"  ✔ HTML report saved → {saved}", GREEN))

    if args.json:
        data = {
            "timestamp": timestamp,
            "system":    sys_info,
            "tools":     [
                {
                    "category": r["category"],
                    "name":     r["name"],
                    "cmd":      r["cmd"],
                    "found":    r["found"],
                    "version":  r["version"],
                    "path":     r["path"],
                }
                for r in results
            ],
        }
        saved = safe_write(args.outdir, args.json, json.dumps(data, indent=2), args.force)
        print(colour(f"  ✔ JSON report saved → {saved}", GREEN))

    print()


if __name__ == "__main__":
    main()
