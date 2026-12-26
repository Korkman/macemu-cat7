# macemu-cat7 for macemu-cat7-appimage

This repository contains the source for the AppImages of [macemu-cat7-appimage](https://github.com/Korkman/macemu-cat7-appimage). It follows [cat7/macemu-cat7](https://github.com/cat7/macemu-cat7), an experimental version of [kanjitalk755/macemu](https://github.com/kanjitalk755/macemu) by cat7.

| Branch | Contents |
|---|---|
| `usb-passthrough` | Copy of cat7's development branch. Do not commit here. |
| `appimage` | `usb-passthrough` with the branches in [branches.txt](branches.txt) merged. Generated, do not commit here. |
| `appimage-release` | The newest release of cat7 with the changes of the same branches. Generated, do not commit here. |
| `sync` | This file and the workflow which updates `usb-passthrough`, `appimage` and `appimage-release`. |
| `phantom-keys`, `jit-preserve-r15`, `lowmem-redirect` | The same changes as in [Korkman/macemu](https://github.com/Korkman/macemu), based on `usb-passthrough`. |
| `own-settings` | Settings files which are separate from the regular emulators. |

The workflow runs daily, after a push to `sync`, and when started by hand on the Actions page. It only updates a branch if its source changed, and tags each version as `appimage-<date>-<commit>` or `appimage-release-<date of the release>-<commit>`.

## Changing something

- **Change a branch:** commit to it, push it and start the workflow.
- **Take over a change from Korkman/macemu:** cherry-pick its commits. Merging the branch would also add newer commits of kanjitalk755/macemu, which conflict with cat7's.
- **Add or remove a branch:** edit [branches.txt](branches.txt).
- **A branch does not merge:** the workflow fails and names the branch, and `appimage` or `appimage-release` stays as it was. Merge `usb-passthrough` into the branch or rebase it, resolve the conflict and push it.

To test locally without pushing, check out `sync` and run `DRY_RUN=y ./sync.sh`.

GitHub turns off scheduled workflows in public repositories after 60 days without activity. They can be turned on again on the Actions page.
