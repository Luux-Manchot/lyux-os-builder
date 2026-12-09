from pathlib import Path
import yaml

ROOT = Path(__file__).resolve().parents[2]
OS_BUILDER = ROOT / "os-builder"
COMPOSE_FILE = ROOT / "lyux-server" / "lyux-server-infra" / "docker-compose.yml"


def test_glpi_agent_role_and_kiosk_templates_present():
    assert (OS_BUILDER / "lyux-ansible" / "roles" / "glpi-agent" / "tasks" / "main.yml").exists()
    assert (OS_BUILDER / "lyux-ansible" / "roles" / "glpi-agent" / "templates" / "agent.cfg.j2").exists()
    kiosk_tpl = OS_BUILDER / "lyux-ansible" / "roles" / "lyux-kiosk" / "templates"
    assert (kiosk_tpl / "99-lyux-theme.conf.j2").exists()
    assert (kiosk_tpl / "lockscreen.json.j2").exists()
    assert (kiosk_tpl / "kscreenlockerrc.j2").exists()


def test_lam_present_and_keycloak_removed():
    """LAM reste l'éditeur de Samba AD ; Keycloak a été retiré du circuit.

    Samba AD est la source unique des identifiants : aucun second IdP ne doit
    réapparaître dans la pile.
    """
    data = yaml.safe_load(COMPOSE_FILE.read_text(encoding="utf-8"))
    services = data.get("services", {})
    assert "ldap-account-manager" in services
    assert "glpi" in services
    assert "keycloak" not in services, (
        "Keycloak ne doit pas réapparaître : Samba AD est la source unique des comptes."
    )
