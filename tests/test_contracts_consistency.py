"""Cohérence entre os-builder et les contrats partagés ``lyux-contracts``.

Ces tests garantissent qu'os-builder ne redéfinit pas en silence des valeurs
qui appartiennent à la source unique de vérité (version Debian, plan réseau,
rôles). Ils sont ignorés si ``lyux-contracts`` n'est pas installé.
"""

from pathlib import Path

import pytest

lyux_contracts = pytest.importorskip(
    "lyux_contracts",
    reason="lyux-contracts non installé (pip install ./lyux-contracts)",
)

#: Racine du dépôt os-builder (tests/ -> os-builder/).
OS_BUILDER = Path(__file__).resolve().parents[1]
ISO_BUILDER = OS_BUILDER / "lyux-iso-builder"
LAB_VM = OS_BUILDER / "lyux-lab-vm"


def test_debian_iso_version_matches_contracts():
    build = (ISO_BUILDER / "build-client-iso.sh").read_text(encoding="utf-8")
    assert lyux_contracts.DEBIAN_ISO_VERSION in build, (
        "La version Debian du builder diverge de lyux-contracts "
        f"({lyux_contracts.DEBIAN_ISO_VERSION})."
    )


def test_lab_server_matches_contracts():
    vagrant = (LAB_VM / "Vagrantfile").read_text(encoding="utf-8")
    assert lyux_contracts.LAB_SERVER in vagrant


def test_profile_roles_named_consistently():
    roles = OS_BUILDER / "lyux-ansible" / "roles"
    assert (roles / "lyux-profile-eleve").is_dir()
    assert (roles / "lyux-profile-prof").is_dir()
    # « prof » est un alias de « enseignant » dans les contrats.
    assert lyux_contracts.ROLE_ALIASES["prof"] == "enseignant"
    assert "eleve" in lyux_contracts.SYSTEM_ROLE_IDS
