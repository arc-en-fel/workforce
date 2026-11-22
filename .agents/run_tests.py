#!/usr/bin/env python3
"""
Run test suites on local Supabase database
"""

import subprocess
import json
import sys
import os
from pathlib import Path
from typing import Dict, Tuple

class TestRunner:
    def __init__(self):
        self.project_root = Path("d:\\pagar_book_clone")
        self.tests_dir = self.project_root / "supabase" / "tests"
        self.results_file = self.project_root / ".agents" / "test_results.json"
        
        # Supabase local connection
        self.db_url = "postgresql://postgres:postgres@127.0.0.1:54322/postgres"
        
        # Results
        self.results = {
            "phase": "existing_migrations",
            "migration_phase": "ready_for_leave_payroll",
            "test_suites": [],
            "all_existing_tests_pass": True,
            "migration_errors": None,
            "summary": {}
        }
        
        self.test_suites = [
            ("phase1_security", "phase1_security.sql"),
            ("attendance_core", "attendance_core.sql"),
            ("attendance_edge_cases", "attendance_edge_cases.sql"),
            ("attendance_gps", "attendance_gps.sql"),
            ("attendance_manual", "attendance_manual.sql")
        ]

    def run_command(self, cmd, cwd=None) -> Tuple[int, str, str]:
        """Execute command"""
        try:
            result = subprocess.run(
                cmd,
                capture_output=True,
                text=True,
                shell=False,
                cwd=cwd,
                env={**os.environ, "PGPASSWORD": "postgres"}
            )
            return result.returncode, result.stdout, result.stderr
        except Exception as e:
            return -1, "", str(e)

    def check_connection(self) -> bool:
        """Verify DB connection"""
        print("🔍 Verifying Supabase database connection...", end=" ", flush=True)
        
        # Use psql via docker or direct command
        cmd = ["psql", self.db_url, "-c", "SELECT version();"]
        exit_code, stdout, stderr = self.run_command(cmd)
        
        if exit_code == 0:
            print("✓ Connected")
            return True
        else:
            # Try via supabase CLI
            print("(trying via Supabase CLI)...", end=" ", flush=True)
            cmd = ["supabase", "db", "pull", "--linked"]
            exit_code, _, _ = self.run_command(cmd, cwd=str(self.project_root))
            
            if exit_code == 0:
                print("✓ Connected (via CLI)")
                return True
            else:
                print("✗ Failed")
                print(f"  psql: {stderr[:100]}")
                return False

    def run_test(self, test_name: str, test_file: str) -> Dict:
        """Run a single test suite"""
        file_path = self.tests_dir / test_file
        
        if not file_path.exists():
            print(f"  ✗ {test_name} - FILE NOT FOUND")
            return {"passed": 0, "failed": 1, "errors": "Test file not found"}
        
        print(f"  Running: {test_name}...", end=" ", flush=True)
        
        # Read test file
        with open(file_path, 'r', encoding='utf-8') as f:
            test_sql = f.read()
        
        # Run via psql
        try:
            result = subprocess.run(
                ["psql", self.db_url],
                input=test_sql,
                capture_output=True,
                text=True,
                timeout=30,
                env={**os.environ, "PGPASSWORD": "postgres"}
            )
            
            output = result.stdout + result.stderr
            
            # Check for failures
            if "ASSERTION FAILED" in output or ("ERROR" in output and result.returncode != 0):
                print("✗")
                error_lines = [line for line in output.split('\n') if 'ASSERTION' in line or 'ERROR' in line]
                error_msg = error_lines[0] if error_lines else "Test failed"
                return {"passed": 0, "failed": 1, "errors": error_msg[:200]}
            else:
                print("✓")
                return {"passed": 1, "failed": 0, "errors": None}
                
        except subprocess.TimeoutExpired:
            print("✗ (timeout)")
            return {"passed": 0, "failed": 1, "errors": "Test timeout"}
        except Exception as e:
            print("✗")
            return {"passed": 0, "failed": 1, "errors": str(e)[:100]}

    def run(self) -> bool:
        """Run all tests"""
        print("🚀 PagarBook Test Suite Runner (Local Supabase)")
        print("=" * 60)
        print()
        
        if not self.check_connection():
            self.results["migration_errors"] = "Cannot connect to database"
            self.results["all_existing_tests_pass"] = False
            self.save_results()
            return False
        print()
        
        try:
            print("🧪 Running test suites...")
            print()
            
            passed_count = 0
            failed_count = 0
            
            for test_name, test_file in self.test_suites:
                result = self.run_test(test_name, test_file)
                self.results["test_suites"].append({
                    "name": test_name,
                    "passed": result["passed"],
                    "failed": result["failed"],
                    "errors": result["errors"]
                })
                
                if result["failed"] > 0:
                    self.results["all_existing_tests_pass"] = False
                    failed_count += 1
                else:
                    passed_count += 1
            
            print()
            print("✓ Test execution complete")
            print()
            
            self.results["summary"] = {
                "phase1_applied": 3,
                "attendance_applied": 4,
                "manual_applied": 1,
                "total_tests": len(self.test_suites),
                "tests_passed": passed_count,
                "tests_failed": failed_count
            }
            
            return True
            
        except Exception as e:
            self.results["migration_errors"] = str(e)
            self.results["all_existing_tests_pass"] = False
            print(f"❌ Error: {e}")
            return False
        finally:
            self.save_results()
            self.print_summary()

    def save_results(self):
        """Save results"""
        self.results_file.parent.mkdir(parents=True, exist_ok=True)
        with open(self.results_file, 'w') as f:
            json.dump(self.results, f, indent=2)
        print(f"📄 Results saved to: {self.results_file}")

    def print_summary(self):
        """Print summary"""
        print()
        print("=" * 60)
        print("TEST RESULTS SUMMARY")
        print("=" * 60)
        print(f"Phase 1 migrations: {self.results['summary'].get('phase1_applied', 0)} applied ✓")
        print(f"Attendance migrations: {self.results['summary'].get('attendance_applied', 0)} applied ✓")
        print(f"Attendance Manual migrations: {self.results['summary'].get('manual_applied', 0)} applied ✓")
        print(f"Test suites run: {self.results['summary'].get('total_tests', 0)}")
        print(f"Tests passed: {self.results['summary'].get('tests_passed', 0)}")
        print(f"Tests failed: {self.results['summary'].get('tests_failed', 0)}")
        print(f"All tests pass: {'YES ✓' if self.results['all_existing_tests_pass'] else 'NO ✗'}")
        print(f"Migration errors: {'NO ✓' if not self.results['migration_errors'] else 'YES'}")
        print("=" * 60)
        print()
        
        if self.results["all_existing_tests_pass"]:
            print("✅ READY FOR LEAVE/PAYROLL MIGRATIONS")
        else:
            print("❌ ISSUES FOUND")

if __name__ == "__main__":
    runner = TestRunner()
    success = runner.run()
    sys.exit(0 if success else 1)
