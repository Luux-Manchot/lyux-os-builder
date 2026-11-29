from pathlib import Path

OS_BUILDER_ROOT = Path(__file__).resolve().parent.parent
ISO_BUILDER_DIR = OS_BUILDER_ROOT / "lyux-iso-builder"


def test_server_iso_builder_files_and_contracts():
    build_script = (ISO_BUILDER_DIR / "build-server-iso.sh").read_text(encoding="utf-8")
    preseed = (ISO_BUILDER_DIR / "preseed" / "server-preseed.cfg").read_text(encoding="utf-8")
    issue_script = (ISO_BUILDER_DIR / "server-scripts" / "lyux-update-issue.sh").read_text(encoding="utf-8")
    firstboot_script = (ISO_BUILDER_DIR / "server-scripts" / "lyux-server-firstboot.sh").read_text(encoding="utf-8")
    issue_unit = (ISO_BUILDER_DIR / "server-scripts" / "lyux-issue.service").read_text(encoding="utf-8")
    firstboot_unit = (ISO_BUILDER_DIR / "server-scripts" / "lyux-server-firstboot.service").read_text(encoding="utf-8")

    # Pas de placeholders VirtualBox dans l'ISO serveur générique
    assert "@@VBOX_" not in preseed
    assert "@@LYUX_SERVER_ADMIN_PASSWORD@@" in preseed
    assert "lyux-issue.service" in preseed
    assert "lyux-server-firstboot.service" in preseed

    # Le build exclut les données JSON de développement
    assert "admin_state.json" in build_script
    assert "users_state.json" in build_script
    assert "LYUX_SERVER_ADMIN_PASSWORD" in build_script
    assert "grub.cfg" in build_script
    assert "isolinux.cfg" in build_script

    # La bannière IP affiche les accès directs et tourne avant getty@tty1
    assert "/etc/issue" in issue_script
    assert ":8087" in issue_script
    assert ":9090" in issue_script
    assert "Before=getty@tty1.service" in issue_unit

    # Le premier démarrage active le mode vierge
    assert "LYUX_FRESH_INSTALL=true" in firstboot_script
    assert "Requires=docker.service" in firstboot_unit
