#!/bin/sh
# Apply the universal7880 LineageOS 24 platform patches to a synced tree.
#
#   patches/apply-patches.sh /path/to/lineage-24.0-tree
#
# Each directory under patches/ mirrors a project path in the tree
# (patches/system/bpf -> system/bpf). Patches are applied with `git am` on a
# new local branch `u7880-los24`, so `repo sync` leaves them alone; use
# `repo sync -l` or rebase the branch yourself when you update the tree.
# Re-running is safe: a project that already has the branch is skipped.
set -e

TOP=${1:?usage: $0 <lineage-24.0 tree>}
HERE=$(cd "$(dirname "$0")" && pwd)
BRANCH=u7880-los24
[ -d "$TOP/.repo" ] || { echo "$TOP is not a repo tree" >&2; exit 1; }

find "$HERE" -name '*.patch' -exec dirname {} \; | sort -u | while read -r dir; do
	project=${dir#"$HERE"/}
	[ -d "$TOP/$project/.git" ] || [ -f "$TOP/$project/.git" ] || {
		echo "missing project: $project" >&2; exit 1; }
	if git -C "$TOP/$project" rev-parse -q --verify "refs/heads/$BRANCH" >/dev/null; then
		echo "== $project: branch $BRANCH exists, skipped"
		continue
	fi
	echo "== $project"
	git -C "$TOP/$project" checkout -q -b "$BRANCH"
	git -C "$TOP/$project" am -q "$dir"/*.patch || {
		echo "failed in $project; fix it or run: git -C $TOP/$project am --abort" >&2
		exit 1
	}
done
echo "All patches applied."
