#!/usr/bin/env bash

set -euo pipefail

usage() {
    printf 'Usage: %s [installation-directory [module ...]]\n' "${0##*/}"
    printf 'With no module names, update every Git checkout directly under modules/.\n'
}

if [[ "${1:-}" == -h || "${1:-}" == --help ]]; then
    usage
    exit 0
fi

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
installation=${1:-${script_dir%/*}}
if (( $# > 0 )); then
    shift
fi

if [[ ! -d "$installation/modules" ]]; then
    printf 'Modules directory not found in %s\n' "$installation" >&2
    exit 1
fi

update_module() {
    local path=$1 module=${1##*/} branch=vue-desktop remote_ref code

    if [[ ! -e "$path/.git" ]]; then
        printf '%s: Git checkout not found\n' "$module" >&2
        return 1
    fi

    local changes
    changes=$(git -C "$path" status --porcelain --untracked-files=normal) || return
    if [[ -n "$changes" ]]; then
        printf '%s: local changes present, skipped\n' "$module" >&2
        return 1
    fi

    if git -C "$path" ls-remote --exit-code --heads origin refs/heads/vue-desktop >/dev/null; then
        branch=vue-desktop
    else
        code=$?
        if (( code != 2 )); then
            printf '%s: could not check origin branches\n' "$module" >&2
            return "$code"
        fi
        branch=master
    fi

    remote_ref="refs/remotes/origin/$branch"
    git -C "$path" fetch --no-tags origin "+refs/heads/$branch:$remote_ref" || return

    if git -C "$path" show-ref --verify --quiet "refs/heads/$branch"; then
        if ! git -C "$path" merge-base --is-ancestor "refs/heads/$branch" "$remote_ref"; then
            printf '%s: local %s has commits absent from origin, skipped\n' "$module" "$branch" >&2
            return 1
        fi
        git -C "$path" switch "$branch" &&
            git -C "$path" merge --ff-only "$remote_ref" || return
    else
        git -C "$path" switch --create "$branch" --track "origin/$branch" || return
    fi

    printf '%s: updated from origin/%s\n' "$module" "$branch"
}

failed=0
if (( $# > 0 )); then
    for module in "$@"; do
        if [[ -z "$module" || "$module" == . || "$module" == .. || "$module" == */* || "$module" == *\\* ]]; then
            printf 'Invalid module name: %s\n' "$module" >&2
            failed=1
            continue
        fi
        update_module "$installation/modules/$module" || failed=1
    done
else
    for path in "$installation"/modules/*; do
        [[ -e "$path/.git" ]] || continue
        update_module "$path" || failed=1
    done
fi
exit "$failed"
