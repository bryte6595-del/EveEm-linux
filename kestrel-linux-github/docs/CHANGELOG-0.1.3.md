# Kestrel Linux 0.1.3

## Fix

The build script now removes Live Build-generated hook links before configuration
and runs the auto/config validation only once. This prevents the duplicate
`1000-create-mtab-symlink.hook.chroot` link failure seen during a repeated or
partially completed configuration attempt.

## Verification

- Shell syntax checked.
- Source audit passed.
- ZIP integrity checked.
- A complete ISO build and boot test have not yet been performed.
