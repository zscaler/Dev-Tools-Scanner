<#
.SYNOPSIS
    Developer Tool Scanner (PowerShell port of dev_tool_scanner.py).
    Zscaler Costa Rica - Professional Services.

.DESCRIPTION
    Scans a developer workstation for common dev tools (languages, package
    managers, version managers, CLIs, editors, ...), collects their versions
    and prints a console report. Optionally writes a plain-text report, a
    self-contained HTML report and a JSON file.

    Runs on Windows PowerShell 5.1 and PowerShell 7+ with no external modules.
    All report files must stay inside -Outdir (default: current directory).

.PARAMETER TextReport
    (alias -t) Write the plain-text report. Default file: dev_tool_report.txt
.PARAMETER TextPath
    File name for the text report (implies -TextReport).
.PARAMETER HtmlReport
    (alias -H) Write the HTML report. Default file: dev_tool_report.html
.PARAMETER HtmlPath
    File name for the HTML report (implies -HtmlReport).
.PARAMETER Json
    Write the JSON report. Default file: dev_tool_report.json
.PARAMETER JsonPath
    File name for the JSON report (implies -Json).
.PARAMETER All
    (alias -a) Write text, HTML and JSON reports with default file names.
.PARAMETER Outdir
    Directory all report files must stay inside (default: current directory).
.PARAMETER Force
    Allow overwriting existing report files.
.PARAMETER NoConsole
    Suppress the console report.

