# AppSecAI CLI

Command-line tool for AppSecAI that lets you submit SARIF, JSON, CSV, or TSV vulnerability results and track automated fix progress directly from your terminal or CI pipeline.

- Submit SARIF, JSON, CSV, or TSV files and trigger fix workflows in one command
- Designed for local terminals and headless VM/CI environments


---

## Quick Start

```bash
# Install
curl -fsSL https://raw.githubusercontent.com/AppSecureAI/appsecai-cli/main/install.sh | bash
```


```bash
# Authenticate — paste your AppSecAI token when prompted
appsecai login

# Submit a SARIF, JSON, CSV, or TSV file for automated scanning and remediation
appsecai submit results.sarif --repo owner/repo --branch main

# Submit multiple scanner outputs as one multi-SAST run
appsecai submit --files "semgrep.sarif,codeql.sarif" --repo owner/repo --branch main

# Check fix status (one-time snapshot)
appsecai status <run-id>

# Watch live progress through Find → Triage → Remediation → Push stages
appsecai watch <run-id>
```


---

## Installation

### Recommended: Binary Install

```bash
curl -fsSL https://raw.githubusercontent.com/AppSecureAI/appsecai-cli/main/install.sh | bash
appsecai --version
```


macOS verification (recommended):

```bash
file /usr/local/bin/appsecai
codesign -dv --verbose=4 /usr/local/bin/appsecai
appsecai --version
```

If runtime is blocked on macOS (for example `zsh: killed`):

```bash
sudo xattr -d com.apple.provenance /usr/local/bin/appsecai 2>/dev/null || true
sudo xattr -d com.apple.quarantine /usr/local/bin/appsecai 2>/dev/null || true
sudo codesign -f -s - /usr/local/bin/appsecai
appsecai --version
```

Installer behavior:

- Installs to `/usr/local/bin/appsecai`
- Creates a legacy alias at `/usr/local/bin/appsecai-cli` for backward compatibility only; use `appsecai` in new commands/docs
- May request `sudo` if `/usr/local/bin` is not writable

