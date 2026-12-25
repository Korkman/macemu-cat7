#! /bin/bash
# Updates "usb-passthrough" from upstream and rebuilds "appimage" from the branches in branches.txt.
# Runs in a clone with full history, whose remote "origin" is the fork. Pushes to origin, except with DRY_RUN=y.
set -euo pipefail

UPSTREAM="${UPSTREAM:-https://github.com/cat7/macemu-cat7}"
BASE="${BASE:-usb-passthrough}"
LIST="$(dirname "$(readlink -f "$0")")/branches.txt"

fail() {
	[ -z "${GITHUB_ACTIONS:-}" ] || echo "::error::$*"
	echo "ERROR: $*" >&2
	exit 1
}
push() {
	if [ "${DRY_RUN:-n}" = y ]; then echo "dry run: git push $*"; else git push --quiet "$@"; fi
}

mapfile -t BRANCHES < <(sed 's/[[:space:]]*$//' "$LIST" | grep -v '^#' | grep .)
[ "${#BRANCHES[@]}" -gt 0 ] || fail "branches.txt is empty"

git fetch --quiet --no-tags --prune origin '+refs/heads/*:refs/remotes/origin/*'
git fetch --quiet --no-tags "$UPSTREAM" "$BASE"
base=$(git rev-parse FETCH_HEAD)

# this branch is a copy of upstream and is never rewritten
git merge-base --is-ancestor "origin/$BASE" "$base" || fail "$BASE has commits which upstream does not have"
if [ "$(git rev-parse "origin/$BASE")" != "$base" ]; then
	push origin "$base:refs/heads/$BASE"
	echo "$BASE: updated to $base"
fi

work=$(mktemp -d)
trap 'git worktree remove --force "$work/tree" 2>/dev/null || true; rm -rf "$work"' EXIT
git worktree add --quiet --detach "$work/tree" "$base"
for branch in "${BRANCHES[@]}"; do
	git rev-parse --verify --quiet "refs/remotes/origin/$branch" > /dev/null || fail "branch $branch does not exist"
	if ! git -C "$work/tree" merge --quiet --no-ff -m "Merge branch '$branch' into appimage" "origin/$branch"; then
		git -C "$work/tree" diff --name-only --diff-filter=U >&2
		fail "branch $branch does not merge. appimage was not changed."
	fi
	echo "merged $branch"
done

new=$(git -C "$work/tree" rev-parse HEAD)
old=$(git rev-parse --verify --quiet refs/remotes/origin/appimage || true)
if [ -n "$old" ] && [ "$(git rev-parse "$old^{tree}")" = "$(git rev-parse "$new^{tree}")" ]; then
	echo "appimage: source unchanged"
	exit
fi
# The tag keeps this version available after appimage was rebuilt
tag="appimage-$(date -u +%Y%m%d)-$(git rev-parse --short=8 "$new")"
push --atomic "--force-with-lease=refs/heads/appimage:$old" origin "$new:refs/heads/appimage" "$new:refs/tags/$tag"
echo "appimage: updated to $new ($tag)"