.EXAMPLE
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\dev_tool_scanner.ps1 -All -Outdir C:\Temp\scan
#>
param(
    [Alias('t')][switch]$TextReport,
    [string]$TextPath,
    [Alias('H')][switch]$HtmlReport,
    [string]$HtmlPath,
    [switch]$Json,
    [string]$JsonPath,
    [Alias('a')][switch]$All,
    [string]$Outdir,
    [switch]$Force,
    [switch]$NoConsole
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$script:IsWin = ([System.Environment]::OSVersion.Platform -eq [System.PlatformID]::Win32NT)
$script:Sep = [System.IO.Path]::DirectorySeparatorChar
$script:SepChars = if ($script:IsWin) { [char[]]@('\', '/') } else { [char[]]@('/') }
$script:PathCmp = if ($script:IsWin) { [System.StringComparison]::OrdinalIgnoreCase } else { [System.StringComparison]::Ordinal }
$script:VersionTimeoutSec = 10

$DefaultText = 'dev_tool_report.txt'
$DefaultHtml = 'dev_tool_report.html'
$DefaultJson = 'dev_tool_report.json'

try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { }

# Non-ASCII glyphs are built from code points so this file stays pure ASCII and
# parses identically on Windows PowerShell 5.1 (which assumes ANSI without a BOM).
$chk = [string][char]0x2714; $crs = [string][char]0x2718; $dash = [string][char]0x2014
$arrow = [string][char]0x2192; $ell = [string][char]0x2026; $hrc = [string][char]0x2500
$iMag = [char]::ConvertFromUtf32(0x1F50D); $iBox = [char]::ConvertFromUtf32(0x1F4E6)

# ---------------------------------------------------------------------------
# Tool definitions: category, name, command, version argument
# ---------------------------------------------------------------------------
$Tools = @(
    @('Languages & Runtimes', 'Python 3', 'python3', '--version'),
    @('Languages & Runtimes', 'Python', 'python', '--version'),
    @('Languages & Runtimes', 'Node.js', 'node', '--version'),
    @('Languages & Runtimes', 'Deno', 'deno', '--version'),
    @('Languages & Runtimes', 'Bun', 'bun', '--version'),
    @('Languages & Runtimes', 'Ruby', 'ruby', '--version'),
    @('Languages & Runtimes', 'PHP', 'php', '--version'),
    @('Languages & Runtimes', 'Go', 'go', 'version'),
    @('Languages & Runtimes', 'Rust (rustc)', 'rustc', '--version'),
    @('Languages & Runtimes', 'Java', 'java', '--version'),
    @('Languages & Runtimes', 'Swift', 'swift', '--version'),
    @('Languages & Runtimes', 'Kotlin', 'kotlin', '-version'),
    @('Languages & Runtimes', 'Perl', 'perl', '--version'),
    @('Languages & Runtimes', '.NET', 'dotnet', '--version'),
    @('Package Managers', 'npm', 'npm', '--version'),
    @('Package Managers', 'Yarn', 'yarn', '--version'),
    @('Package Managers', 'pnpm', 'pnpm', '--version'),
    @('Package Managers', 'pip3', 'pip3', '--version'),
    @('Package Managers', 'Poetry', 'poetry', '--version'),
    @('Package Managers', 'uv', 'uv', '--version'),
    @('Package Managers', 'Conda', 'conda', '--version'),
    @('Package Managers', 'RubyGems (gem)', 'gem', '--version'),
    @('Package Managers', 'Bundler', 'bundle', '--version'),
    @('Package Managers', 'Cargo', 'cargo', '--version'),
    @('Package Managers', 'Composer', 'composer', '--version'),
    @('Package Managers', 'Homebrew', 'brew', '--version'),
    @('Package Managers', 'Chocolatey', 'choco', '--version'),
    @('Package Managers', 'winget', 'winget', '--version'),
    @('Package Managers', 'Maven', 'mvn', '--version'),
    @('Package Managers', 'Gradle', 'gradle', '--version'),
    @('Version Managers', 'nvm', 'nvm', '--version'),
    @('Version Managers', 'pyenv', 'pyenv', '--version'),
    @('Version Managers', 'rbenv', 'rbenv', '--version'),
    @('Version Managers', 'rustup', 'rustup', '--version'),
    @('Source Control', 'Git', 'git', '--version'),
    @('Source Control', 'GitHub CLI', 'gh', '--version'),
    @('Source Control', 'GitLab CLI', 'glab', '--version'),
    @('Containers', 'Docker', 'docker', '--version'),
    @('Containers', 'Podman', 'podman', '--version'),
    @('Containers', 'kubectl', 'kubectl', 'version'),
    @('Containers', 'Helm', 'helm', 'version'),
    @('Containers', 'Minikube', 'minikube', 'version'),
    @('Cloud & IaC CLIs', 'AWS CLI', 'aws', '--version'),
    @('Cloud & IaC CLIs', 'Azure CLI', 'az', '--version'),
    @('Cloud & IaC CLIs', 'gcloud', 'gcloud', '--version'),
    @('Cloud & IaC CLIs', 'Terraform', 'terraform', '--version'),
    @('Cloud & IaC CLIs', 'Pulumi', 'pulumi', 'version'),
    @('Cloud & IaC CLIs', 'Ansible', 'ansible', '--version'),
    @('Cloud & IaC CLIs', 'Firebase CLI', 'firebase', '--version'),
    @('Cloud & IaC CLIs', 'Vercel CLI', 'vercel', '--version'),
    @('Cloud & IaC CLIs', 'Netlify CLI', 'netlify', '--version'),
    @('Editors & IDEs', 'VS Code', 'code', '--version'),
    @('Editors & IDEs', 'Cursor', 'cursor', '--version'),
    @('Security & Network', 'OpenSSL', 'openssl', 'version'),
    @('Security & Network', 'curl', 'curl', '--version'),
    @('Security & Network', 'wget', 'wget', '--version'),
    @('Security & Network', 'Snyk', 'snyk', '--version'),
    @('Databases', 'PostgreSQL (psql)', 'psql', '--version'),
    @('Databases', 'MySQL', 'mysql', '--version'),
    @('Databases', 'MongoDB Shell', 'mongosh', '--version'),
    @('Databases', 'Redis CLI', 'redis-cli', '--version'),
    @('Databases', 'SQLite', 'sqlite3', '--version')
)

# ---------------------------------------------------------------------------
# Zscaler SSL certificate guidance (static markup, intentionally not escaped)
# ---------------------------------------------------------------------------
$CertGuidance = @{
    'python3' = @($true, 'Set <code>REQUESTS_CA_BUNDLE</code> and <code>SSL_CERT_FILE</code> env vars to the Zscaler CA bundle path. For pip: <code>pip config set global.cert /path/to/zscaler.pem</code>')
    'python' = @($true, 'Set <code>REQUESTS_CA_BUNDLE</code> and <code>SSL_CERT_FILE</code> env vars to the Zscaler CA bundle path. For pip: <code>pip config set global.cert /path/to/zscaler.pem</code>')
    'node' = @($true, 'Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code> env var. Applies to Node.js and all npm/yarn/pnpm operations.')
    'deno' = @($true, 'Set <code>DENO_CERT=/path/to/zscaler.pem</code> env var.')
    'bun' = @($true, 'Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code> (Bun respects this variable).')
    'ruby' = @($true, 'Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. Also append the cert to the Ruby OpenSSL store: <code>gem cert --add zscaler.pem</code>.')
    'php' = @($true, 'In <code>php.ini</code> set <code>curl.cainfo=/path/to/zscaler.pem</code> and <code>openssl.cafile=/path/to/zscaler.pem</code>.')
    'go' = @($true, 'Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code> or add the cert to the system trust store. Go uses the system store by default.')
    'rustc' = @($true, 'Add the Zscaler cert to the system trust store. Rust/Cargo uses <code>SSL_CERT_FILE</code> or the system store.')
    'java' = @($true, 'Import into the JDK trust store: <code>keytool -import -trustcacerts -alias zscaler -file zscaler.crt -keystore $JAVA_HOME/lib/security/cacerts</code> (password: <em>changeit</em>).')
    'swift' = @($true, 'Add the Zscaler root CA to the macOS Keychain and trust it for SSL. Swift uses the system keychain.')
    'kotlin' = @($true, 'Uses JVM trust store. Import with <code>keytool -import -trustcacerts -alias zscaler -file zscaler.crt -keystore $JAVA_HOME/lib/security/cacerts</code>.')
    'perl' = @($true, 'Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. Install <code>Mozilla::CA</code> and point <code>IO::Socket::SSL</code> to the bundle.')
    'dotnet' = @($true, 'Add the Zscaler root CA to the system certificate store (Windows: certmgr, macOS: Keychain). .NET uses the OS trust store.')
    'npm' = @($true, 'Run: <code>npm config set cafile /path/to/zscaler.pem</code>. Or set <code>NODE_EXTRA_CA_CERTS</code>.')
    'yarn' = @($true, 'Run: <code>yarn config set cafile /path/to/zscaler.pem</code>. Or set <code>NODE_EXTRA_CA_CERTS</code>.')
    'pnpm' = @($true, 'Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code>. pnpm inherits Node.js CA settings.')
    'pip3' = @($true, 'Run: <code>pip config set global.cert /path/to/zscaler.pem</code>. Or set <code>REQUESTS_CA_BUNDLE</code>.')
    'poetry' = @($true, 'Set <code>REQUESTS_CA_BUNDLE=/path/to/zscaler.pem</code>. Poetry uses Python requests under the hood.')
    'uv' = @($true, 'Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code> or <code>REQUESTS_CA_BUNDLE</code>. uv respects standard Python SSL env vars.')
    'conda' = @($true, 'Run: <code>conda config --set ssl_verify /path/to/zscaler.pem</code>.')
    'gem' = @($true, 'Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. You can also run <code>gem cert --add zscaler.pem</code>.')
    'bundle' = @($true, 'Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code> (Bundler uses Ruby''s OpenSSL).')
    'cargo' = @($true, 'Add the Zscaler cert to the system store or set <code>SSL_CERT_FILE</code>. In <code>~/.cargo/config.toml</code>: <code>[http] cainfo = "/path/to/zscaler.pem"</code>.')
    'composer' = @($true, 'Run: <code>composer config --global cafile /path/to/zscaler.pem</code>. Or set <code>SSL_CERT_FILE</code>.')
    'brew' = @($true, 'Add the Zscaler root CA to the macOS Keychain and trust it for SSL. Homebrew uses the system curl/OpenSSL.')
    'choco' = @($true, 'Add the Zscaler cert to the Windows certificate store (Trusted Root CAs). Chocolatey uses the Windows SSL stack.')
    'winget' = @($false, ('Uses Windows TLS stack ' + [string][char]0x2014 + ' add Zscaler root CA to Windows Trusted Root Certificate Authorities store via certmgr.msc.'))
    'mvn' = @($true, 'Import into JDK trust store: <code>keytool -import -trustcacerts -alias zscaler -file zscaler.crt -keystore $JAVA_HOME/lib/security/cacerts</code>. Maven uses the JVM trust store.')
    'gradle' = @($true, 'Import into JDK trust store: <code>keytool -import -trustcacerts -alias zscaler -file zscaler.crt -keystore $JAVA_HOME/lib/security/cacerts</code>. Gradle uses the JVM trust store.')
    'nvm' = @($true, 'Set <code>NODE_EXTRA_CA_CERTS</code> before using nvm. Also set <code>NVM_NO_PROGRESS=1</code> if needed. nvm uses curl internally: <code>export NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code>.')
    'pyenv' = @($true, 'Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. pyenv uses curl/wget to download Python builds.')
    'rbenv' = @($true, 'Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. ruby-build uses curl.')
    'rustup' = @($true, 'Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. rustup uses the system SSL or OpenSSL.')
    'git' = @($true, 'Run: <code>git config --global http.sslCAInfo /path/to/zscaler.pem</code>. Or add to system store and run <code>git config --global http.sslBackend schannel</code> (Windows).')
    'gh' = @($true, 'GitHub CLI uses the system Git config. Set <code>git config --global http.sslCAInfo /path/to/zscaler.pem</code> or add to system trust store.')
    'glab' = @($true, 'Set <code>GIT_SSL_CAINFO=/path/to/zscaler.pem</code> or configure via <code>git config --global http.sslCAInfo</code>.')
    'docker' = @($true, ('Add the Zscaler CA to the Docker daemon&#39;s trust store:<br>' + [string][char]0x2022 + ' <strong>Linux:</strong> copy to <code>/etc/docker/certs.d/</code> or system store + <code>systemctl restart docker</code><br>' + [string][char]0x2022 + ' <strong>macOS/Windows:</strong> add to Docker Desktop via Settings ' + [string][char]0x2192 + ' Docker Engine or system Keychain/CertStore.'))
    'podman' = @($true, 'Copy the cert to <code>/etc/containers/certs.d/</code> or add to system trust store. Set <code>SSL_CERT_FILE</code> if needed.')
    'kubectl' = @($false, ('kubectl communicates with the Kubernetes API server ' + [string][char]0x2014 + ' it does not typically make outbound internet SSL calls that Zscaler intercepts. Will work with normal SSL inspection if the cluster API endpoint is not intercepted.'))
    'helm' = @($true, 'Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code> or use <code>helm repo add --ca-file /path/to/zscaler.pem</code>.')
    'minikube' = @($true, ('Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. Minikube pulls images via Docker ' + [string][char]0x2014 + ' configure Docker trust store as well.'))
    'aws' = @($true, 'Set <code>AWS_CA_BUNDLE=/path/to/zscaler.pem</code>. Or use <code>aws configure set ca_bundle /path/to/zscaler.pem</code>.')
    'az' = @($true, 'Set <code>REQUESTS_CA_BUNDLE=/path/to/zscaler.pem</code>. Azure CLI uses Python requests.')
    'gcloud' = @($true, 'Run: <code>gcloud config set core/custom_ca_certs_file /path/to/zscaler.pem</code>. Also set <code>REQUESTS_CA_BUNDLE</code>.')
    'terraform' = @($true, 'Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code> or <code>TF_CLI_ARGS_apply=-ssl-cert-path=...</code>. Terraform uses the system trust store or SSL_CERT_FILE.')
    'pulumi' = @($true, 'Set <code>SSL_CERT_FILE=/path/to/zscaler.pem</code>. Pulumi uses the Go HTTP client which respects SSL_CERT_FILE.')
    'ansible' = @($true, 'In <code>ansible.cfg</code> set: <code>[defaults] ca_file = /path/to/zscaler.pem</code>. Or set <code>SSL_CERT_FILE</code>.')
    'firebase' = @($true, 'Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code>. Firebase CLI is built on Node.js.')
    'vercel' = @($true, 'Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code>. Vercel CLI is a Node.js tool.')
    'netlify' = @($true, 'Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code>. Netlify CLI is a Node.js tool.')
    'code' = @($true, 'VS Code: Add the Zscaler cert via <code>http.proxyStrictSSL: false</code>. For extension downloads: add the Zscaler cert to the system trust store.')
    'cursor' = @($true, 'Cursor is Electron/Node-based. Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code> and add to system trust store.')
    'openssl' = @($false, ('OpenSSL CLI is used to inspect/manage certificates ' + [string][char]0x2014 + ' it does not need the Zscaler cert itself. Works with normal SSL inspection.'))
    'curl' = @($true, ('Use <code>curl --cacert /path/to/zscaler.pem</code> per-call, or set globally: <code>echo ' + [string][char]0x2018 + 'cafile=/path/to/zscaler.pem' + [string][char]0x2019 + ' >> ~/.curlrc</code>.'))
    'wget' = @($true, 'Add to <code>~/.wgetrc</code>: <code>ca_certificate=/path/to/zscaler.pem</code>. Or use <code>wget --ca-certificate=/path/to/zscaler.pem</code>.')
    'snyk' = @($true, 'Set <code>NODE_EXTRA_CA_CERTS=/path/to/zscaler.pem</code>. Snyk CLI is Node.js-based.')
    'psql' = @($false, ('psql connects to local/remote DB servers directly ' + [string][char]0x2014 + ' not typically intercepted by Zscaler. Works with normal SSL inspection if connecting to a remote host.'))
    'mysql' = @($false, 'MySQL CLI connects to DB servers directly. Works with normal SSL inspection if connecting to a remote host.')
    'mongosh' = @($false, 'mongosh connects to MongoDB servers directly. Works with normal SSL inspection if connecting to a remote host.')
    'redis-cli' = @($false, ('redis-cli connects to Redis servers directly ' + [string][char]0x2014 + ' not typically intercepted by Zscaler.'))
    'sqlite3' = @($false, ('SQLite is a local file-based database ' + [string][char]0x2014 + ' no network connections. No SSL inspection involved.'))
    '_default' = @($false, 'This tool typically uses the system SSL trust store. Add the Zscaler root CA certificate to the OS trust store (macOS Keychain / Windows Certificate Store / Linux ca-certificates) and it will work automatically.')
}

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
function Get-Pct([int]$Found, [int]$Total) {
    if ($Total -gt 0) { return [int][math]::Floor(([double]$Found / [double]$Total) * 100) }
    return 0
}

function ConvertTo-HtmlText($Value) {
    # Same as Python html.escape(str(v), quote=True)
    $s = [string]$Value
    return $s.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;').Replace("'", '&#x27;')
}

function ConvertTo-JsonString($Value) {
    # Equivalent of json.dumps(str): quotes, backslashes, control chars and non-ASCII escaped
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('"')
    foreach ($ch in ([string]$Value).ToCharArray()) {
        $c = [int]$ch
        if ($c -eq 34) { [void]$sb.Append('\"') }
        elseif ($c -eq 92) { [void]$sb.Append('\\') }
        elseif ($c -eq 10) { [void]$sb.Append('\n') }
        elseif ($c -eq 13) { [void]$sb.Append('\r') }
        elseif ($c -eq 9) { [void]$sb.Append('\t') }
        elseif ($c -eq 8) { [void]$sb.Append('\b') }
        elseif ($c -eq 12) { [void]$sb.Append('\f') }
        elseif ($c -lt 32 -or $c -gt 126) { [void]$sb.Append('\u' + $c.ToString('x4')) }
        else { [void]$sb.Append($ch) }
    }
    [void]$sb.Append('"')
    return $sb.ToString()
}

function Get-CertGuidance([string]$Cmd) {
    if ($CertGuidance.ContainsKey($Cmd)) { return $CertGuidance[$Cmd] }
    return $CertGuidance['_default']
}

# ---------------------------------------------------------------------------
# Core scanner
# ---------------------------------------------------------------------------
function Get-ToolPath([string]$Cmd) {
    # Application commands only (no aliases/functions/cmdlets); absolute path or $null
    $c = Get-Command -Name $Cmd -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $c) { return $null }
    $p = $c.Source
    if (-not $p) { $p = $c.Path }
    if ($p -and [System.IO.Path]::IsPathRooted($p) -and (Test-Path -LiteralPath $p -PathType Leaf)) { return $p }
    return $null
}

function Get-ToolVersion([string]$ToolPath, [string]$VersionArg) {
    # Runs the resolved absolute path directly (no shell), 10 s timeout, stdout then stderr.
    if (-not $ToolPath) { return 'not found' }
    $p = $null
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $ToolPath
        $psi.Arguments = $VersionArg
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.RedirectStandardInput = $true
        $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
        $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8
        $p = [System.Diagnostics.Process]::Start($psi)
        $p.StandardInput.Close()
        $outTask = $p.StandardOutput.ReadToEndAsync()
        $errTask = $p.StandardError.ReadToEndAsync()
        if (-not $p.WaitForExit($script:VersionTimeoutSec * 1000)) {
            try { if ($PSVersionTable.PSVersion.Major -ge 7) { $p.Kill($true) } else { $p.Kill() } } catch { }
            return 'timed out'
        }
        $p.WaitForExit()
        $so = ''; $se = ''
        if ($outTask.Wait(3000)) { $so = $outTask.Result }
        if ($errTask.Wait(3000)) { $se = $errTask.Result }
        $output = ($so + $se).Trim()
        $first = $output
        foreach ($ln in ($output -split "\r\n|\n|\r")) {
            if (-not [string]::IsNullOrWhiteSpace($ln)) { $first = $ln; break }
        }
        if ($first.Length -gt 120) { $first = $first.Substring(0, 120) }
        return $first
    }
    catch {
        $m = $_.Exception.Message
        if ($m.Length -gt 80) { $m = $m.Substring(0, 80) }
        return $m
    }
    finally {
        if ($p) { $p.Dispose() }
    }
}

function Invoke-ToolScan($ToolList) {
    $results = New-Object System.Collections.ArrayList
    foreach ($t in $ToolList) {
        $path = Get-ToolPath $t[2]
        if ($path) {
            $ver = Get-ToolVersion $path $t[3]
            $found = $true
        }
        else {
            $ver = $dash; $found = $false
        }
        [void]$results.Add([pscustomobject]@{
                Category = $t[0]; Name = $t[1]; Cmd = $t[2]
                Found = $found; Version = $ver; Path = $path
            })
    }
    return , $results
}

# ---------------------------------------------------------------------------
# System information
# ---------------------------------------------------------------------------
function Get-NativeOutput([string]$Name, [string[]]$ToolArgs) {
    $c = Get-Command -Name $Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $c) { return '' }
    try { return ((& $c.Source @ToolArgs 2>$null) -join ' ').Trim() } catch { return '' }
}

