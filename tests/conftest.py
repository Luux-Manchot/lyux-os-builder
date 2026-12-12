"""Fixtures partagées des tests de ``os-builder``.

Les tests sont autonomes : ils ne lisent que ce dépôt (+ les specs ``.github``
partagées). Aucun import de ``lyux-server`` ou ``lyux-desktop`` : la règle du
projet est « un dépôt n'importe que ``lyux-contracts`` et ses propres fichiers ».
"""

import os
from pathlib import Path

import pytest
import yaml

#: Racine du dépôt os-builder (``tests/`` -> ``os-builder/``).
OS_BUILDER_ROOT = Path(__file__).resolve().parents[1]

ANSIBLE_DIR = OS_BUILDER_ROOT / "lyux-ansible"
ISO_BUILDER_DIR = OS_BUILDER_ROOT / "lyux-iso-builder"
LAB_VM_DIR = OS_BUILDER_ROOT / "lyux-lab-vm"
TESTS_DIR = OS_BUILDER_ROOT / "tests"

#: Specs partagées (PROJECT.md, TEST_INFRA.md...). Elles vivent dans le dépôt
#: ``.github``, check-outé à côté d'os-builder en CI. Surchargeable via
#: ``LYUX_DOCS_DIR`` ; les tests qui en dépendent échouent clairement si absent.
DOCS_DIR = Path(
    os.environ.get("LYUX_DOCS_DIR", OS_BUILDER_ROOT.parent / ".github" / "docs")
)

EXPECTED_PORTS = {
    "cockpit": {"port": 9090, "protocol": "tcp", "transport": "https", "scope": "admin"},
    "api": {"port": 8000, "protocol": "tcp", "transport": "http", "scope": "all"},
    "lam": {"port": 8082, "protocol": "tcp", "transport": "http", "scope": "admin_staff"},
    "glpi": {"port": 8085, "protocol": "tcp", "transport": "http", "scope": "all"},
    "uptime_kuma": {"port": 3001, "protocol": "tcp", "transport": "http", "scope": "admin"},
    "ldap": {"port": 389, "protocol": "tcp", "transport": "ldap", "scope": "domain"},
    "ldaps": {"port": 636, "protocol": "tcp", "transport": "ldaps", "scope": "domain"},
    "kerberos": {"port": 88, "protocol": "tcp_udp", "transport": "krb5", "scope": "domain"},
    "cifs": {"port": 445, "protocol": "tcp", "transport": "smb", "scope": "domain"},
    "veyon_service": {"port": 11100, "protocol": "tcp", "transport": "veyon", "scope": "classroom"},
    "veyon_feature": {"port": 11200, "protocol": "tcp", "transport": "veyon", "scope": "classroom"},
    "veyon_demo": {"port": 11400, "protocol": "tcp", "transport": "veyon", "scope": "classroom"},
    "apt_cache": {"port": 3142, "protocol": "tcp", "transport": "http", "scope": "proxy"},
}


@pytest.fixture(scope="session")
def project_root() -> Path:
    return OS_BUILDER_ROOT


@pytest.fixture(scope="session")
def ansible_inventory_data() -> dict:
    inv_path = ANSIBLE_DIR / "inventory" / "hosts.yml"
    assert inv_path.exists(), f"Inventaire Ansible introuvable : {inv_path}"
    with open(inv_path, "r", encoding="utf-8") as f:
        return yaml.safe_load(f)


@pytest.fixture(scope="session")
def expected_ports():
    return EXPECTED_PORTS


@pytest.fixture(scope="session")
def pam_mount_xml_path():
    p = ANSIBLE_DIR / "roles" / "lyux-base" / "templates" / "pam_mount.conf.xml.j2"
    assert p.exists(), f"Fichier pam_mount introuvable : {p}"
    return p


@pytest.fixture(scope="session")
def sssd_conf_path():
    p = ANSIBLE_DIR / "roles" / "lyux-base" / "templates" / "sssd.conf.j2"
    assert p.exists(), f"Fichier sssd.conf introuvable : {p}"
    return p


@pytest.fixture(scope="session")
def preseed_iso_path():
    p = ISO_BUILDER_DIR / "preseed" / "preseed.cfg"
    assert p.exists(), f"Fichier preseed.cfg introuvable : {p}"
    return p


@pytest.fixture(scope="session")
def preseed_vbox_path():
    p = LAB_VM_DIR / "configs" / "vbox-preseed-kde-fr.cfg"
    assert p.exists(), f"Fichier vbox preseed introuvable : {p}"
    return p


@pytest.fixture(scope="session")
def paths():
    return {
        "root": OS_BUILDER_ROOT,
        "docs": DOCS_DIR,
        "tests_dir": TESTS_DIR,
        "ansible": ANSIBLE_DIR,
        "iso_builder": ISO_BUILDER_DIR,
        "lab_vm": LAB_VM_DIR,
    }
