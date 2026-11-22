#!/usr/bin/env python3
"""
PagarBook Migration and Test Runner using Docker
Applies migrations and runs test suites via Docker container
"""

import subprocess
import json
import sys
import os
from pathlib import Path
from typing import Dict, List, Tuple

class DockerMigrationRunner:
    def __init__(self):
        self.project_root = Path("d:\\pagar_book_clone")
        self.migrations_dir = self.project_root / "supabase" / "migrations"
        self.tests_dir = self.project_root / "supabase" / "tests"
        self.results_file = self.project_root / ".agents" / "test_results.json"
        
        # Docker container
        self.container_name = "pagar-postgres-test"
        
        # Database connection
        self.db_host = "localhost"
        self.db_port = "5432"
        self.db_user = "pagar_user"
        self.db_password = "pagar_test_password"
        self.db_name = "pagar_test"
        
        # Results tracking
        self.results = {
            "phase": "existing_migrations",
            "migration_phase": "ready_for_leave_payroll",
            "test_suites": [],
            "all_existing_tests_pass": True,
            "migration_errors": None,
            "summary": {}
        }
        
        # Migration files in order
        self.phase1_migrations = [
            "202611050001_phase1_schema.sql",
            "202611050002_phase1_commands.sql",
            "202611050003_phase1_invitations.sql"
        ]
        
        self.attendance_migrations = [
            "202611170001_attendance_schema.sql",
            "202611170002_attendance_commands.sql",
            "202611170003_attendance_queries.sql",
            "202611170004_attendance_gps.sql"
        ]
        
        self.attendance_manual_migrations = [
            "202611180001_attendance_manual_sessions.sql"
        ]
        
        self.test_suites = [
            ("phase1_security", "phase1_security.sql"),
            ("attendance_core", "attendance_core.sql"),
            ("attendance_edge_cases", "attendance_edge_cases.sql"),
            ("attendance_gps", "attendance_gps.sql"),
            ("attendance_manual", "attendance_manual.sql")
        ]

    def run_command(self, cmd: List[str]) -> Tuple[int, str, str]:
        """Execute a command and return exit code, stdout, stderr"""
        try:
            result = subprocess.run(
                cmd,
                capture_output=True,
                text=True,
                shell=False
            )
            return result.returncode, result.stdout, result.stderr
        except Exception as e:
            return -1, "", str(e)

    def docker_psql(self, *args) -> Tuple[int, str, str]:
        """Run psql command inside Docker container"""
        cmd = [
            "docker", "exec",
            "-e", f"PGPASSWORD={self.db_password}",
            self.container_name,
            "psql",
            "-h", self.db_host,
            "-U", self.db_user,
            "-d", self.db_name
        ]
        cmd.extend(args)
        return self.run_command(cmd)

    def check_db_connection(self) -> bool:
        """Verify database is accessible"""
        print("🔍 Verifying database connection...", end=" ", flush=True)
        exit_code, stdout, stderr = self.docker_psql("-c", "SELECT version();")
        
        if exit_code == 0:
            print("✓ Connected")
            return True
        else:
            print("✗ Failed")
            print(f"  Error: {stderr}")
            return False

    def apply_migration_from_file(self, migration_file: str) -> bool:
        """Apply a migration by reading file and executing via docker"""
        file_path = self.migrations_dir / migration_file
        
        if not file_path.exists():
            print(f"  ✗ {migration_file} - FILE NOT FOUND")
            self.results["migration_errors"] = f"File not found: {migration_file}"
            self.results["all_existing_tests_pass"] = False
            return False
        
        print(f"  Applying: {migration_file}...", end=" ", flush=True)
        
        # Read file content
        with open(file_path, 'r', encoding='utf-8') as f:
            sql_content = f.read()
        
        # Execute via docker - we'll use stdin
        try:
            result = subprocess.run(
                [
                    "docker", "exec",
                    "-e", f"PGPASSWORD={self.db_password}",
                    "-i",  # stdin from container
                    self.container_name,
                    "psql",
                    "-h", self.db_host,
                    "-U", self.db_user,
                    "-d", self.db_name
                ],
                input=sql_content,
                capture_output=True,
                text=True,
                timeout=30
            )
            
            if result.returncode == 0:
                print("✓")
                return True
            else:
                print("✗")
                error_msg = result.stderr if result.stderr else result.stdout
                print(f"    Error: {error_msg[:200]}")
                self.results["migration_errors"] = f"Failed at: {migration_file}"
                self.results["all_existing_tests_pass"] = False
                return False
        except subprocess.TimeoutExpired:
            print("✗")
            print(f"    Timeout executing migration")
            self.results["migration_errors"] = f"Timeout: {migration_file}"
            self.results["all_existing_tests_pass"] = False
            return False
        except Exception as e:
            print("✗")
            print(f"    Error: {str(e)[:200]}")
            self.results["migration_errors"] = f"Error: {migration_file}"
            self.results["all_existing_tests_pass"] = False
            return False

    def verify_table(self, table_name: str) -> bool:
        """Check if a table exists"""
        exit_code, stdout, stderr = self.docker_psql(
            "-c", f"SELECT COUNT(*) FROM public.{table_name};"
        )
        
        if exit_code == 0:
            print(f"    ✓ {table_name}")
            return True
        else:
            print(f"    ✗ {table_name}")
            return False

    def run_test_suite_from_file(self, test_name: str, test_file: str) -> Dict:
        """Run a test suite by reading file and executing via docker"""
        file_path = self.tests_dir / test_file
        
        if not file_path.exists():
            print(f"  ✗ {test_name} - FILE NOT FOUND")
            return {"passed": 0, "failed": 1, "errors": "Test file not found"}
        
        print(f"  Running: {test_name}...", end=" ", flush=True)
        
        # Read file content
        with open(file_path, 'r', encoding='utf-8') as f:
            sql_content = f.read()
        
        try:
            result = subprocess.run(
                [
                    "docker", "exec",
                    "-e", f"PGPASSWORD={self.db_password}",
                    "-i",
                    self.container_name,
                    "psql",
                    "-h", self.db_host,
                    "-U", self.db_user,
                    "-d", self.db_name
                ],
                input=sql_content,
                capture_output=True,
                text=True,
                timeout=30
            )
            
            output = result.stdout + result.stderr
            
            # Check for test failures
            if "ASSERTION FAILED" in output or ("ERROR" in output and result.returncode != 0):
                print("✗")
                return {"passed": 0, "failed": 1, "errors": "Test assertion or error detected"}
            else:
                print("✓")
                return {"passed": 1, "failed": 0, "errors": None}
                
        except subprocess.TimeoutExpired:
            print("✗")
            return {"passed": 0, "failed": 1, "errors": "Test timeout"}
        except Exception as e:
            print("✗")
            return {"passed": 0, "failed": 1, "errors": str(e)[:100]}

    def run(self) -> bool:
        """Execute full migration and test suite"""
        print("🚀 PagarBook Migration and Test Runner (Docker)")
        print("=" * 55)
        print()
        
        # Check connection
        if not self.check_db_connection():
            self.results["migration_errors"] = "Database connection failed"
            self.results["all_existing_tests_pass"] = False
            self.save_results()
            return False
        print()
        
        try:
            # Apply Phase 1 migrations
            print("📦 Applying Phase 1 migrations...")
            for migration in self.phase1_migrations:
                if not self.apply_migration_from_file(migration):
                    self.save_results()
                    return False
            print("✓ Phase 1 migrations applied")
            print()
            
            # Verify Phase 1 tables
            print("🔍 Verifying Phase 1 tables...")
            tables = [
                "companies",
                "company_memberships",
                "branches",
                "employees",
                "employee_private",
                "manager_assignments"
            ]
            for table in tables:
                if not self.verify_table(table):
                    self.results["migration_errors"] = f"Table verification failed: {table}"
                    self.results["all_existing_tests_pass"] = False
                    self.save_results()
                    return False
            print("✓ All Phase 1 tables verified")
            print()
            
            # Apply Attendance migrations
            print("📦 Applying Attendance migrations...")
            for migration in self.attendance_migrations:
                if not self.apply_migration_from_file(migration):
                    self.save_results()
                    return False
            print("✓ Attendance migrations applied")
            print()
            
            # Apply Attendance Manual migration
            print("📦 Applying Attendance Manual migration...")
            for migration in self.attendance_manual_migrations:
                if not self.apply_migration_from_file(migration):
                    self.save_results()
                    return False
            print("✓ Attendance Manual migration applied")
            print()
            
            # Run test suites
            print("🧪 Running test suites...")
            print()
            passed_count = 0
            failed_count = 0
            
            for test_name, test_file in self.test_suites:
                result = self.run_test_suite_from_file(test_name, test_file)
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
            
            # Summary
            self.results["summary"] = {
                "phase1_applied": len(self.phase1_migrations),
                "attendance_applied": len(self.attendance_migrations),
                "manual_applied": len(self.attendance_manual_migrations),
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
        """Save results to JSON file"""
        self.results_file.parent.mkdir(parents=True, exist_ok=True)
        with open(self.results_file, 'w') as f:
            json.dump(self.results, f, indent=2)
        print(f"📄 Results saved to: {self.results_file}")

    def print_summary(self):
        """Print test summary"""
        print()
        print("=" * 59)
        print("MIGRATION & TEST SUMMARY")
        print("=" * 59)
        print(f"Phase 1 migrations applied: {self.results['summary'].get('phase1_applied', 0)}")
        print(f"Attendance migrations applied: {self.results['summary'].get('attendance_applied', 0)}")
        print(f"Attendance Manual migrations applied: {self.results['summary'].get('manual_applied', 0)}")
        print(f"Test suites run: {self.results['summary'].get('total_tests', 0)}")
        print(f"Tests passed: {self.results['summary'].get('tests_passed', 0)}")
        print(f"Tests failed: {self.results['summary'].get('tests_failed', 0)}")
        print(f"All tests pass: {'YES ✓' if self.results['all_existing_tests_pass'] else 'NO ✗'}")
        print(f"Migration errors: {'YES' if self.results['migration_errors'] else 'NO'}")
        print("=" * 59)
        print()
        
        if self.results["all_existing_tests_pass"] and not self.results["migration_errors"]:
            print("✅ READY FOR LEAVE/PAYROLL MIGRATIONS")
        else:
            print("❌ ISSUES FOUND - SEE DETAILS ABOVE")

if __name__ == "__main__":
    runner = DockerMigrationRunner()
    success = runner.run()
    sys.exit(0 if success else 1)