function Get-SysInfo {
    $info = [ordered]@{}
    $v = [System.Environment]::OSVersion.Version
    if ($script:IsWin) {
        $osName = 'Windows'
        $rel = if ($v.Major -eq 10 -and $v.Build -ge 22000) { '11' } elseif ($v.Major -eq 10) { '10' } else { "$($v.Major).$($v.Minor)" }
        $ver = '{0}.{1}.{2}' -f $v.Major, $v.Minor, $v.Build
        $dist = $dash
        try { $dist = [string](Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop).Caption } catch { }
        $arch = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
        $proc = $env:PROCESSOR_IDENTIFIER
    }
    else {
        $osName = Get-NativeOutput 'uname' @('-s')
        $rel = Get-NativeOutput 'uname' @('-r')
        $ver = Get-NativeOutput 'uname' @('-v')
        $arch = Get-NativeOutput 'uname' @('-m')
        $proc = Get-NativeOutput 'uname' @('-p')
        $dist = $dash
        if ($osName -eq 'Darwin') {
            $pn = Get-NativeOutput 'sw_vers' @('-productName'); $pv = Get-NativeOutput 'sw_vers' @('-productVersion')
            if ($pn) { $dist = "$pn $pv" }
        }
        else {
            foreach ($f in '/etc/os-release', '/usr/lib/os-release') {
                if (Test-Path -LiteralPath $f -PathType Leaf) {
                    foreach ($line in (Get-Content -LiteralPath $f)) {
                        if ($line -match '^PRETTY_NAME=(.*)$') { $dist = $Matches[1].Trim('"', "'"); break }
                    }
                    break
                }
            }
        }
    }
    if (-not $proc -or $proc -eq 'unknown') { $proc = $dash }
    $user = if ($env:USER) { $env:USER } elseif ($env:USERNAME) { $env:USERNAME } else { $dash }
    $home_ = [System.Environment]::GetFolderPath('UserProfile')
    if (-not $home_) { $home_ = $HOME }
    $shell = if ($env:SHELL) { $env:SHELL } elseif ($env:COMSPEC) { $env:COMSPEC } else { $dash }
    $pathVar = [string]$env:PATH
    $info['Hostname'] = [System.Environment]::MachineName
    $info['OS'] = $osName
    $info['OS Release'] = $rel
    $info['OS Version'] = $ver
    $info['OS Distribution'] = $dist
    $info['Architecture'] = $arch
    $info['Processor'] = $proc
    $info['Scanner runtime'] = 'PowerShell ' + $PSVersionTable.PSVersion.ToString()
    $info['User'] = $user
    $info['Home'] = $home_
    $info['Shell'] = $shell
    $info['PATH entries'] = [string]($pathVar.Split([System.IO.Path]::PathSeparator).Length)
    return $info
}

