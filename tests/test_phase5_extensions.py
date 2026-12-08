from pathlib import Path
import yaml

ROOT = Path(__file__).resolve().parents[2]
OS_BUILDER = ROOT / "os-builder"
COMPOSE_FILE = ROOT / "lyux-server" / "lyux-server-infra" / "docker-compose.yml"


def test_glpi_agent_role_and_live_build_present():
    assert (OS_BUILDER / "lyux-ansible" / "roles" / "glpi-agent" / "tasks" / "main.yml").exists()
    assert (OS_BUILDER / "lyux-ansible" / "roles" / "glpi-agent" / "templates" / "agent.cfg.j2").exists()
    assert (OS_BUILDER / "lyux-iso-builder" / "live-build" / "auto" / "config").exists()
    assert (OS_BUILDER / "lyux-iso-builder" / "live-build" / "config" / "package-lists" / "lyux.list.chroot").exists()
    assert (OS_BUILDER / "lyux-iso-builder" / "live-build" / "build-live.sh").exists()
    kiosk_tpl = OS_BUILDER / "lyux-ansible" / "roles" / "lyux-kiosk" / "templates"
    assert (kiosk_tpl / "99-lyux-theme.conf.j2").exists()
    assert (kiosk_tpl / "lockscreen.json.j2").exists()
    assert (kiosk_tpl / "kscreenlockerrc.j2").exists()


def test_keycloak_optional_sso_profile_and_lam_present():
    data = yaml.safe_load(COMPOSE_FILE.read_text(encoding="utf-8"))
    services = data.get("services", {})
    assert "ldap-account-manager" in services
    assert "glpi" in services
    assert "keycloak" in services
    assert services["keycloak"].get("profiles") == ["sso"]
