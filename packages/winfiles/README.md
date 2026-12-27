# Windows checkout saves

The editor and model sandbox use `winfiles.publish(dir, leaf, before, bytes)`
for new and changed files on Windows. The caller validates the workspace,
opens each parent component without following links, and supplies the expected
`std.sys.Stat` or `.None` for a new file. A false result indicates a collision
or a stale snapshot. An OS error leaves the destination unmodified.
The Windows-only system service is supplied by the application or test root
through `winfiles.System`. It is shared by the host and sandbox service bundles.

Blood 0.0.25 returns `ENOSYS` for a replacing `DirFd.rename_at_bytes` on
Windows. This package uses Blood declarations for Windows SDK functions.
It stages an exclusive sibling, flushes its bytes, reopens the same handle
with delete access and calls `NtSetInformationFile` with the pinned parent
as `RootDirectory`. A new file uses `FileRenameInformation` without
replacement. An existing file uses `FileRenameInformationEx` with replacement
and POSIX semantics to keep the locked old handle open until publication.

Only ordinary local NTFS files are supported. Replacement requires one link,
one unnamed data stream, ordinary attributes, and an owner, group and DACL
identical to a new sibling. The old file is locked for cooperating editors,
and the snapshot is checked again immediately before publication. Unrelated
programs that mutate names outside this protocol can still race the final
check. The application never falls back to a pathname-based replacement.

Run `blood --frozen test --engine native packages/winfiles` on Windows.
The tests check UTF-16 layout, no-replace collisions, stale snapshots and a
renamed parent with a decoy directory at the original path. The packaged
smoke test adds junction, hard link and named-stream checks. Other systems
test buffer construction and the platform guard, then use the existing
Unix editor and sandbox implementations.
