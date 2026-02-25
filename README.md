# opkssh-helpers

Helper script(s) for keeping an `opkssh` key fresh so users can run SSH workflows with fewer manual re-logins.

## What this repo contains

- `opkssh-run.sh`: checks for a local key and triggers `opkssh login <configured account>` when needed.

## What `opkssh-run.sh` does

1. Looks for a key at `~/.ssh/id_ecdsa` (default).
1. If missing, runs `opkssh login "$OPKSSH_ACCOUNT"`.
1. If present, tries to read certificate expiry using:
   - `openssl x509 -enddate -noout -in ~/.ssh/id_ecdsa`
1. If expiry exists, it re-auths when expiry is within 1 hour (`CERT_EXPIRY_THRESHOLD=3600`).
1. If expiry cannot be read, it falls back to file age and re-auths when key age exceeds `KEY_MAX_AGE - CERT_EXPIRY_THRESHOLD` (default `43200 - 3600 = 39600`).

## Prerequisites

- `opkssh` installed and available in `PATH`
- `openssl`
- `bash`
- `stat` and `date` (script supports both macOS and Linux variants for these checks)

## Usage

Run directly:

```bash
bash opkssh-run.sh
```

Or make executable and run:

```bash
chmod +x opkssh-run.sh
./opkssh-run.sh
```

## Typical workflow

Use this script before SSH commands:

```bash
./opkssh-run.sh && ssh user@host
```

You can also alias it:

```bash
alias opkssh-refresh="$PWD/opkssh-run.sh"
```

Then:

```bash
opkssh-refresh && ssh user@host
```

Recommended: wire it into `~/.ssh/config` so SSH triggers refresh automatically.

```sshconfig
Host azimuth-slurm
    HostName slurm.cam.uksrc.org
    User <username>
    IdentityFile ~/.ssh/id_ecdsa
    IdentitiesOnly yes
Match host azimuth-slurm exec "/Path/to/opkssh-run.sh %h"
```

Notes:

- Replace `<username>` and `/Path/to/opkssh-run.sh` with your values.
- `%h` passes the resolved host to the script (safe even if unused by the script today).
- Ensure the script is executable: `chmod +x /Path/to/opkssh-run.sh`

## Configuration

Edit variables at the top of `opkssh-run.sh`:

- `OPKSSH_ACCOUNT`: account/org used by `opkssh login` (default `skaiam`)
- `KEY_PATH`: key location (default `~/.ssh/id_ecdsa`)
- `CERT_EXPIRY_THRESHOLD`: seconds before cert expiry to force refresh (default `3600`)
- `KEY_MAX_AGE`: assumed max key age in seconds for fallback logic (default `43200`, i.e. 12h)
- `KEY_AGE_THRESHOLD`: computed as `KEY_MAX_AGE - CERT_EXPIRY_THRESHOLD` and used when cert expiry cannot be parsed
