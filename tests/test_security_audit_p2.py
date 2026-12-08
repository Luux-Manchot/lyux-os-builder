from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent


def test_p2_22_build_iso_does_not_echo_password_or_use_raw_sed():
    build_sh = (REPO_ROOT / "lyux-iso-builder" / "build-client-iso.sh").read_text(encoding="utf-8")
    assert 'echo "⚠️  Mot de passe admin temporaire' not in build_sh
    assert 'sed -i "s|@@LYUX_ADMIN_PASSWORD@@' not in build_sh
    assert "admin-bootstrap.secret" in build_sh

    verify_sh = (REPO_ROOT / "lyux-iso-builder" / "verify-client-iso.sh").read_text(encoding="utf-8")
    assert "BEGIN .*PRIVATE KEY" in verify_sh


def test_p2_23_iso_and_themes_verified_and_pinned():
    build_sh = (REPO_ROOT / "lyux-iso-builder" / "build-client-iso.sh").read_text(encoding="utf-8")
    assert "SHA256SUMS.sign" in build_sh
    assert "gpgv" in build_sh
    assert "THEME_PINS" in build_sh
    assert "git clone --depth 1" not in build_sh

    ps1 = (REPO_ROOT / "lyux-lab-vm" / "scripts" / "download-and-attach-iso.ps1").read_text(encoding="utf-8")
    assert "Get-FileHash" in ps1
    assert "SHA256SUMS" in ps1


def test_p2_24_sssd_uses_ldaps_and_disables_long_cache():
    sssd = (REPO_ROOT / "lyux-ansible" / "roles" / "lyux-base" / "templates" / "sssd.conf.j2").read_text(encoding="utf-8")
    assert "ldaps://" in sssd
    assert "ldap://" not in sssd
    assert "ldap_auth_disable_tls_never_use_in_production" not in sssd
    assert "ldap_tls_reqcert = demand" in sssd
    assert "cache_credentials = true" in sssd
    assert "account_cache_expiration = 0" in sssd

    all_yml = (REPO_ROOT / "lyux-ansible" / "inventory" / "group_vars" / "all.yml").read_text(encoding="utf-8")
    assert "ldaps://" in all_yml
    assert '"ldap://' not in all_yml


def test_p2_25_encryption_at_rest_enabled():
    part = (REPO_ROOT / "lyux-iso-builder" / "calamares" / "modules" / "partition.conf").read_text(encoding="utf-8")
    assert "enableLuksAutomatedPartitioning: true" in part

    preseed = (REPO_ROOT / "lyux-lab-vm" / "configs" / "vbox-preseed-kde-fr.cfg").read_text(encoding="utf-8")
    assert "d-i user-setup/encrypt-home boolean true" in preseed


def test_p2_26_pam_mount_hardened():
    pm = (REPO_ROOT / "lyux-ansible" / "roles" / "lyux-base" / "templates" / "pam_mount.conf.xml.j2").read_text(encoding="utf-8")
    assert "vers=3.0,sec=ntlmssp,sign,seal" in pm
    for forbidden in ("allow_root", "allow_other", "loop", "encryption"):
        assert forbidden not in pm


def test_p2_27_no_nopasswd_all_in_setup_sudo():
    sudo_lines = [
        l for l in (REPO_ROOT / "lyux-iso-builder" / "setup-sudo.sh").read_text(encoding="utf-8").splitlines()
        if l.strip() and not l.strip().startswith("#")
    ]
    assert not any("NOPASSWD: ALL" in l for l in sudo_lines)


def test_p2_28_vm_artifacts_ignored_in_gitignore():
    gi = (REPO_ROOT / ".gitignore").read_text(encoding="utf-8")
    for pattern in ("VM/", "*.vdi", "*.sav", "Unattended-*-preseed.cfg"):
        assert pattern in gi


def test_p2_29_vagrant_loopback_and_no_777_shares():
    vf = (REPO_ROOT / "lyux-lab-vm" / "Vagrantfile").read_text(encoding="utf-8")
    assert 'host_ip: "127.0.0.1"' in vf

    prov = (REPO_ROOT / "lyux-lab-vm" / "scripts" / "provision-server.sh").read_text(encoding="utf-8")
    assert "chmod 777" not in prov
    assert "chmod 0770" in prov


def test_p2_30_preseeds_harden_root_passwords_and_groups():
    for fname in ("debian_preseed_auto.cfg", "debian_server_preseed_auto.cfg"):
        txt = (REPO_ROOT / "lyux-lab-vm" / "configs" / fname).read_text(encoding="utf-8")
        assert "d-i passwd/root-login boolean false" in txt
        assert "d-i user-setup/allow-password-weak boolean false" in txt
        assert "sudo admin" not in txt

    vbox = (REPO_ROOT / "lyux-lab-vm" / "configs" / "vbox-preseed-kde-fr.cfg").read_text(encoding="utf-8")
    assert "d-i passwd/root-login boolean false" in vbox
    assert "d-i user-setup/allow-password-weak boolean false" in vbox


def test_p3_31_no_silent_security_failures_in_calamares_and_ansible():
    post = (REPO_ROOT / "lyux-iso-builder" / "calamares" / "modules" / "shellprocess-postinstall.conf").read_text(encoding="utf-8")
    assert "install-desktop-profile.sh || true" not in post

    kiosk = (REPO_ROOT / "lyux-ansible" / "roles" / "lyux-kiosk" / "tasks" / "main.yml").read_text(encoding="utf-8")
    assert "ignore_errors" not in kiosk

    prof = (REPO_ROOT / "lyux-ansible" / "roles" / "lyux-profile-prof" / "tasks" / "main.yml").read_text(encoding="utf-8")
    assert "ignore_errors" not in prof

    veyon_sh = (REPO_ROOT / "lyux-ansible" / "configs" / "veyon" / "setup-veyon-keys.sh").read_text(encoding="utf-8")
    assert "systemctl restart veyon || true" not in veyon_sh


def test_p3_32_ansible_inventory_has_unique_hosts_and_ips():
    import yaml

    hosts_data = yaml.safe_load((REPO_ROOT / "lyux-ansible" / "inventory" / "hosts.yml").read_text(encoding="utf-8"))
    seen_hosts = set()
    seen_ips = set()

    def _walk(node):
        if not isinstance(node, dict):
            return
        if "hosts" in node and isinstance(node["hosts"], dict):
            for hname, hvars in node["hosts"].items():
                assert hname not in seen_hosts, f"Doublon hostname: {hname}"
                seen_hosts.add(hname)
                if isinstance(hvars, dict) and hvars.get("ansible_host"):
                    ip = hvars["ansible_host"]
                    assert ip not in seen_ips, f"Doublon IP: {ip}"
                    seen_ips.add(ip)
        if "children" in node and isinstance(node["children"], dict):
            for child in node["children"].values():
                _walk(child)

    _walk(hosts_data.get("all", {}))


def test_p3_33_sddm_and_lockscreen_disable_password_reveal_and_debug_log():
    sddm_qml = (REPO_ROOT / "lyux-desktop-profile" / "sddm" / "lyux-sddm" / "Login.qml").read_text(encoding="utf-8")
    assert "property bool hidePasswordRevealIcon: true" in sddm_qml
    assert "DEBUG_SDDM" not in sddm_qml
    assert "Ctrl+H" not in sddm_qml

    lock_qml = (REPO_ROOT / "lyux-desktop-profile" / "lockscreen" / "MainBlock.qml").read_text(encoding="utf-8")
    assert "showPassword" not in lock_qml