# ---------------------------------------------------------------------------
# Grouping helpers
# ---------------------------------------------------------------------------
function Get-Categories($Results) {
    $cats = New-Object System.Collections.Specialized.OrderedDictionary
    foreach ($r in $Results) {
        if (-not $cats.Contains($r.Category)) { $cats[$r.Category] = New-Object System.Collections.ArrayList }
        [void]$cats[$r.Category].Add($r)
    }
    return $cats
}

function Get-FoundCount($Items) {
    $n = 0
    foreach ($i in $Items) { if ($i.Found) { $n++ } }
    return $n
}

# ---------------------------------------------------------------------------
# Console report
# ---------------------------------------------------------------------------
function Write-ConsoleReport($Results, $SysInfo) {
    $width = 80
    $sep = $hrc * $width
    $eq = '=' * $width
    Write-Host ''
    Write-Host $eq -ForegroundColor Cyan
    Write-Host "  $iMag  Developer Tool Scanner" -ForegroundColor Cyan
    Write-Host "  Zscaler Costa Rica $dash Professional Services" -ForegroundColor DarkGray
    Write-Host $eq -ForegroundColor Cyan
    Write-Host ''
    Write-Host '  System Information'
    Write-Host $sep -ForegroundColor DarkGray
    foreach ($k in $SysInfo.Keys) {
        Write-Host ('  ' + ($k + ':').PadRight(30) + ' ' + $SysInfo[$k])
    }
    Write-Host ''
    $cats = Get-Categories $Results
    $foundCount = Get-FoundCount $Results
    foreach ($cat in $cats.Keys) {
        $items = $cats[$cat]
        Write-Host "  $iBox  $cat  ($(Get-FoundCount $items)/$($items.Count))" -ForegroundColor Cyan
        Write-Host $sep -ForegroundColor DarkGray
        foreach ($item in $items) {
            $nameCol = '  ' + ([string]$item.Name).PadRight(28)
            if ($item.Found) {
                Write-Host ($nameCol + '  ') -NoNewline
                Write-Host (("$chk installed").PadRight(30)) -ForegroundColor Green -NoNewline
                Write-Host '  ' -NoNewline
                Write-Host $item.Version -ForegroundColor Green
                Write-Host ((' ' * 30) + '    (' + $item.Path + ')') -ForegroundColor DarkGray
            }
            else {
                Write-Host ($nameCol + '  ') -NoNewline
                Write-Host "$crs not found" -ForegroundColor Red
            }
        }
        Write-Host ''
    }
    $total = $Results.Count
    $pct = Get-Pct $foundCount $total
    Write-Host $eq -ForegroundColor Cyan
    Write-Host "  Summary: $foundCount/$total tools installed ($pct%)"
    Write-Host $eq -ForegroundColor Cyan
}

