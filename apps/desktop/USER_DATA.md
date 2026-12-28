# Werk data migration

Use this maintenance command on macOS or Linux to move a legacy **n8n Loop** or **Rokura** folder into **n8n Werk** under a parent directory you choose. The command preserves the original Werk data format. BloodyWerk continues to use its own profile. Normal startup never runs a migration.

Close Werk, Loop, their CLI processes and any editors or shells using the affected checkouts. Back up the parent directory and linked repositories first. Use a trusted local installation with ordinary directories on one filesystem. The selected parent must already exist. Give its canonical absolute path in UTF-8, with no symlinks or trailing slash.

## Preview

From the BloodyWerk repository root, use the pinned compiler and build a separate maintenance executable.

```sh
./scripts/bootstrap.sh
mkdir -p build/bin
.local/toolchain/blood pkg fetch
.local/toolchain/blood --frozen build desktop.migration.main --dev -o build/bin/werk-data
```

Set `app_data` to the directory **containing** the old profile. Preview reads directories and checks state markers without moving data.

```sh
app_data='/absolute/path/to/application-data'
build/bin/werk-data --preview "$app_data"
```

| Preview field | Meaning |
| --- | --- |
| `dir` | The expected n8n Werk directory. A fresh parent stays empty. |
| `moveFrom` | The legacy directory that would move, or null when no move is needed. Loop takes precedence over Rokura. |
| `leftBehind` | A separate real legacy profile that would stay in place. The compatibility symlink does not count. |
| `preserveCache` | An existing Werk folder without app state will move to a unique `n8n Werk.stub-…` sibling first. |
| `repairPending` | An earlier migration still needs its Git worktree registrations checked. |

Settings, a saved CLI session, databases, worktrees and the other [app state markers](../../packages/protocol/catalog.blood) distinguish saved profiles from caches. If both directories contain data or the existing Werk folder has a pending repair, the Werk profile wins and the legacy folder stays in place.

## Move and repair

After reviewing the paths, run the move explicitly. It checks the directories again under an advisory lock. Keep both apps closed throughout the move and repair.

```sh
build/bin/werk-data --apply "$app_data"
```

A Loop move records `migratedFrom`, creates a pending repair marker and attempts to leave a backward symlink. Check `linked` for the result and `backup` for any displaced cache. Rokura moves without the Loop symlink or repair marker. A failed rename reports `moveFailed` and the original data directory if recovery succeeded. If a folder changes during the operation, inspect the preserved directories before retrying.

When `repairPending` is true, run the separate repair command. It can change the `gitdir` registration inside each linked worktree's original local repository, which may be outside the application-data parent.

```sh
build/bin/werk-data --repair "$app_data"
```

Repair scans `n8n Werk/worktrees/<project>/<worktree>/<repo>`. It accepts ordinary absolute Git links whose registration points back to that exact checkout under Loop or Werk. It replaces only the validated back pointer, preserving its POSIX permission bits. It leaves the branch, working files and other registrations alone. Relative paths, linked files or directories, read-only registrations, nonstandard Git layouts and busy lock files require manual review.

The result counts `repaired`, already `current` and `failed` registrations. A nonzero failure count keeps the marker for a retry. Keep the compatibility link until all checkouts work at their new locations. A successful command exits with 0. An incomplete move, failed repair or I/O error exits with 1. Invalid input or a refused operation exits with 2.