For full installation options, see the [installation guide](https://portal.cloud.appsecai.io/docs/cli#install).

---

## Authentication

Authenticate with your AppSecAI token. If `-t` is omitted, the token is prompted interactively (input hidden):

```bash
appsecai login
# Paste your CLI token (input hidden), press Enter to continue
```

Provide the token non-interactively:

```bash
appsecai login -t <your-token>
```


Log out and remove stored credentials:

```bash
appsecai logout

# Skip confirmation prompt:
appsecai logout --force
```

---

## Commands

| Command                                                                       | Description                                                                                                    |
| ----------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| `appsecai login [-t <token>] [-u <url>]`                                      | Authenticate; prompts for token interactively if `-t` is omitted                                               |
| `appsecai submit <file> -r <owner/repo> -b <branch>`                          | Submit SARIF, JSON, CSV, TSV, or XML to start scanning and remediation                                         |
| `appsecai submit --files <paths> -r <owner/repo> -b <branch>`                 | Submit multiple files as one multi-SAST run                                                                    |
| `appsecai watch <run-id> [--org-id <org-id>]`                                 | Watch fix progress live; CI flags can fail on timeout and write summaries                                      |
| `appsecai status <run-id> [--org-id <org-id>] [-j]`                           | Check fix status snapshot; `-j/--json` outputs JSON                                                            |
| `appsecai vulnerabilities run <run-id> --org-id <org-id>`                     | List paginated per-finding reachability, exploitability, severity provenance, risk, remediation result and PR  |
| `appsecai vulnerabilities detail <vulnerability-id> --org-id <org-id>`        | Show one finding: location, remediation, validation checks and failure reasons, PR and state                   |
| `appsecai vulnerabilities diff <vulnerability-id> --org-id <org-id>`          | Show the fix as a unified diff, including findings without a pull request                                      |
| `appsecai vulnerabilities create-pr <vulnerability-id> --org-id <org-id>`     | Approve a finding's fix and open its pull request later (`--dry-run` to preview, `--yes` to confirm)           |
| `appsecai runs list --org-id <org-id>`                                        | List organization runs with ID, status, repository, branch and creation time                                   |
| `appsecai runs get <run-id> --org-id <org-id>`                                | Show one run with its fix counts (fixed, validation failed, manual review, skipped by policy, PRs, fix rate)   |
| `appsecai runs findings <run-id> --org-id <org-id>`                           | List per-finding outcomes with reasons and PRs; `--outcome` filters, `--json` for scripting                    |
| `appsecai runs prs <run-id> --org-id <org-id>`                                | List the run's pull requests with state                                                                        |
| `appsecai runs issues <run-id> --org-id <org-id>`                             | List the run's GitHub issues                                                                                   |
| `appsecai runs summary <run-id> --org-id <org-id> [--force]`                  | Compute (or recompute) the run summary                                                                         |
| `appsecai runs create-prs <run-id> --org-id <org-id>`                         | Open the pull requests a run has not opened yet (`--dry-run` to preview, `--yes` to confirm)                   |
| `appsecai results <run-id> [--show] [--download] [-j] [--include-fixed-code]` | Preview run results, show grouped inline output, download the full artifact, or print it as JSON (`-j/--json`) |
| `appsecai logout [-f]`                                                        | Remove stored credentials; `-f/--force` skips confirmation                                                     |
| `appsecai doctor [--repo <owner/repo>] [--file <path>] [-j]`                  | Diagnose auth, endpoint, repository, backend, and file setup                                                   |
| `appsecai version`                                                            | Print CLI version                                                                                              |
| `appsecai --help`                                                             | Show command usage                                                                                             |

Key `submit` flags:

| Flag                          | Description                                                                                                                                                                                                     |
| ----------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `-r, --repo <owner/repo>`     | Repository (required)                                                                                                                                                                                           |
| `-b, --branch <branch>`       | Branch to remediate (required)                                                                                                                                                                                  |
| `--files <paths>`             | Comma- or newline-separated vulnerability result files; supports simple `*` and `**` globs                                                                                                                      |
| `--auto-create-prs`           | Enable automatic PR creation (PRs are not created by default)                                                                                                                                                   |
| `--no-auto-remediate`         | Skip remediation and validation for this run. Remediation is on by default unless organization or application settings turn it off                                                                              |
| `-m, --mode <mode>`           | Processing mode (default: the server default (grouped, smart); `group_cc` groups related vulnerabilities; `individual_cc` keeps one PR per finding; `individual` keeps one PR per finding without code context) |
| `--pr-audience <values>`      | Target generated PR content for `security`, `engineering`, or both audiences                                                                                                                                    |
| `--allow-missing-repo-access` | Start the run even if the AppSecAI GitHub App cannot yet push to the target repo (default: off; without it, submit fails fast). See below.                                                                      |
| `--idempotency-key <key>`     | Continue an earlier submit whose outcome was unknown without creating a second run (default: a new key for each submit). See below.                                                                             |

Without `--mode`, the CLI sends no processing mode and the server default applies: grouped remediation with the smart grouping strategy. Pass `--mode` only to choose a different mode for one submission. Without `--max-vulnerabilities-per-pr`, the repository grouping settings or the server default set the per-PR limit.

CSV, TSV, and XML content is accepted by the CLI and validated by the backend. Use `--skip-content-validation` when you want JSON/SARIF content checks delegated to the backend as well.

### Missing repo push access (fail fast + override)

Before a run starts, the platform verifies that the AppSecAI GitHub App can push
to the target repository. If it cannot, `submit` **fails fast** with a non-zero
exit and an actionable message (which repo, why, and how to fix it) instead of
starting a run that could do hours of work and then fail at PR-push time.

Use `--allow-missing-repo-access` for the licensed-org case: your organization is
licensed and the App is installed, but the target repository simply has not been
added to the App yet. The run starts immediately, and the pull requests with the
fixes are pushed once the repository is added to the AppSecAI GitHub App. When the
flag is used, the CLI prints a notice that fixes will not be delivered until repo
access is granted.

```bash
# Start now even though the repo isn't added to the App yet
appsecai submit results.sarif --repo myorg/myrepo --branch main --allow-missing-repo-access
```

### Retries and duplicate runs

Each `submit` sends one idempotency key on every attempt. When the server
honours it, the CLI resends after a gateway error, a timeout or a dropped
connection, and the server returns the run the first attempt created instead
of creating a second one. If the submit still fails in a way that leaves its
outcome unknown, the CLI prints the key to reuse:

```bash
appsecai submit results.sarif --repo myorg/myrepo --branch main --idempotency-key <key>
```

Run the same command with the same files: the server returns the earlier run if
it exists and creates it once if it does not. A different request with the same
key is rejected with `IDEMPOTENCY_KEY_REUSED`. Against a server that does not
honour idempotency keys, the CLI does not resend a submit that may have reached
the server and instead asks you to check `appsecai runs list` or the dashboard.

Key `watch` flags:

| Flag                    | Description                                                     |
| ----------------------- | --------------------------------------------------------------- |
| `--fail-on-timeout`     | Exit non-zero if watch reaches `--timeout`                      |
| `--finalize`            | Compute the final server summary before writing terminal output |
| `--compute-summary`     | Alias for `--finalize`                                          |
| `--summary-json <path>` | Write terminal run status and summary JSON                      |
| `--summary-md <path>`   | Write terminal run status and summary markdown                  |
| `-j, --json`            | Print terminal watch result as JSON                             |

Key `results` flags:

| Flag                   | Description                                                                                                        |
| ---------------------- | ------------------------------------------------------------------------------------------------------------------ |
| `--show`               | Show grouped PR/issue results inline in the terminal (no file write)                                               |
| `--download`           | Download full JSON artifact to `appsecai-results-<run-id>.json`                                                    |
| `-j, --json`           | Print the full results payload to stdout as exactly one parseable JSON document (progress and errors go to stderr) |
| `--include-fixed-code` | Include fixed-code payload in `--show`, `--download`, or `--json` output                                           |

Key `vulnerabilities run` flags:

| Flag                            | Description                                                                       |
| ------------------------------- | --------------------------------------------------------------------------------- |
| `--org-id <org-id>`             | Organization scope required by the canonical run-vulnerabilities API              |
| `--limit <count>`               | Maximum findings to return (default: `20`)                                        |
| `--offset <count>`              | Number of findings to skip (default: `0`)                                         |
| `--remediation-result <result>` | Filter: `fixed`, `unable_to_fix` or `not_scheduled`                               |
| `--triage-result <result>`      | Filter: `true_positive`, `false_positive` or `inconclusive`                       |
| `--fix-status <status>`         | Filter by remediation status                                                      |
| `--status <status>`             | Filter by vulnerability status                                                    |
| `--severity <severity>`         | Filter: `critical`, `high`, `medium`, `low` or `info`                             |
| `--cwe <cwe>`                   | Filter by CWE, for example `CWE-79`                                               |
| `--json`                        | Print the full versioned assessment payload without flattening or renaming fields |

#### Fix counts

`status`, `watch`, `results`, `runs get` and `runs findings` report the same fix counts for a finished run:
**Fixed**, **Validation failed**, **Manual review** and **Skipped by policy** (these never overlap), any other
non-zero outcome, **Never attempted** (findings remediation was not tried for; it overlaps the others), **PRs
opened**, and **Fix rate** (fixed divided by true positives). The counts come from the server's typed outcome
summary; when an older server does not send it, the CLI falls back to the legacy summary fields and says so.
`status --json`, `watch --json` and `watch --summary-json` add a `fix_results` object with these counts and report
the raw server `run_status` (for example `completed_with_warnings`).

#### Fixes without pull requests, and late pull requests

Runs do not open pull requests by default. `vulnerabilities diff` prints the fix for a finding as a unified diff
(the server's patch, or the same diff computed locally from the original and fixed code). To publish later, use
`vulnerabilities create-pr` for one finding or `runs create-prs` for every fix in a run that has no pull request yet.
Both need `--yes`, and both support `--dry-run`. `runs create-prs` never closes or recreates existing pull requests;
`--payload-id` (repeatable) limits it to specific PR payloads. Commands that a server does not support yet print
"not supported by this server version".

Human output uses concise labels and fails closed for unverified or future reachability values. It keeps
verified **Reachable**, **Likely reachable**, **Not reachable**, **Not applicable**, and **Unknown**
distinct; shows exploitability as an evidence-backed band; and reports inherent severity/provenance
separately from risk or priority. Use `vulnerabilities detail` or `--json` for complete evidence.

---

## Usage Examples

### Submit and watch

```bash
# Submit SARIF, JSON, CSV, TSV, or XML file
appsecai submit results.sarif --repo myorg/myrepo --branch main

# Submit multiple SAST outputs in one run
appsecai submit --files "semgrep.sarif,codeql.sarif,bandit.json" --repo myorg/myrepo --branch main

# Newline-separated and glob inputs are also supported
appsecai submit --files $'semgrep.sarif\ncodeql.sarif' --repo myorg/myrepo --branch main
appsecai submit --files "reports/**/*.sarif" --repo myorg/myrepo --branch main

# Watch live progress
appsecai watch <run-id>

# CI-safe watch: fail on timeout, compute summary, and write artifacts
appsecai watch <run-id> --fail-on-timeout --finalize --summary-json summary.json --summary-md summary.md --json

# Watch or fetch status through org-scoped endpoints when available
appsecai watch <run-id> --org-id <org-id>
appsecai status <run-id> --org-id <org-id>
```


### Check status in JSON format

```bash
appsecai status <run-id> --json
```

### Preview and download results

```bash
# Preview mode: summary-oriented terminal output
appsecai results <run-id>

# Show mode: grouped terminal output (no artifact file write)
appsecai results <run-id> --show

# Download mode: writes full JSON artifact to disk
appsecai results <run-id> --download

# JSON mode: prints the full results payload to stdout as a single JSON document
appsecai results <run-id> --json
appsecai results <run-id> --json | jq '.summary'

# Per-finding intelligence from the org-scoped canonical endpoint
appsecai vulnerabilities run <run-id> --org-id <org-id> --limit 20
appsecai vulnerabilities run <run-id> --org-id <org-id> --offset 20 --limit 20
appsecai vulnerabilities run <run-id> --org-id <org-id> --json | jq '.vulnerabilities'

# Show grouped output with per-file fixed code blocks
appsecai results <run-id> --show --include-fixed-code

# Download complete payload including fixed code
appsecai results <run-id> --download --include-fixed-code
```

Typical post-completion evaluation sequence:

1. `appsecai results <run-id>` for fast preview.
2. `appsecai results <run-id> --show` for grouped terminal deep-dive.
3. `appsecai results <run-id> --download` for full artifact retrieval.

#### Interpreting consistency signals

The `results` command compares `summary.total_vulnerabilities` with the findings named in `finding_results` and the
PR, issue and manual-review rows. Differences surface as `[SUMMARY_COUNT_MISMATCH]` warnings, with message text for
two lifecycle phases:

- **Advisory** (runs still in progress): row coverage can be partial while the run is still executing. Re-check after
  the run completes.
- **Actionable** (finished runs, for example `completed`, `completed_with_warnings`, `failed`, `cancelled`): a
  difference on a finished run warrants investigation. Use `--download` to inspect the raw artifact.

Distinct PR URL count and vulnerability-indexed PR row count are intentionally different dimensions.

Grouped PR rows include a grouped-fix line when the server provides grouping metadata, for example
`Grouped fix: PR #3422 fixes 2 vulnerabilities`.

#### Fixed-code provenance labels

When using `--show --include-fixed-code`, each fixed-code block displays a `Provenance:` line:

| Server value             | User-facing label      |
| ------------------------ | ---------------------- |
| `final_artifact`         | Final artifact         |
| `grouped_final_artifact` | Grouped final artifact |
| `remediate_fallback`     | Remediation fallback   |
| `unavailable` or unknown | Unavailable            |

### Full flow

#### Interactive path (`submit -> watch -> results`)

```bash
appsecai login
appsecai submit results.sarif --repo myorg/myrepo --branch main
appsecai watch <run-id>
appsecai results <run-id>
```

#### Snapshot path (`submit -> status -> results`)

```bash
appsecai login
appsecai submit results.sarif --repo myorg/myrepo --branch main
appsecai status <run-id>
appsecai results <run-id>
```


For more usage examples, see the [usage guide](https://portal.cloud.appsecai.io/docs/cli#usage).

---

## Configuration


---

## Troubleshooting

For troubleshooting help, see the [troubleshooting guide](https://portal.cloud.appsecai.io/docs/cli#troubleshooting).


---

## Documentation


---

## Support

- Issues: Use the repository issue tracker in your current repo host.

---

## License

MIT
