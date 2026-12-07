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
   

