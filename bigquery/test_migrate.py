"""Offline orchestration tests. These mock gcloud/bq, not GoogleSQL execution."""
import contextlib
import importlib.util
import io
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("migration", Path(__file__).with_name("migrate.py"))
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)

class MigrationTests(unittest.TestCase):
    def test_source_headers_and_rows(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            for _, (path, cols) in m.SOURCES.items():
                dest = root / path
                dest.parent.mkdir(parents=True, exist_ok=True)
                dest.write_text(cols.upper() + "\n" + ",".join(["test"] * len(cols.split(","))) + "\n")
            with patch.object(m, "ROOT", root):
                self.assertEqual(m.validate_sources()[0], dict.fromkeys(m.SOURCES, 1))
                first = root / next(iter(m.SOURCES.values()))[0]
                first.write_text("invalid_header\n")
                with self.assertRaises(ValueError):
                    m.validate_sources()
    def test_billing_fail_closed(self):
        with patch.object(m.shutil, "which", return_value="/bin/mock"), patch.object(m, "run", return_value='{"billingEnabled":true}') as runner:
            with self.assertRaisesRegex(RuntimeError, "billing disabled"):
                m.deploy("project-demo")
            self.assertEqual(runner.call_count, 1)
            self.assertEqual(runner.call_args.args[0][0], "gcloud")
    def test_full_flow(self):
        calls = []
        def simulate(command):
            calls.append(command)
            if command[0] == "gcloud":
                return '{"billingEnabled":false}'
            if "ls" in command:
                return "[]"
            if "show" in command:
                return '{"numRows":"1"}'
            if "query" in command:
                sql = command[-1]
                self.assertIn("--use_legacy_sql=false", command)
                self.assertIn(f"--maximum_bytes_billed={m.MAX_BYTES_BILLED}", command)
                self.assertNotIn("@PROJECT@", sql)
                if "failure_count" in sql:
                    return json.dumps([{"severity":"critical","test":str(i),"failure_count":"0"} for i in range(15)])
                if "DATE_TRUNC(order_date" in sql:
                    return '[{"sales_month":"2025-01-01","orders":"1","units_sold":"1","sales_revenue":"10"}]'
            return ""
        with patch.object(m.shutil,"which",return_value="/bin/mock"), patch.object(m,"validate_sources",return_value=(dict.fromkeys(m.SOURCES,1),200)), patch.object(m,"run",side_effect=simulate), contextlib.redirect_stdout(io.StringIO()) as output:
            m.deploy("project-demo")
        self.assertIn("SUCCESS", output.getvalue())
        self.assertEqual(sum("mk" in c for c in calls), 3)
        self.assertEqual(sum("load" in c for c in calls), 6)
        self.assertEqual(sum("query" in c for c in calls), 11)
        self.assertTrue(all("--replace=false" in c for c in calls if "load" in c))
    def test_collision_stops_before_writes(self):
        calls = []
        def simulate(command):
            calls.append(command)
            if command[0] == "gcloud":
                return '{"billingEnabled":false}'
            if "show" in command:
                return '{"location":"US"}'
            if "--datasets=true" in command:
                return '[{"datasetReference":{"datasetId":"bronze"}}]'
            if "ls" in command:
                return '[{"tableReference":{"tableId":"crm_cust_info"}}]'
            self.fail("Unexpected write")
        with patch.object(m.shutil,"which",return_value="/bin/mock"), patch.object(m,"validate_sources",return_value=(dict.fromkeys(m.SOURCES,1),200)), patch.object(m,"run",side_effect=simulate), contextlib.redirect_stdout(io.StringIO()):
            with self.assertRaisesRegex(RuntimeError, "Existing target objects"):
                m.deploy("project-demo")
        self.assertFalse(any("mk" in c or "load" in c or "query" in c for c in calls))

if __name__ == "__main__":
    unittest.main()
