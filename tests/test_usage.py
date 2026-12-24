import datetime
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch


class UsageTest(unittest.TestCase):
    def setUp(self):
        sandbox = tempfile.TemporaryDirectory()
        self.addCleanup(sandbox.cleanup)
        self.root = Path(sandbox.name)
        path = Path(__file__).resolve().parents[1] / 'contents/scripts/usage.py'
        spec = importlib.util.spec_from_file_location('usage', path)
        self.reader = importlib.util.module_from_spec(spec)
        with patch.object(Path, 'home', return_value=self.root):
            spec.loader.exec_module(self.reader)

    def test_claude_windows_match_account(self):
        def write(owner):
            (self.root / '.claude.json').write_text(json.dumps({
                'oauthAccount': {'accountUuid': 'example'},
                'cachedUsageUtilization': {
                    'accountUuid': owner,
                    'fetchedAtMs': 1234000,
                    'utilization': {
                        'five_hour': {'utilization': 0, 'resets_at': '2030-01-01T00:00:00Z'},
                        'seven_day': {'utilization_precise': 37.5, 'resets_at': '2030-01-02T01:00:00+01:00'}
                    }
                }
            }))
        write('other')
        self.assertEqual(self.reader.claude_data({})['rows'], [])
        write('example')
        rows = self.reader.claude_data({})['rows']
        self.assertEqual([r['left'] for r in rows], [100, 62.5])
        self.assertEqual(rows[1]['reset'] - rows[0]['reset'], 86400)

    def test_cli_discovery(self):
        with patch.object(self.reader.shutil, 'which', return_value='/opt/homebrew/bin/codex'):
            self.assertEqual(self.reader.cli('codex'), '/opt/homebrew/bin/codex')
        with patch.object(self.reader.shutil, 'which', return_value=None):
            self.assertEqual(self.reader.cli('claude'), str(self.root/'.local/bin/claude'))

    def test_month_end(self):
        dt = datetime.datetime.fromisoformat
        self.assertEqual(self.reader.estimated_month(dt('2024-01-31'), dt('2024-02-01')),
                         dt('2024-02-29').timestamp())

    def test_switcher_only_uses_selected_account(self):
        (self.root/'.claude.json').write_text(json.dumps({'oauthAccount': {'accountUuid': 'personal'}}))
        state = self.root/'.claude-account-switcher/state.json'
        state.parent.mkdir()
        usage = dict(checkedAt='2026-12-24T18:58:25.042087123+08:00', session=9,
                     sessionReset='2099-01-01T12:50:00Z', weekly=3, weeklyReset='2099-01-02T22:00:00Z')
        work = dict(uuid='work', plan='Team', usage=usage)
        personal = dict(uuid='personal', plan='Max', usage=usage)
        state.write_text(json.dumps(dict(accounts=[work, personal])))
        self.assertEqual(self.reader.claude_data({})['rows'], [])
        (self.reader.config/'use-account-switcher').touch()
        with patch.object(self.reader.subprocess, 'run') as fetch:
            result = self.reader.claude_data({})
            self.assertEqual(result['plan'], 'Max')
            self.assertEqual(self.reader.claude_data({'signedOut': True}), result)
            self.assertEqual([r['left'] for r in result['rows']], [91, 97])
            state.write_text(json.dumps(dict(accounts=[work])))
            self.assertEqual(self.reader.claude_data({})['rows'], [])
            fetch.assert_called_once()