# ---------------------------------------------------------------------------
# Text report
# ---------------------------------------------------------------------------
function Build-TextReport($Results, $SysInfo, [string]$Timestamp) {
    $w = 80
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add('=' * $w)
    $lines.Add('  Developer Tool Scanner Report')
    $lines.Add("  Zscaler Costa Rica $dash Professional Services")
    $lines.Add("  Generated: $Timestamp")
    $lines.Add('=' * $w)
    $lines.Add('')
    $lines.Add('System Information')
    $lines.Add('-' * $w)
    foreach ($k in $SysInfo.Keys) { $lines.Add('  ' + ($k + ':').PadRight(28) + ' ' + $SysInfo[$k]) }
    $lines.Add('')
    $cats = Get-Categories $Results
    $foundCount = Get-FoundCount $Results
    foreach ($cat in $cats.Keys) {
        $items = $cats[$cat]
        $lines.Add("$cat  ($(Get-FoundCount $items)/$($items.Count))")
        $lines.Add('-' * $w)
        foreach ($item in $items) {
            $status = if ($item.Found) { 'installed' } else { 'NOT FOUND' }
            $ver = if ($item.Found) { $item.Version } else { '' }
            $lines.Add('  ' + ([string]$item.Name).PadRight(28) + '  ' + $status.PadRight(14) + '  ' + $ver)
            if ($item.Path) { $lines.Add('  ' + (' ' * 28) + '  path: ' + $item.Path) }
        }
        $lines.Add('')
    }
    $lines.Add('=' * $w)
    $lines.Add("  Total: $foundCount/$($Results.Count) tools installed")
    $lines.Add('=' * $w)
    return ($lines -join "`n")
}

# ---------------------------------------------------------------------------
# HTML report (every interpolated value goes through ConvertTo-HtmlText)
# ---------------------------------------------------------------------------
$CssText = '
    *, *::before, *::after { box-sizing: border-box; margin: 0; padding: 0; }
    :root {
      --bg: #0f172a; --surface: #1e293b; --surface2: #273549;
      --border: #334155; --text: #e2e8f0; --dim: #94a3b8;
      --accent: #38bdf8; --green: #4ade80; --red: #f87171;
      --yellow: #facc15; --radius: 8px;
    }
    body { background: var(--bg); color: var(--text); font-family: ''Segoe UI'', system-ui, sans-serif; font-size: 14px; }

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

