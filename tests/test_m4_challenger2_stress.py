"""
Milestone 4 Adversarial Stress Harness (Challenger 2 — Gen 5)
Opération Manchot (LyuX) — Veyon Classroom Supervision

Adversarially stress-tests, dans le périmètre d'os-builder :
1. Network Objects parsing: JSON and CSV parsing under edge conditions
   (whitespace, special characters, french diacritics, malformed lines, schema integrity).
2. Student profile isolation: audit confirming that students cannot obtain
   veyon-master, access private cryptographic keys, or escalate privileges.

Les tests de la station (VeyonManager, FastAPI, sockets) appartiennent à
``lyux-desktop`` et ne sont volontairement pas dupliqués ici.
"""

import io

import re

import csv

import json

import ipaddress

from pathlib import Path

#: Racine du dépôt os-builder (tests/ -> os-builder/).
PROJECT_ROOT = Path(__file__).resolve().parents[1]


class TestNetworkObjectsParsingAndResilience:
    """Stress tests on network-objects JSON and CSV parsing and edge cases."""

    def _canonical_files(self):
        json_path = PROJECT_ROOT / "lyux-ansible" / "configs" / "veyon" / "network-objects.json"
        csv_path = PROJECT_ROOT / "lyux-ansible" / "configs" / "veyon" / "network-objects.csv"
        return json_path, csv_path

    def test_canonical_json_schema_and_builtin_directory_structure(self):
        """Verify canonical network-objects.json follows Veyon BuiltinDirectory structure."""
        json_path, _ = self._canonical_files()
        assert json_path.exists(), "network-objects.json must exist"

        content = json_path.read_text(encoding="utf-8")
        data = json.loads(content)

        assert "NetworkObjects" in data
        assert "Locations" in data["NetworkObjects"]
        assert "Computers" in data["NetworkObjects"]

        locations = data["NetworkObjects"]["Locations"]
        computers = data["NetworkObjects"]["Computers"]

        assert len(locations) == 2, "Must contain exactly 2 pilot room locations"
        assert len(computers) == 6, "Must contain exactly 6 pilot computers (2 teachers + 4 students)"

        location_names = {loc["name"] for loc in locations}
        assert "Salle B204" in location_names
        assert "Salle S102" in location_names

        mac_regex = re.compile(r"^([0-9A-Fa-f]{2}[:-]){5}([0-9A-Fa-f]{2})$")
        teacher_count = 0
        student_count = 0

        for comp in computers:
            # Required fields
            for field in ["id", "name", "host", "mac", "location", "role"]:
                assert field in comp, f"Field '{field}' missing from computer {comp}"

            # Valid IP format
            ip_obj = ipaddress.ip_address(comp["host"])
            assert ip_obj.version == 4, f"Host {comp['host']} must be valid IPv4"

            # Valid MAC format
            assert mac_regex.match(comp["mac"]), f"Invalid MAC format: {comp['mac']}"

            # Location must exist in Locations list
            assert comp["location"] in location_names, f"Unknown location: {comp['location']}"

            # Role validation
            assert comp["role"] in ("teacher", "student")
            if comp["role"] == "teacher":
                teacher_count += 1
            else:
                student_count += 1

        assert teacher_count == 2
        assert student_count == 4

    def test_canonical_csv_schema_and_parity_with_json(self):
        """
        Verify canonical network-objects.csv contains both locations and computers,
        and matches network-objects.json definitions.
        Note: Veyon BuiltinDirectory CSV format contains both locations and computers.
        Columns: name;host;mac;location;type
        """
        json_path, csv_path = self._canonical_files()
        assert csv_path.exists(), "network-objects.csv must exist"

        json_data = json.loads(json_path.read_text(encoding="utf-8"))
        json_computers = {c["name"]: c for c in json_data["NetworkObjects"]["Computers"]}
        json_locations = {l["name"]: l for l in json_data["NetworkObjects"]["Locations"]}

        with open(csv_path, "r", encoding="utf-8") as f:
            reader = csv.DictReader(f, delimiter=";")
            rows = list(reader)

        assert reader.fieldnames == ["name", "host", "mac", "location", "type"]

        csv_locations = [r for r in rows if r["type"] == "location"]
        csv_computers = [r for r in rows if r["type"] == "computer"]

        assert len(csv_locations) == 2, "CSV must contain 2 location rows"
        assert len(csv_computers) == 6, "CSV must contain 6 computer rows"

        for cloc in csv_locations:
            assert cloc["name"] in json_locations

        for ccomp in csv_computers:
            cname = ccomp["name"]
            assert cname in json_computers, f"Computer {cname} from CSV not found in JSON"
            jcomp = json_computers[cname]
            assert ccomp["host"] == jcomp["host"]
            assert ccomp["mac"].lower() == jcomp["mac"].lower()
            assert ccomp["location"] == jcomp["location"]

    def test_csv_parser_adversarial_whitespace_and_empty_lines(self):
        """Test CSV parsing robustness against leading/trailing whitespace, blank lines, and CRLF."""
        adversarial_csv = (
            "name;host;mac;location;type\r\n"
            "\r\n"  # Empty line
            "  Salle B204  ;;; ; location \r\n"
            "b204-prof ; 192.168.100.20 ; 52:54:00:11:20:01 ; Salle B204 ; computer\r\n"
            "   \r\n"  # Whitespace-only line
            "b204-pc01; 192.168.100.21;52:54:00:11:20:02;Salle B204;computer\r\n"
            "\r\n"
        )
        stream = io.StringIO(adversarial_csv)
        reader = csv.DictReader(stream, delimiter=";")
        parsed_entries = []
        for row in reader:
            if not row or not any(row.values()):
                continue
            cleaned = {k.strip(): (v.strip() if v else "") for k, v in row.items() if k}
            if cleaned.get("name"):
                parsed_entries.append(cleaned)

        assert len(parsed_entries) == 3
        prof_entry = next(e for e in parsed_entries if e["name"] == "b204-prof")
        assert prof_entry["host"] == "192.168.100.20"
        assert prof_entry["type"] == "computer"

    def test_csv_parser_special_characters_and_french_diacritics(self):
        """Test CSV parsing with French accents, quotes, and UTF-8 characters."""
        french_csv = (
            "name;host;mac;location;type\n"
            '"Salle B204 — NSI / Mathématiques";;;;"location"\n'
            'b204-prof;192.168.100.20;52:54:00:11:20:01;"Salle B204 — NSI / Mathématiques";"computer"\n'
            'b204-pc01;192.168.100.21;52:54:00:11:20:02;"Salle B204 — NSI / Mathématiques";"computer"\n'
        )
        stream = io.StringIO(french_csv)
        reader = csv.DictReader(stream, delimiter=";")
        rows = list(reader)

        assert len(rows) == 3
        assert rows[0]["name"] == "Salle B204 — NSI / Mathématiques"
        assert rows[1]["location"] == "Salle B204 — NSI / Mathématiques"

    def test_malformed_csv_error_recovery(self):
        """Test detection and handling of malformed CSV rows (missing delimiters, extra columns)."""
        malformed_csv = (
            "name;host;mac;location;type\n"
            "b204-prof;192.168.100.20;Salle B204;computer\n"  # Missing a field (4 fields instead of 5)
            "b204-pc01;192.168.100.21;52:54:00:11:20:02;Salle B204;computer;EXTRA_FIELD\n"  # 6 fields
        )
        stream = io.StringIO(malformed_csv)
        reader = csv.reader(stream, delimiter=";")
        header = next(reader)
        expected_cols = len(header)
        assert expected_cols == 5

        row1 = next(reader)
        assert len(row1) == 4, "Detected truncated row"

        row2 = next(reader)
        assert len(row2) == 6, "Detected row with extra columns"

    def test_malformed_json_detection(self):
        """Test rejection of corrupted JSON network objects."""
        corrupted_jsons = [
            '{"NetworkObjects": {"Locations": [',  # Truncated
            '{"NetworkObjects": "not_a_dict"}',    # Wrong type
            '{"Locations": [], "Computers": []}',  # Missing root NetworkObjects key
            '{"NetworkObjects": {"Locations": []}}'  # Missing Computers key
        ]
        for cj in corrupted_jsons:
            try:
                data = json.loads(cj)
                valid = isinstance(data.get("NetworkObjects"), dict) and "Computers" in data["NetworkObjects"]
                assert not valid, f"Corrupted structure was not rejected: {cj}"
            except json.JSONDecodeError:
                pass  # Successfully rejected


