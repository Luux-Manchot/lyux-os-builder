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
    assert "passwd/user-password-crypted password !" in preseed or "@@LYUX_SERVER_ADMIN_PASSWORD@@" in preseed
    assert "lyux-issue.service" in preseed
    assert "lyux-server-firstboot.service" in preseed

    # Le build exclut les données JSON de développement
    assert "admin_state.json" in build_script
    assert "users_state.json" in build_script
    assert "grub.cfg" in build_script
    assert "isolinux.cfg" in build_script

    # La bannière IP affiche les accès directs et tourne avant getty@tty1
    assert "/etc/issue" in issue_script
    assert ":8087" in issue_script
    assert ":8000" in issue_script
    assert "Before=getty@tty1.service" in issue_unit

    # Le premier démarrage active le mode vierge
    assert "LYUX_FRESH_INSTALL=true" in firstboot_script
    assert "docker.service" in firstboot_unit

    # L'ISO serveur doit embarquer Samba-AD : le firstboot utilise --no-apt,
    # donc les paquets doivent venir du preseed (sinon AD silencieusement absent).
    for paquet in ("samba", "samba-ad-dc", "samba-common-bin", "winbind",
                   "krb5-user", "smbclient"):
        assert paquet in preseed, f"paquet Samba-AD absent du preseed : {paquet}"
    assert "krb5-config/default_realm" in preseed

    # Filet de sécurité : le firstboot installe les paquets manquants et
    # échoue clairement si samba-tool reste absent.
    assert "samba-ad-dc" in firstboot_script
    assert "apt-get install" in firstboot_script
    assert "command -v samba-tool" in firstboot_script
