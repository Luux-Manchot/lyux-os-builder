import configparser
import subprocess
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent


def test_phase0_2_no_private_key_in_repo_and_iso_check_enabled():
    res = subprocess.run(
        ["git", "-C", str(REPO_ROOT), "grep", "-n", "-E", r"BEGIN .*PRIVATE KEY"],
        capture_output=True,
        text=True,
    )
    # Exclure les tests unitaires qui testent la détection
    hits = [
        line for line in res.stdout.splitlines()
        if line.strip() and not line.startswith("tests/") and not line.startswith("lyux-iso-builder/verify-client-iso.sh")
    ]
    assert hits == [], f"Clé privée trouvée dans HEAD : {hits}"

    verify_sh = (REPO_ROOT / "lyux-iso-builder" / "verify-client-iso.sh").read_text(encoding="utf-8")
    assert "BEGIN .*PRIVATE KEY" in verify_sh
    assert "/lyux-payload" in verify_sh
    assert (REPO_ROOT / "docs" / "ROTATION_VEYON.md").exists()


def test_phase0_3_ansible_has_no_host_key_bypass_or_nopasswd():
    cfg_path = REPO_ROOT / "lyux-ansible" / "ansible.cfg"
    parser = configparser.ConfigParser()
    parser.read(cfg_path, encoding="utf-8")
    assert parser.getboolean("defaults", "host_key_checking") is True
    assert parser.getboolean("privilege_escalation", "become_ask_pass") is True

    ignored_dirs = {"dist", "build", ".git", "__pycache__", ".pytest_cache"}
    binary_exts = {".png", ".jpg", ".svg", ".svgz", ".ico", ".iso", ".deb", ".squashfs", ".gz", ".xz", ".tar", ".zip", ".bin"}
    for root_dir in (REPO_ROOT / "lyux-ansible", REPO_ROOT / "lyux-iso-builder"):
        for path in root_dir.rglob("*"):
            if any(part in ignored_dirs for part in path.parts):
                continue
            if not path.is_file() or path.suffix.lower() in binary_exts:
                continue
            txt = path.read_text(encoding="utf-8", errors="ignore")
            for idx, line in enumerate(txt.splitlines(), 1):
                stripped = line.strip()
                if not stripped or stripped.startswith("#"):
                    continue
                assert "StrictHostKeyChecking=no" not in stripped, f"{path}:{idx}"
                assert "UserKnownHostsFile=/dev/null" not in stripped, f"{path}:{idx}"
                assert "NOPASSWD: ALL" not in stripped, f"{path}:{idx}"
                assert "host_key_checking = False" not in stripped, f"{path}:{idx}"
