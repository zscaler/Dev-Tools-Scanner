# **Overview**

The Developer Tool Scanner script automatically identifies developer tools and environments installed on local workstations. By scanning local developer stacks, the script enables organizations to:

- Gain full visibility into installed developer runtimes, package managers, CLIs, and tools.
  
- Identify local trust stores requiring Zscaler SSL certificate installation.
  
- Guide the creation of targeted SSL Inspection rules in Zscaler Internet Access (ZIA) to ensure security and prevent workflow disruptions.
  

  

# **Supported Developer Tools & Categories**

The scanner evaluates the workstation across the following key technical categories:

- **Languages & Runtimes**: Python 3, Python, Node.js, Bun, Ruby, PHP, Go, Rust (rustc), Java, Swift, Kotlin, Perl, .NET
  
- **Package Managers**: npm, Yarn, Pnpm, Pip3, Poetry, Uv, Conda, RubyGems (gem), Bundler, Cargo, Composer, Homebrew, Chocolatey, Winget, Maven, Gradle
  
- **Version Managers**: Nvm, Pyenv, Rbenv, Rustup
  
- **Source Control**: Git, GitHub CLI, GitLab CLI
  
- **Containers & Orchestration**: Docker, Podman, kubectl, Helm, Minikube
  
- **Cloud & IaC CLIs**: AWS CLI, Azure CLI, Gcloud, Terraform, Pulumi, Ansible, Firebase CLI, Vercel CLI, Netlify CLI
  
- **Editors & IDEs**: VS Code, Cursor
  
- **Security & Network**: OpenSSL, curl, wget, Snyk
  
- **Databases**: PostgreSQL (psql), MySQL, MongoDB Shell, Redis CLI, SQLite
  

  

# **Executing the Developer Tool Scanner**

Execute the scanner script from a terminal or command prompt on the developer workstation using the desired parameters.

- Command Line Options & Parameters
  

  

| **Parameter** | **Description**

\-t, --text | Write a plain-text report to a file (Default: dev\_tool\_report.txt).

\-H, --html | Write an HTML report to a file (Default: dev\_tool\_report.html).

\--json | Write JSON-formatted results to a file (Default: dev\_tool\_report.json).

\-a, --all | Shortcut to generate Text, HTML, and JSON reports with default filenames.

\--no-console | Suppress standard terminal console output.


# **Outcomes & Post-Scan Actions**

1. **Review Detected Tools**: Examine generated reports to verify installed tools and versions across developer endpoints.
   
2. **Configure Local Trust Stores**: For tools requiring custom SSL certificates (e.g., npm), update local configurations:
   

  

npm config set cafile /path/to/zscaler.pem

\# Or set the environment variable:

export NODE\_EXTRA\_CA\_CERTS=/path/to/zscaler.pem

3. **Update ZIA SSL Inspection Rules**: Use the scan findings to define or refine SSL Inspection bypasses or inspection rules within the ZIA Admin Portal.
   

They scan for 62 developer tools. Each tool is found via PATH and its version is read. A console report is always printed unless suppressed. A text report, an HTML report and a JSON file can optionally be written.

All report files must stay inside `--outdir` / `-Outdir` (default: current directory). Existing files are never overwritten without `--force` / `-Force`.

## Windows (`dev_tool_scanner.ps1`)

Windows PowerShell 5.1 or PowerShell 7+. No modules are needed.

```powershell
# Run once, bypassing the execution policy for this process only
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\dev_tool_scanner.ps1 -All
pwsh -NoProfile -ExecutionPolicy Bypass -File ./dev_tool_scanner.ps1 -All

# Or unblock the downloaded file once, then run normally
Unblock-File .\dev_tool_scanner.ps1
.\dev_tool_scanner.ps1

# Console report only
.\dev_tool_scanner.ps1

# Individual reports (default names: dev_tool_report.txt / .html / .json)
.\dev_tool_scanner.ps1 -TextReport -HtmlReport -Json
.\dev_tool_scanner.ps1 -t -H                       # short aliases
.\dev_tool_scanner.ps1 -TextPath scan.txt -HtmlPath scan.html -JsonPath scan.json

# Everything, into a folder, overwriting previous results, quiet console
.\dev_tool_scanner.ps1 -All -Outdir C:\Temp\scan -Force -NoConsole
```

Parameters:

| Parameter | Meaning |
|---|---|
| `-TextReport` (`-t`) / `-TextPath FILE` | Plain-text report (default `dev_tool_report.txt`) |
| `-HtmlReport` (`-H`) / `-HtmlPath FILE` | HTML report (default `dev_tool_report.html`) |
| `-Json` / `-JsonPath FILE` | JSON report (default `dev_tool_report.json`) |
| `-All` (`-a`) | Text, HTML and JSON with default names |
| `-Outdir DIR` | Directory the reports must stay inside (default: current directory) |
| `-Force` | Allow overwriting existing files |
| `-NoConsole` | Suppress the console report |

PowerShell has no optional-value parameters. A custom file name therefore uses a separate `-TextPath` / `-HtmlPath` / `-JsonPath` parameter, which also turns that report on.

The script file is pure ASCII, so it parses the same on 5.1 and 7+ with or without a BOM.

## Linux / macOS (`dev_tool_scanner.sh`)

Bash only. It works on macOS's stock bash 3.2 and on Linux bash 4/5, with no `jq` or Python.

```bash
chmod +x dev_tool_scanner.sh
./dev_tool_scanner.sh                 # console report only
./dev_tool_scanner.sh --all           # text + HTML + JSON, default names
./dev_tool_scanner.sh -t -H --json    # same thing, individually
./dev_tool_scanner.sh -t my.txt -H my.html --json my.json --outdir ./reports
./dev_tool_scanner.sh --all --force --no-console

# Without chmod
bash ./dev_tool_scanner.sh --all
```

Options (same as the Python script):

| Option | Meaning |
|---|---|
| `-t`, `--text [FILE]` | Plain-text report (default `dev_tool_report.txt`) |
| `-H`, `--html [FILE]` | HTML report (default `dev_tool_report.html`) |
| `--json [FILE]` | JSON report (default `dev_tool_report.json`) |
| `--all`, `-a` | Text, HTML and JSON with default names |
| `--outdir DIR` | Directory the reports must stay inside (default: current directory) |
| `--force` | Allow overwriting existing files |
| `--no-console` | Suppress the console report |
| `-h`, `--help` | Usage |

## Notes

- Report files are created with mode `0600` on Linux and macOS. On Windows they get the folder's default ACLs.
- Writes are atomic: a temp file in the same directory, then rename. Paths that escape the output directory via `..`, absolute paths or symlinks are rejected. So is a symlink at the target itself.
- Tools are run by the absolute path found on PATH, with a 10-second timeout and no shell evaluation.
- The system-information block has two small differences from the Python version. A `Scanner runtime` row (`bash x.y` / `PowerShell x.y`) replaces `Python (scanner)`. An extra `OS Distribution` row (from `sw_vers`, `/etc/os-release` or WMI) is added.
