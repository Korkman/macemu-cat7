#! /bin/bash
# Updates "usb-passthrough" from upstream and rebuilds from the branches in branches.txt:
#   appimage          the newest development version
#   appimage-release  the newest release, which gets the same changes
# Runs in a clone with full history, whose remote "origin" is the fork. Pushes to origin, except with DRY_RUN=y.
# Uses GITHUB_TOKEN, if set, to avoid the rate limits of the GitHub API.
set -euo pipefail

UPSTREAM="${UPSTREAM:-https://github.com/cat7/macemu-cat7}"
BASE="${BASE:-usb-passthrough}"
RELEASES="${RELEASES:-https://api.github.com/repos/cat7/macemu-cat7/releases?per_page=50}"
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

for branch in "${BRANCHES[@]}"; do
	git rev-parse --verify --quiet "refs/remotes/origin/$branch" > /dev/null || fail "branch $branch does not exist"
done

work=$(mktemp -d)
trap 'git worktree remove --force "$work/tree" 2>/dev/null || true; rm -rf "$work"' EXIT

checkout() {
	git worktree remove --force "$work/tree" 2> /dev/null || true
	git worktree add --quiet --detach "$work/tree" "$1"
}

# TARGET_BRANCH NEW_COMMIT NAME
publish() {
	local target="$1" new="$2" tag old
	old=$(git rev-parse --verify --quiet "refs/remotes/origin/$target" || true)
	# The tag keeps this version available after the branch was rebuilt
	tag="appimage-$3-$(git rev-parse --short=8 "$new")"
	push --atomic "--force-with-lease=refs/heads/$target:$old" origin "$new:refs/heads/$target" "$new:refs/tags/$tag"
	echo "$target: updated to $new ($tag)"
}

same_source() {
	git rev-parse --verify --quiet "refs/remotes/origin/$1" > /dev/null &&
		[ "$(git rev-parse "origin/$1^{tree}")" = "$(git rev-parse "$2^{tree}")" ]
}

update_development() {
	local branch new
	checkout "$base"
	for branch in "${BRANCHES[@]}"; do
		if ! git -C "$work/tree" merge --quiet --no-ff -m "Merge branch '$branch' into appimage" "origin/$branch"; then
			git -C "$work/tree" diff --name-only --diff-filter=U >&2
			fail "branch $branch does not merge. appimage was not changed."
		fi
		echo "appimage: merged $branch"
	done
	new=$(git -C "$work/tree" rev-parse HEAD)
	if same_source appimage "$new"; then
		echo "appimage: source unchanged"
	else
		publish appimage "$new" "$(date -u +%Y%m%d)"
	fi
}

# RELEASE UPSTREAM_COMMIT
update_release() {
	local release="$1" upstream="$2" branch commit new
	checkout "$upstream"
	{
		echo "Source for the AppImages of $release"
		echo
		echo "Release: $release"
		echo "Upstream: $upstream"
	} > "$work/message"
	for branch in "${BRANCHES[@]}"; do
		commit=$(git rev-parse "origin/$branch")
		# Adds only the changes made in the branch. Merging it could add newer commits of upstream to the release
		git diff --binary "$(git merge-base "$base" "$commit")" "$commit" > "$work/patch"
		if git -C "$work/tree" apply --reverse --check "$work/patch" 2> /dev/null; then
			echo "appimage-release: upstream already has $branch"
			continue
		fi
		if ! git -C "$work/tree" apply --3way --index "$work/patch" 2> "$work/errors"; then
			cat "$work/errors" >&2
			fail "$branch does not apply to $release. appimage-release was not changed."
		fi
		echo "Branch: $branch $commit" >> "$work/message"
		echo "appimage-release: added $branch"
	done
	new=$(git commit-tree "$(git -C "$work/tree" write-tree)" -p "$upstream" -F "$work/message")
	# a release can have the same source as the one before
	if same_source appimage-release "$new" &&
		[ "$(git log -1 --format=%B origin/appimage-release | sed -n 's/^Release: //p')" = "$release" ]; then
		echo "appimage-release: source unchanged"
	else
		publish appimage-release "$new" "release-$release"
	fi
}

# each one also if the other one fails
failed=n
(update_development) || failed=y

# cat7 releases the emulators separately, as sheepshaver-DATE and basiliskii-DATE. Both have the same source.
tag=$(curl -fsSL --retry 5 ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} "$RELEASES" |
	jq -r '[.[] | select((.draft | not) and (.tag_name | test("^(sheepshaver|basiliskii)-[0-9]")))] | max_by(.published_at).tag_name // empty')
if [ -n "$tag" ]; then
	git fetch --quiet --no-tags "$UPSTREAM" "refs/tags/$tag"
	(update_release "${tag#*-}" "$(git rev-parse 'FETCH_HEAD^{commit}')") || failed=y
fi
[ "$failed" = n ]
