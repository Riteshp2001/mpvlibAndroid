#!/bin/bash -e
set -euo pipefail

# All architecture builds share a source checkout. Later patches change the
# context of earlier ones, so reverse-checking individual patches can only
# detect pre-applied patches on the first pass through the stack.
stamp=$(git rev-parse --git-path mpvlib-patch-stack)
if ! mkdir "$stamp.lock"; then
	echo "Cannot lock the mpv patch stack: $stamp.lock" >&2
	exit 1
fi
trap 'rmdir "$stamp.lock"' EXIT

revision=$(git rev-parse HEAD)
patch_ids=$(git hash-object -- "$@")
stack_id=$(printf '%s\n' "$revision" "$patch_ids" | git hash-object --stdin)

# Check the last patch as well: a source refresh can leave the receipt in
# .git without leaving the patched files in the tree.
if git apply --reverse --check "${@: -1}" 2>/dev/null; then
	if [[ -f "$stamp" && $(cat "$stamp") == "$stack_id" ]]; then
		exit 0
	fi
	echo "mpv is already patched with a different or unrecorded stack. Use a fresh mpv source checkout." >&2
	exit 1
fi

for patch in "$@"; do
	if ! git apply --reverse --check "$patch" 2>/dev/null; then
		git apply "$patch"
	fi
done
printf '%s\n' "$stack_id" > "$stamp"