$JsText = '
    const searchBox = document.getElementById(''search'');
    searchBox.addEventListener(''input'', () => {
      const q = searchBox.value.toLowerCase().trim();
      document.querySelectorAll(''.tool-table tbody tr'').forEach(row => {
        if (!q) { row.classList.remove(''hidden''); return; }
        const name   = row.dataset.name  || '''';
        const cmd    = row.dataset.cmd   || '''';
        const status = row.dataset.status|| '''';
        const cells  = Array.from(row.querySelectorAll(''td'')).map(td => td.textContent.toLowerCase()).join('' '');
        row.classList.toggle(''hidden'', !name.includes(q) && !cmd.includes(q) && !cells.includes(q));
      });
    });
    '

function Get-CertCell($Entry) {
    if (-not $Entry.Found) { return '<td><span class="badge cert-na">' + ([string][char]0x2014 + ' Not Installed') + '</span></td>' }
    $g = Get-CertGuidance $Entry.Cmd
    if ($g[0]) { $badge = '<span class="badge cert-required">' + ([string][char]0x26A0 + ' Cert Required') + '</span>' }
    else { $badge = '<span class="badge cert-auto">' + ([string][char]0x2714 + ' Auto') + '</span>' }
    return '<td><details class="cert-details"><summary>' + $badge + '</summary><div class="cert-instr">' + $g[1] + '</div></details></td>'
}

function Build-HtmlReport($Results, $SysInfo, [string]$Timestamp) {
    $cats = Get-Categories $Results
    $Found = Get-FoundCount $Results
    $total = $Results.Count
    $Missing = $total - $Found
    $Pct = Get-Pct $Found $total
    $nl = "`n"

    $nav = New-Object System.Collections.Generic.List[string]
    foreach ($cat in $cats.Keys) {
        $anchor = $cat.ToLowerInvariant().Replace(' ', '-').Replace('&', 'and')
        $nav.Add('<a href="#' + (ConvertTo-HtmlText $anchor) + '">' + (ConvertTo-HtmlText $cat) + '</a>')
    }
    $navLinks = $nav -join $nl

    $statCards = New-Object System.Text.StringBuilder
    foreach ($cat in $cats.Keys) {
        $items = $cats[$cat]
        $cf = Get-FoundCount $items; $ct = $items.Count; $cp = Get-Pct $cf $ct
        [void]$statCards.Append('<div class="stat-card">' +
            '<div class="stat-cat">' + (ConvertTo-HtmlText $cat) + '</div>' +
            '<div class="stat-num">' + (ConvertTo-HtmlText $cf) + '<span class="stat-total">/' + (ConvertTo-HtmlText $ct) + '</span></div>' +
            '<div class="stat-bar"><div class="stat-fill" style="width:' + (ConvertTo-HtmlText $cp) + '%"></div></div>' +
            '</div>' + $nl)
    }

    $tables = New-Object System.Text.StringBuilder
    foreach ($cat in $cats.Keys) {
        $items = $cats[$cat]
        $anchor = $cat.ToLowerInvariant().Replace(' ', '-').Replace('&', 'and')
        $cf = Get-FoundCount $items
        $rows = New-Object System.Text.StringBuilder
        foreach ($item in $items) {
            if ($item.Found) { $cls = 'status-found'; $icon = $chk; $text = 'Installed'; $st = 'found'; $ver = $item.Version }
            else { $cls = 'status-missing'; $icon = $crs; $text = 'Not found'; $st = 'missing'; $ver = $dash }
            $path = if ($item.Path) { $item.Path } else { $dash }
            $nameL = ConvertTo-HtmlText ([string]$item.Name).ToLowerInvariant()
            $cmdL = ConvertTo-HtmlText ([string]$item.Cmd).ToLowerInvariant()
            [void]$rows.Append('<tr data-name="' + $nameL + '" ' +
                '    data-cmd="' + $cmdL + '" ' +
                '    data-status="' + $st + '" ' +
                '    data-instr="' + $cmdL + '">' +
                '<td><span class="tool-name">' + (ConvertTo-HtmlText $item.Name) + '</span>' +
                '    <code class="tool-cmd">' + (ConvertTo-HtmlText $item.Cmd) + '</code></td>' +
                '<td><span class="status-badge ' + $cls + '">' + (ConvertTo-HtmlText $icon) + ' ' + (ConvertTo-HtmlText $text) + '</span></td>' +
                '<td class="ver-cell">' + (ConvertTo-HtmlText $ver) + '</td>' +
                '<td class="path-cell"><code>' + (ConvertTo-HtmlText $path) + '</code></td>' +
                (Get-CertCell $item) +
                '</tr>' + $nl)
        }
        [void]$tables.Append('<section id="' + (ConvertTo-HtmlText $anchor) + '" class="tool-section">' +
            '<div class="section-header">' +
            '<h2>' + [char]::ConvertFromUtf32(0x1F4E6) + ' ' + (ConvertTo-HtmlText $cat) + '</h2>' +
            '<span class="section-badge">' + (ConvertTo-HtmlText $cf) + '/' + (ConvertTo-HtmlText $items.Count) + '</span>' +
            '</div>' +
            '<table class="tool-table">' +
            '<thead><tr>' +
            '<th>Tool</th><th>Status</th><th>Version</th><th>Path</th><th>' + [char]::ConvertFromUtf32(0x1F512) + ' Zscaler SSL</th>' +
            '</tr></thead>' +
            '<tbody>' + $rows.ToString() + '</tbody>' +
            '</table>' +
            '</section>' + $nl)
    }

    $sysRowsSb = New-Object System.Text.StringBuilder
    foreach ($k in $SysInfo.Keys) {
        [void]$sysRowsSb.Append('<tr><td class="si-key">' + (ConvertTo-HtmlText $k) + '</td><td>' + (ConvertTo-HtmlText $SysInfo[$k]) + '</td></tr>')
    }

    $css = $CssText; $js = $JsText
    $statCardsText = $statCards.ToString(); $tablesText = $tables.ToString(); $sysRows = $sysRowsSb.ToString()
    $ets = ConvertTo-HtmlText $Timestamp
    $h = New-Object System.Text.StringBuilder
    [void]$h.Append('<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Dev Tool Scanner Report</title>
<style>')
    [void]$h.Append($css)
    [void]$h.Append(('</style>
</head>
<body>

<nav class="navbar">
  <div class="brand">
    <span class="brand-title">' + [char]::ConvertFromUtf32(0x1F50D) + ' Dev Tool Scanner</span>
    <span class="brand-sub">Professional Services</span>
  </div>
  <div class="nav-links">'))
    [void]$h.Append($navLinks)
    [void]$h.Append(('</div>
  <div class="search-wrap"><input id="search" type="search" placeholder="' + [char]::ConvertFromUtf32(0x1F50D) + ' Filter tools' + [string][char]0x2026 + '"></div>
</nav>

<div class="hero">
  <h1>Developer Tool Scanner</h1>
  <p class="sub">Generated: '))
    [void]$h.Append($ets)
    [void]$h.Append(('</p>

  <div class="summary-pills">
    <span class="pill pill-green">' + [string][char]0x2714 + ' '))
    [void]$h.Append($Found)
    [void]$h.Append((' Installed</span>
    <span class="pill pill-red">' + [string][char]0x2718 + ' '))
    [void]$h.Append($Missing)
    [void]$h.Append((' Missing</span>
    <span class="pill pill-accent">' + [char]::ConvertFromUtf32(0x1F4CA) + ' '))
    [void]$h.Append($Pct)
    [void]$h.Append('% Coverage</span>
  </div>

  <div class="stat-grid">
')
    [void]$h.Append($statCardsText)
    [void]$h.Append(('
  </div>
</div>

<div class="sysinfo-section">
  <h2>' + [string][char]0x2699 + ' System Information</h2>
  <table class="sysinfo-table"><tbody>'))
    [void]$h.Append($sysRows)
    [void]$h.Append('</tbody></table>
</div>

')
    [void]$h.Append($tablesText)
    [void]$h.Append(('

<footer class="footer">
  Developer Tool Scanner &nbsp;' + [string][char]0xB7 + '&nbsp; Zscaler Costa Rica &nbsp;' + [string][char]0xB7 + '&nbsp; Professional Services<br>
  Generated '))
    [void]$h.Append($ets)
    [void]$h.Append('
</footer>

<script>')
    [void]$h.Append($js)
    [void]$h.Append('</script>
</body>
</html>')
    return $h.ToString()
}

# ---------------------------------------------------------------------------
# JSON report (same layout as Python json.dumps(indent=2))
# ---------------------------------------------------------------------------
function Build-JsonReport($Results, $SysInfo, [string]$Timestamp) {
    $nl = "`n"
    $j = New-Object System.Text.StringBuilder
    [void]$j.Append('{' + $nl + '  "timestamp": ' + (ConvertTo-JsonString $Timestamp) + ',' + $nl + '  "system": {' + $nl)
    $keys = @($SysInfo.Keys)
    for ($i = 0; $i -lt $keys.Count; $i++) {
        $sep = if ($i -lt $keys.Count - 1) { ',' } else { '' }
        [void]$j.Append('    ' + (ConvertTo-JsonString $keys[$i]) + ': ' + (ConvertTo-JsonString $SysInfo[$keys[$i]]) + $sep + $nl)
    }
    [void]$j.Append('  },' + $nl + '  "tools": [' + $nl)
    for ($i = 0; $i -lt $Results.Count; $i++) {
        $r = $Results[$i]
        $sep = if ($i -lt $Results.Count - 1) { ',' } else { '' }
        $foundTxt = if ($r.Found) { 'true' } else { 'false' }
        $pathTxt = if ($r.Path) { ConvertTo-JsonString $r.Path } else { 'null' }
        [void]$j.Append('    {' + $nl +
            '      "category": ' + (ConvertTo-JsonString $r.Category) + ',' + $nl +
            '      "name": ' + (ConvertTo-JsonString $r.Name) + ',' + $nl +
            '      "cmd": ' + (ConvertTo-JsonString $r.Cmd) + ',' + $nl +
            '      "found": ' + $foundTxt + ',' + $nl +
            '      "version": ' + (ConvertTo-JsonString $r.Version) + ',' + $nl +
            '      "path": ' + $pathTxt + $nl +
            '    }' + $sep + $nl)
    }
    [void]$j.Append('  ]' + $nl + '}')
    return $j.ToString()
}

# ---------------------------------------------------------------------------
# Safe report output
# ---------------------------------------------------------------------------
function New-PathError([string]$Message) {
    return (New-Object System.ArgumentException($Message))
}

function Get-LinkInfo([string]$Path) {
    # Returns the link target (string) when $Path is a symlink/junction, else $null
    $i = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    if (-not $i) { return $null }
    if ($i.LinkType -eq 'SymbolicLink' -or $i.LinkType -eq 'Junction') {
        $t = @($i.Target)[0]
        if ($t) { return [string]$t }
        return ''
    }
    return $null
}

function Test-PathLexists([string]$Path) {
    return ((Test-Path -LiteralPath $Path) -or ($null -ne (Get-LinkInfo $Path)))
}

function Get-RealPath([string]$Path) {
    # realpath equivalent that works on 5.1 (no ResolveLinkTarget): walks the path
    # component by component, expanding symlinks/junctions, then applies '..'.
    if (-not [System.IO.Path]::IsPathRooted($Path)) {
        $Path = [System.IO.Path]::Combine((Get-Location).ProviderPath, $Path)
    }
    $root = [System.IO.Path]::GetPathRoot($Path)
    if ($script:IsWin -and ($root.Length -eq 0 -or -not ($script:SepChars -contains $root[$root.Length - 1]))) {
        $Path = [System.IO.Path]::GetFullPath($Path)
        $root = [System.IO.Path]::GetPathRoot($Path)
    }
    $queue = New-Object 'System.Collections.Generic.List[string]'
    $queue.AddRange([string[]]$Path.Substring($root.Length).Split($script:SepChars))
    $cur = $root
    $depth = 0
    while ($queue.Count -gt 0) {
        $comp = $queue[0]
        $queue.RemoveAt(0)
        if ($comp -eq '' -or $comp -eq '.') { continue }
        if ($comp -eq '..') {
            $parent = [System.IO.Path]::GetDirectoryName($cur)
            if ([string]::IsNullOrEmpty($parent)) { $cur = $root } else { $cur = $parent }
            continue
        }
        if ($cur.Length -gt 0 -and $script:SepChars -contains $cur[$cur.Length - 1]) { $next = $cur + $comp }
        else { $next = $cur + $script:Sep + $comp }
        $target = Get-LinkInfo $next
        if ($null -ne $target) {
            $depth++
            if ($depth -gt 40) { throw (New-PathError "too many levels of symbolic links: '$Path'") }
            if ([System.IO.Path]::IsPathRooted($target)) {
                $cur = [System.IO.Path]::GetPathRoot($target)
                $queue.InsertRange(0, [string[]]$target.Substring($cur.Length).Split($script:SepChars))
            }
            else {
                $queue.InsertRange(0, [string[]]$target.Split($script:SepChars))
            }
        }
        else { $cur = $next }
    }
    return $cur
}

function Resolve-OutputPath([string]$OutDir, [string]$Requested) {
    # Keeps $Requested inside $OutDir: rejects '..' escapes, outside absolute paths and symlinks.
    if ($script:IsWin -and (($Requested -replace '^[A-Za-z]:[\\/]', '').Contains(':'))) {
        throw (New-PathError "invalid output path: '$Requested'")
    }
    $root = Get-RealPath $OutDir
    if ([System.IO.Path]::IsPathRooted($Requested)) { $cand = $Requested }
    else { $cand = [System.IO.Path]::Combine($root, $Requested) }
    $resolved = Get-RealPath $cand
    $rootPrefix = $root.TrimEnd($script:SepChars) + $script:Sep
    if ($resolved.Equals($root, $script:PathCmp) -or $resolved.Equals($rootPrefix, $script:PathCmp) -or -not $resolved.StartsWith($rootPrefix, $script:PathCmp)) {
        throw (New-PathError "output path escapes output directory: '$Requested'")
    }
    if ($null -ne (Get-LinkInfo $cand)) {
        throw (New-PathError "refusing to write through symlink: '$Requested'")
    }
    return $resolved
}

function Set-PosixMode([string]$Path, [string]$Octal) {
    if ($script:IsWin) { return }
    try {
        [System.IO.File]::SetUnixFileMode($Path, [System.IO.UnixFileMode][Convert]::ToInt32($Octal, 8))
        return
    }
    catch { }
    $c = Get-Command -Name chmod -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($c) { & $c.Source $Octal $Path 2>$null }
}

function Write-SafeFile([string]$OutDir, [string]$Requested, [string]$Content, [bool]$Overwrite) {
    $target = Resolve-OutputPath $OutDir $Requested
    if ((Test-PathLexists $target) -and -not $Overwrite) {
        throw (New-PathError "'$Requested' already exists (use -Force to overwrite)")
    }
    if (Test-Path -LiteralPath $target -PathType Container) { throw (New-PathError "'$Requested' is a directory") }
    $dir = [System.IO.Path]::GetDirectoryName($target)
    if (-not (Test-Path -LiteralPath $dir -PathType Container)) { [void](New-Item -ItemType Directory -Path $dir -Force) }
    [void](Resolve-OutputPath $OutDir $Requested)   # re-verify containment after mkdir

    # Text files get the platform newline (Python text mode does the same)
    $nlText = if ($script:IsWin) { "`r`n" } else { "`n" }
    $Content = [regex]::Replace($Content, "\r?\n", $nlText)
    $bytes = (New-Object System.Text.UTF8Encoding($false)).GetBytes($Content)   # UTF-8, no BOM

    $tmp = [System.IO.Path]::Combine($dir, '.tmp_scanner_' + [guid]::NewGuid().ToString('N'))
    try {
        $fs = New-Object System.IO.FileStream($tmp, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
        try {
            Set-PosixMode $tmp '600'
            $fs.Write($bytes, 0, $bytes.Length)
            $fs.Flush($true)
        }
        finally { $fs.Dispose() }
        if ($null -ne (Get-LinkInfo $target)) { throw (New-PathError "refusing to write through symlink: '$Requested'") }
        if ($Overwrite -and (Test-Path -LiteralPath $target -PathType Leaf)) {
            if (-not $script:IsWin) {
                try { Set-PosixMode $tmp ([Convert]::ToString([int][System.IO.File]::GetUnixFileMode($target), 8)) } catch { }
            }
            [System.IO.File]::Replace($tmp, $target, $null)
        }
        else {
            [System.IO.File]::Move($tmp, $target)
        }
    }
    catch {
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
        throw
    }
    return $target
}

# ---------------------------------------------------------------------------
# main
# ---------------------------------------------------------------------------
function Stop-WithUsageError([string]$Message) {
    [Console]::Error.WriteLine('dev_tool_scanner.ps1: error: ' + $Message)
    exit 2
}

if (-not $Outdir) { $Outdir = (Get-Location).ProviderPath }

$textName = $null; $htmlName = $null; $jsonName = $null
if ($TextPath) { $textName = $TextPath } elseif ($TextReport -or $All) { $textName = $DefaultText }
if ($HtmlPath) { $htmlName = $HtmlPath } elseif ($HtmlReport -or $All) { $htmlName = $DefaultHtml }
if ($JsonPath) { $jsonName = $JsonPath } elseif ($Json -or $All) { $jsonName = $DefaultJson }

# Validate every output path up front, before the (slow) scan
try {
    foreach ($n in @($textName, $htmlName, $jsonName)) {
        if ($n) {
            $resolvedPath = Resolve-OutputPath $Outdir $n
            if ((Test-PathLexists $resolvedPath) -and -not $Force) {
                throw (New-PathError "'$n' already exists (use -Force to overwrite)")
            }
        }
    }
}
catch [System.ArgumentException] {
    Stop-WithUsageError $_.Exception.Message
}

$timestamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss', [System.Globalization.CultureInfo]::InvariantCulture)
$sysInfo = Get-SysInfo

Write-Host ''
Write-Host "  Scanning tools$ell" -ForegroundColor Cyan
$results = Invoke-ToolScan $Tools

if (-not $NoConsole) { Write-ConsoleReport $results $sysInfo }

try {
    if ($textName) {
        $saved = Write-SafeFile $Outdir $textName (Build-TextReport $results $sysInfo $timestamp) ([bool]$Force)
        Write-Host "  $chk Text report saved $arrow $saved" -ForegroundColor Green
    }
    if ($htmlName) {
        $saved = Write-SafeFile $Outdir $htmlName (Build-HtmlReport $results $sysInfo $timestamp) ([bool]$Force)
        Write-Host "  $chk HTML report saved $arrow $saved" -ForegroundColor Green
    }
    if ($jsonName) {
        $saved = Write-SafeFile $Outdir $jsonName (Build-JsonReport $results $sysInfo $timestamp) ([bool]$Force)
        Write-Host "  $chk JSON report saved $arrow $saved" -ForegroundColor Green
    }
}
catch [System.ArgumentException] {
    [Console]::Error.WriteLine('dev_tool_scanner.ps1: error: ' + $_.Exception.Message)
    exit 1
}
Write-Host ''
