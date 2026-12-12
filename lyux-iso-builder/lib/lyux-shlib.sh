#!/usr/bin/env bash
# Fonctions communes des scripts ISO / firstboot / verify LyuX.
# Usage : # shellcheck source=lib/lyux-shlib.sh
#         source "$(dirname "${BASH_SOURCE[0]}")/lib/lyux-shlib.sh"
# shellcheck shell=bash

lyux_die() {
    echo "ERREUR : $*" >&2
    exit 1
}

lyux_need_cmd() {
    local cmd="$1"
    command -v "${cmd}" >/dev/null 2>&1 || lyux_die "commande absente : ${cmd}"
}

lyux_need_root() {
    if [[ "${EUID}" -ne 0 ]]; then
        lyux_die "root requis. Relancer : sudo $0 $*"
    fi
}

lyux_ok() {
    echo "OK — $*"
}

# Charge un fichier chmod 600 (ou 400). Aucun mot de passe n'est affiché.
lyux_load_secrets() {
    local file="${LYUX_SECRETS_FILE:-/etc/lyux/secrets.env}"
    if [[ ! -f "${file}" ]]; then
        return 1
    fi
    local mode
    mode="$(stat -c '%a' "${file}" 2>/dev/null || stat -f '%OLp' "${file}")"
    if [[ "${mode}" != "600" && "${mode}" != "400" ]]; then
        lyux_die "secrets ${file} : mode ${mode} (attendu 600). chmod 600 ${file}"
    fi
    set -a
    # shellcheck disable=SC1090
    source "${file}"
    set +a
    return 0
}

lyux_ensure_secrets_file() {
    local file="${LYUX_SECRETS_FILE:-/etc/lyux/secrets.env}"
    mkdir -p "$(dirname "${file}")"
    if [[ ! -f "${file}" ]]; then
        umask 077
        touch "${file}"
        chmod 600 "${file}"
    fi
    local mode
    mode="$(stat -c '%a' "${file}")"
    if [[ "${mode}" != "600" && "${mode}" != "400" ]]; then
        chmod 600 "${file}"
    fi
    printf '%s\n' "${file}"
}

# Ajoute ou remplace VAR=value dans le fichier secrets (idempotent).
lyux_secrets_set() {
    local key="$1"
    local value="$2"
    local file
    file="$(lyux_ensure_secrets_file)"
    local tmp
    tmp="$(mktemp)"
    chmod 600 "${tmp}"
    if [[ -s "${file}" ]]; then
        grep -v "^${key}=" "${file}" > "${tmp}" || true
    fi
    printf '%s=%s\n' "${key}" "${value}" >> "${tmp}"
    mv "${tmp}" "${file}"
    chmod 600 "${file}"
}

lyux_check() {
    local name="$1"
    shift
    if "$@"; then
        lyux_ok "${name}"
        return 0
    fi
    lyux_die "${name}"
}

lyux_shadow_fields_ok() {
    local file="${1:-/etc/shadow}"
    awk -F: 'NF && $1 !~ /^#/ && NF != 9 { exit 1 }' "${file}"
}

lyux_count_fields() {
    awk -F: '{ print NF }'
}