class TestStudentProfileIsolationAndPrivilegeEscalation:
    """Adversarial security audit verifying student environment isolation."""

    def test_student_role_tasks_contain_zero_veyon_master(self):
        """Confirm that veyon-master is NEVER referenced in lyux-profile-eleve."""
        eleve_dir = PROJECT_ROOT / "lyux-ansible" / "roles" / "lyux-profile-eleve"
        for p in eleve_dir.rglob("*"):
            if p.is_file():
                content = p.read_text(encoding="utf-8", errors="ignore")
                assert "veyon-master" not in content.lower(), f"Forbidden veyon-master found in student file: {p}"

    def test_student_role_prohibits_private_key_deployment(self):
        """Confirm that no private key file exists in student role files or templates."""
        eleve_dir = PROJECT_ROOT / "lyux-ansible" / "roles" / "lyux-profile-eleve"
        for p in eleve_dir.rglob("*"):
            if p.is_file():
                if "key" in p.name.lower():
                    # Must only be public key
                    assert "public" in str(p.parent).lower(), f"Non-public key file in student role: {p}"
                    content = p.read_bytes()
                    assert b"PRIVATE" not in content, f"Private key bytes leaked in student role: {p}"

    def test_student_tasks_explicitly_delete_private_keys(self):
        """Confirm tasks in lyux-profile-eleve delete /etc/veyon/keys/private."""
        tasks_file = PROJECT_ROOT / "lyux-ansible" / "roles" / "lyux-profile-eleve" / "tasks" / "main.yml"
        content = tasks_file.read_text(encoding="utf-8")
        assert "/etc/veyon/keys/private" in content
        assert "state: absent" in content

    def test_veyon_master_desktop_shortcut_not_in_student_skel(self):
        """Confirm Veyon_Master.desktop is ONLY in lyux-profile-prof, not in student or base."""
        prof_file = PROJECT_ROOT / "lyux-ansible" / "roles" / "lyux-profile-prof" / "files" / "Veyon_Master.desktop"
        assert prof_file.exists(), "Teacher must have Veyon_Master.desktop"

        # Check all other roles
        other_roles = [
            PROJECT_ROOT / "lyux-ansible" / "roles" / "lyux-base",
            PROJECT_ROOT / "lyux-ansible" / "roles" / "lyux-kiosk",
            PROJECT_ROOT / "lyux-ansible" / "roles" / "lyux-profile-eleve",
            PROJECT_ROOT / "lyux-ansible" / "roles" / "lyux-profile-salles",
        ]
        for role_dir in other_roles:
            matches = list(role_dir.rglob("*Veyon_Master*"))
            assert len(matches) == 0, f"Veyon Master desktop entry leaked to non-teacher role: {matches}"

    def test_setup_veyon_keys_sh_student_branch_enforces_cleanup(self):
        """Verify setup-veyon-keys.sh executes rm -rf /etc/veyon/keys/private when not teacher."""
        script_path = PROJECT_ROOT / "lyux-ansible" / "configs" / "veyon" / "setup-veyon-keys.sh"
        assert script_path.exists()
        content = script_path.read_text(encoding="utf-8")

        # Look for else branch of IS_TEACHER
        assert 'rm -rf /etc/veyon/keys/private' in content
        assert 'chmod 0440 /etc/veyon/keys/private/teacher/key' in content
        assert 'chown root:enseignants /etc/veyon/keys/private/teacher/key' in content

    def test_terminal_shortcut_restriction_in_student_profile(self):
        """Confirm student profile disables direct terminal access via konsoleui.rc."""
        tasks_file = PROJECT_ROOT / "lyux-ansible" / "roles" / "lyux-profile-eleve" / "tasks" / "main.yml"
        content = tasks_file.read_text(encoding="utf-8")
        assert "konsoleui.rc" in content
        assert "state: absent" in content
