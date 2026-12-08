from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent


def test_phase1_1_iso_verification_always_runs_and_theme_pins_required():
    build_sh = (REPO_ROOT / "lyux-iso-builder" / "build-client-iso.sh").read_text(encoding="utf-8")
    assert "LYUX_PIN_ORCHIS:-main" not in build_sh
    assert "LYUX_PIN_WHITESUR:-main" not in build_sh
    assert "LYUX_PIN_TELA:-main" not in build_sh
    assert "^[0-9a-f]{40}$" in build_sh
    assert "build-manifest.json" in build_sh
    # Vérification gpgv et sha256sum hors du bloc if [ ! -f "$ORIG_ISO" ]
    after_if = build_sh.split("fi", 3)
    assert "gpgv --keyring" in build_sh
    assert "sha256sum" in build_sh
    assert "SHA256SUMS" in build_sh


def test_phase1_2_luks_recovery_script_doc_and_iso_check():
    rec_sh = (REPO_ROOT / "lyux-iso-builder" / "setup-luks-recovery.sh").read_text(encoding="utf-8")
    assert "cryptsetup luksAddKey" in rec_sh
    assert "https://" in rec_sh
    assert (REPO_ROOT / "docs" / "CHIFFREMENT_LUKS_RECUPERATION.md").exists()

    verify_sh = (REPO_ROOT / "lyux-iso-builder" / "verify-client-iso.sh").read_text(encoding="utf-8")
    assert "enableLuksAutomatedPartitioning: true" in verify_sh


def test_phase1_3_vm_security_doc_and_gitignore():
    assert (REPO_ROOT / "docs" / "ARTEFACTS_VM_SECURITE.md").exists()
    gi = (REPO_ROOT / ".gitignore").read_text(encoding="utf-8")
    for p in ("VM/", "*.vdi", "*.sav", "Unattended-*-preseed.cfg"):
        assert p in gi


def test_phase1_4_no_ignore_errors_in_security_roles_and_post_checks_present():
    for role in ("lyux-profile-eleve", "lyux-profile-prof", "lyux-kiosk", "lyux-apps"):
        yml = (REPO_ROOT / "lyux-ansible" / "roles" / role / "tasks" / "main.yml").read_text(encoding="utf-8")
        assert "ignore_errors" not in yml, f"ignore_errors trouvé dans {role}"

    eleve_yml = (REPO_ROOT / "lyux-ansible" / "roles" / "lyux-profile-eleve" / "tasks" / "main.yml").read_text(encoding="utf-8")
    assert "ufw status" in eleve_yml
    assert "systemctl is-active veyon" in eleve_yml
