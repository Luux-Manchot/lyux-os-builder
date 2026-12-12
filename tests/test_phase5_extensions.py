from pathlib import Path

#: Racine du dépôt os-builder (tests/ -> os-builder/).
OS_BUILDER = Path(__file__).resolve().parents[1]
ISO_BUILDER = OS_BUILDER / "lyux-iso-builder"


def test_glpi_agent_role_and_kiosk_templates_present():
    assert (OS_BUILDER / "lyux-ansible" / "roles" / "glpi-agent" / "tasks" / "main.yml").exists()
    assert (OS_BUILDER / "lyux-ansible" / "roles" / "glpi-agent" / "templates" / "agent.cfg.j2").exists()
    kiosk_tpl = OS_BUILDER / "lyux-ansible" / "roles" / "lyux-kiosk" / "templates"
    assert (kiosk_tpl / "99-lyux-theme.conf.j2").exists()
    assert (kiosk_tpl / "lockscreen.json.j2").exists()
    assert (kiosk_tpl / "kscreenlockerrc.j2").exists()


def test_server_iso_does_not_ship_secondary_idp():
    """Samba AD est la source unique des identifiants.

    L'ISO serveur ne doit embarquer aucun second fournisseur d'identité
    (historiquement Keycloak). La garde vit ici, côté os-builder, puisque c'est
    lui qui compose l'image serveur.
    """
    forbidden = "keycloak"
    extensions = {".sh", ".cfg", ".yml", ".yaml", ".service", ".timer", ".json", ".j2"}
    hits = []
    for path in ISO_BUILDER.rglob("*"):
        if not path.is_file() or path.suffix not in extensions:
            continue
        if forbidden in path.read_text(encoding="utf-8", errors="ignore").lower():
            hits.append(str(path.relative_to(OS_BUILDER)))
    assert hits == [], f"Second IdP détecté dans l'ISO serveur : {hits}"
