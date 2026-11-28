"""Check validation scheduling, environment selection, and read-only Make dispatch."""
import copy
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
import yaml

REPO = Path(__file__).resolve().parents[3]


class Loader(yaml.SafeLoader):
    pass


Loader.add_constructor("!reference", lambda loader, node: loader.construct_sequence(node))


def merge(left, right):
    result = copy.deepcopy(left)
    for key, value in right.items():
        result[key] = merge(result[key], value) if isinstance(value, dict) and isinstance(result.get(key), dict) else copy.deepcopy(value)
    return result


class NativeValidationCI(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.ci = yaml.load((REPO / ".gitlab-ci.yml").read_text(), Loader=Loader)

    def resolve(self, name):
        job = self.ci[name]
        parents = job.get("extends", [])
        if isinstance(parents, str):
            parents = [parents]
        result = {}
        for parent in parents:
            result = merge(result, self.resolve(parent))
        return merge(result, {key: value for key, value in job.items() if key != "extends"})

    def test_every_native_image_collects_reports_for_a_lightweight_gate(self):
        builds = [name for name, value in self.ci.items() if not name.startswith(".")
                  and isinstance(value, dict) and value.get("extends") in (".shell_image_usplus", ".shell_image_versal")]
        self.assertEqual(len(builds), 6)
        for build in builds:
            name = "validate_" + build.removeprefix("build_")
            job = self.resolve(name)
            self.assertEqual(job["needs"], [{"job": build, "artifacts": True}])
            self.assertEqual(job["image"], self.resolve(".common")["image"])
            self.assertEqual(job["before_script"], [])
            image = self.resolve(build)
            self.assertEqual(image["after_script"], self.ci[".shell_image"]["after_script"])
            self.assertIn("SN_HW_BUILD_JOB_NUMBER=$CI_JOB_ID", image["script"][0])
            self.assertEqual(image["variables"]["RUNNER_AFTER_SCRIPT_TIMEOUT"], "1h")
            self.assertNotIn("make ", "\n".join(job["script"]))
            self.assertEqual(job["stage"], "validate")
            self.assertEqual(job["artifacts"]["when"], "always")
            self.assertIn("junit", job["artifacts"]["reports"])
            self.assertEqual(job["tags"], ["ht-misc"])
            self.assertNotIn("when", job)  # Run after successful builds, without an extra manual step.

    def test_validation_policy_defaults_to_advisory_and_can_be_required(self):
        self.assertEqual(self.ci["variables"]["SHELL_VALIDATION_REQUIRED"], "0")
        self.assertEqual(self.resolve(".validate_shell")["rules"], [
            {"if": '$SHELL_VALIDATION_REQUIRED == "1"', "allow_failure": False},
            {"when": "on_success", "allow_failure": True},
        ])

    def run_ci_script(self, script, root, **variables):
        env = os.environ.copy()
        env.update(PATH=str(root / "bin") + os.pathsep + env["PATH"],
                   EXAMPLES_DIR="examples", SN_HW_APP_DIR="esnet_shell", SN_HW_BOARD="au55c",
                   CI_JOB_ID="1234", CI_JOB_STATUS="success", SN_HW_BUILD_JOB_NUMBER="1234",
                   VALIDATION_EXIT="0")
        env.update(variables)
        script = script.replace("esnet-fpga-library/scripts/", str(REPO / "esnet-fpga-library/scripts") + "/")
        return subprocess.run(["bash", "-eu", "-c", script], cwd=root, env=env,
                              capture_output=True, text=True)

    def prepare_collection(self, root):
        (root / "bin").mkdir()
        fake = root / "bin/make"
        fake.write_text("""#!/bin/sh
echo called >> calls
report_dir=examples/esnet_shell/build/au55c/validation
mkdir -p "$report_dir"
printf '%s\\n' '{"name":"fixture","passed":true,"findings":[],"unused_waivers":[],"checked":{"integrity":true,"timing":true,"routing":true,"constraints":true,"critical_warnings":true,"cdc":true,"drc":true,"methodology":true}}' > "$report_dir/summary.json"
printf '<testsuites/>\\n' > "$report_dir/junit.xml"
exit "$VALIDATION_EXIT"
""")
        fake.chmod(0o755)
        return root / "examples/esnet_shell/build/au55c/validation"

    def test_collection_preserves_build_success_but_gate_checks_validation_exit(self):
        collect = self.resolve(".shell_image")["after_script"][0]
        gate = self.resolve(".validate_shell")["script"][0]
        for status in (0, 1, 2, 127):
            with self.subTest(status=status), tempfile.TemporaryDirectory() as tmp:
                root = Path(tmp)
                reports = self.prepare_collection(root)
                result = self.run_ci_script(collect, root, VALIDATION_EXIT=str(status))
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertEqual((reports / "ci-1234.exitcode").read_text(), f"{status}\n")
                self.assertIn("Build: success", result.stdout)
                result = self.run_ci_script(gate, root)
                self.assertEqual(result.returncode, 0 if status == 0 else 1, result.stderr)

    def test_final_summary_includes_routed_timing_or_explicitly_unavailable(self):
        collect = self.resolve(".shell_image")["after_script"][0]
        header = "WNS(ns) TNS(ns) TNS Failing Endpoints TNS Total Endpoints WHS(ns) THS(ns) THS Failing Endpoints THS Total Endpoints WPWS(ns) TPWS(ns) TPWS Failing Endpoints TPWS Total Endpoints"
        for values in ("0.125 0.000 0 1000 0.025 0.000 0 1000 0.100 0.000 0 500",
                       "-0.125 -2.000 16 1000 -0.025 -0.050 2 1000 0.100 0.000 0 500",
                       "incomplete", None):
            with self.subTest(values=values), tempfile.TemporaryDirectory() as tmp:
                root = Path(tmp)
                reports = self.prepare_collection(root)
                reports.mkdir(parents=True)
                if values is not None:
                    (reports / "timing.rpt").write_text(f"{header}\n------\n{values}\n")
                result = self.run_ci_script(collect, root)
                self.assertEqual(result.returncode, 0, result.stderr)
                summary = result.stdout.split("Build summary", 1)[1]
                if values is None or values == "incomplete":
                    self.assertIn("Final routed timing: unavailable", summary)
                else:
                    verdict = "FAIL" if values.startswith("-") else "PASS"
                    self.assertIn(f"Final routed timing: {verdict}", summary)
                    self.assertIn(header, summary)
                    self.assertIn(values, summary)
                    self.assertNotIn("unavailable", summary)

    def test_gate_rejects_missing_stale_or_malformed_results(self):
        collect = self.resolve(".shell_image")["after_script"][0]
        gate = self.resolve(".validate_shell")["script"][0]
        for damage in ("missing_status", "stale_status", "malformed_status", "missing_summary", "missing_junit", "missing_job_id"):
            with self.subTest(damage=damage), tempfile.TemporaryDirectory() as tmp:
                root = Path(tmp)
                reports = self.prepare_collection(root)
                self.assertEqual(self.run_ci_script(collect, root).returncode, 0)
                status = reports / "ci-1234.exitcode"
                variables = {}
                if damage == "missing_status":
                    status.unlink()
                elif damage == "stale_status":
                    status.rename(reports / "ci-1233.exitcode")
                elif damage == "malformed_status":
                    status.write_text("unknown\n")
                elif damage == "missing_summary":
                    (reports / "summary.json").unlink()
                elif damage == "missing_junit":
                    (reports / "junit.xml").unlink()
                else:
                    variables["SN_HW_BUILD_JOB_NUMBER"] = ""
                self.assertNotEqual(self.run_ci_script(gate, root, **variables).returncode, 0)

    def test_failed_and_canceled_images_skip_report_collection(self):
        collect = self.resolve(".shell_image")["after_script"][0]
        for status in ("failed", "canceled"):
            with self.subTest(status=status), tempfile.TemporaryDirectory() as tmp:
                root = Path(tmp)
                reports = self.prepare_collection(root)
                result = self.run_ci_script(collect, root, CI_JOB_STATUS=status)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertFalse((root / "calls").exists())
                self.assertFalse(reports.exists())
                self.assertIn(f"Build: {status}", result.stdout)
                self.assertIn("Final routed timing: unavailable (build did not succeed)", result.stdout)
                self.assertNotIn("Validation reports:", result.stdout)

    def test_board_hardware_apis_run_automatically_without_validation_dependencies(self):
        packages = [name for name, value in self.ci.items() if not name.startswith(".")
                    and isinstance(value, dict) and value.get("extends") in (".hwapi", ".hwapi_shell")]
        self.assertTrue(packages)
        for name in packages:
            with self.subTest(job=name):
                job = self.resolve(name)
                self.assertEqual(job.get("when", "on_success"), "on_success")
                self.assertNotIn("rules", job)
                self.assertIs(job.get("allow_failure", False), False)
                self.assertEqual(job["needs"], ["build_" + name.removeprefix("hwapi_")])

    def test_packaging_requires_successful_products_from_the_matching_build(self):
        for template, marker in (
            (".hwapi", "ci-logs/build-{job}.success"),
            (".hwapi_shell", "examples/esnet_shell/build/au55c/ci-{job}.success"),
        ):
            for marker_job in (None, "1233", "1234"):
                with self.subTest(template=template, marker=marker_job), tempfile.TemporaryDirectory() as tmp:
                    root = Path(tmp)
                    (root / "bin").mkdir()
                    for command in ("make", "unzip", "tar"):
                        fake = root / "bin" / command
                        fake.write_text('#!/bin/sh\necho packaged >> "$PACKAGING_CALLS"\n')
                        fake.chmod(0o755)
                    if marker_job is not None:
                        success = root / marker.format(job=marker_job)
                        success.parent.mkdir(parents=True)
                        success.touch()
                    # Packaging must remain available even when validation failed.
                    report = root / "examples/esnet_shell/build/au55c/validation/ci-1234.exitcode"
                    report.parent.mkdir(parents=True, exist_ok=True)
                    report.write_text("1\n")
                    result = self.run_ci_script("\n".join(self.resolve(template)["script"]), root,
                                                SN_HW_APP_NAME="shell", CI_COMMIT_SHORT_SHA="abc123",
                                                CI_PROJECT_DIR=str(root), PACKAGING_CALLS=str(root / "calls"))
                    if marker_job == "1234":
                        self.assertEqual(result.returncode, 0, result.stderr)
                        self.assertTrue((root / "calls").exists())
                    else:
                        self.assertNotEqual(result.returncode, 0)
                        self.assertFalse((root / "calls").exists())

    def test_build_success_marker_requires_all_product_steps(self):
        for template, fail_step, marker in (
            (".bitfile", "prune_build", "ci-logs/build-1234.success"),
            (".shell_image", "p4_driver", "examples/esnet_shell/build/au55c/ci-1234.success"),
        ):
            for fail in (False, True):
                with self.subTest(template=template, fail=fail), tempfile.TemporaryDirectory() as tmp:
                    root = Path(tmp)
                    (root / "bin").mkdir()
                    fake = root / "bin/make"
                    fake.write_text("""#!/bin/sh
mkdir -p examples/esnet_shell/build/au55c
if [ -n "$FAIL_STEP" ]; then
    case " $* " in *" $FAIL_STEP "*) exit 17;; esac
fi
""")
                    fake.chmod(0o755)
                    result = self.run_ci_script("\n".join(self.resolve(template)["script"]), root,
                                                SN_HW_APP_NAME="shell", CI_JOB_NAME="build_fixture",
                                                BUILD_ID="42", VIVADO_VERSION="2025.2",
                                                FAIL_STEP=fail_step if fail else "")
                    self.assertEqual(result.returncode, 17 if fail else 0, result.stderr)
                    self.assertEqual((root / marker).exists(), not fail)
                    metadata = root / ("bitfile.env" if template == ".bitfile" else "shell_image.env")
                    self.assertIn("SN_HW_BUILD_JOB_NUMBER=1234", metadata.read_text())

    def test_only_bootstrap_trigger_waits_for_validation(self):
        for name, value in self.ci.items():
            if name.startswith(".") or not isinstance(value, dict) or name == "variables":
                continue
            job = self.resolve(name)
            validation_needs = [need for need in job.get("needs", [])
                                if (need if isinstance(need, str) else need["job"]).startswith("validate_")]
            if name == "trigger_bootstrap":
                self.assertEqual(validation_needs, [
                    {"job": "validate_shell_" + board, "artifacts": False}
                    for board in ("au250", "au55c", "au280")])
            elif job.get("stage") in ("package", "trigger_downstream"):
                self.assertEqual(validation_needs, [], name)
        aggregate = self.resolve("hwapi_shell")
        self.assertNotIn("rules", aggregate)
        self.assertEqual(aggregate.get("when", "on_success"), "on_success")
        self.assertEqual(self.resolve("trigger_bootstrap")["needs"], [
            {"job": "hwapi_shell", "artifacts": True}
        ] + [{"job": "validate_shell_" + board, "artifacts": False}
             for board in ("au250", "au55c", "au280")])
        self.assertEqual(self.ci["validate_p4_only_u280"]["extends"], ".validate")

    def test_automatic_native_builds_require_successful_prerequisites(self):
        for name in ("shell_ip_av80", "build_p4_only_av80"):
            with self.subTest(job=name):
                job = self.resolve(name)
                self.assertEqual(job.get("when", "on_success"), "on_success")
                self.assertIs(job.get("allow_failure", False), False)
                self.assertNotIn("rules", job)
        for name in ("build_esnet_shell_av80", "build_p4_only_av80"):
            self.assertIn({"job": "shell_ip_av80", "artifacts": True}, self.resolve(name)["needs"])

    def test_native_shell_packages_use_the_existing_firmware_handoff(self):
        for board in ("au55c", "au280", "au250", "av80"):
            build = "build_esnet_shell_" + board
            variables = self.resolve(build)["variables"]
            self.assertEqual(variables["SN_HW_APP_NAME"], "shell")
            self.assertEqual(variables["SN_HW_APP_DIR"], "esnet_shell")
            self.assertEqual(variables["EXAMPLES_DIR"], "examples")
            self.assertEqual(self.resolve("hwapi_esnet_shell_" + board)["needs"], [build])
        self.assertNotIn("build_shell_av80", self.ci)
        self.assertNotIn("hwapi_esnet_shell", self.ci)
        self.assertEqual(self.resolve("hwapi_shell")["needs"], [
            {"job": name, "artifacts": True} for name in
            ("hwapi_shell_au250", "hwapi_shell_au280", "hwapi_shell_au55c", "hwapi_esnet_shell_av80")])
        for board in ("au55c", "au280", "au250", "av80"):
            trigger = self.resolve("fw_shell_av80" if board == "av80" else "fw_esnet_shell_" + board)
            package = "hwapi_esnet_shell_" + board
            self.assertEqual(trigger["needs"], [package])
            self.assertEqual(trigger["variables"]["SN_HW_API_JOB"], package)
            expected_trigger = self.resolve(".trigger_fw")["trigger"]
            expected_rules = self.resolve(".trigger_fw")["rules"]
            if board == "av80":
                expected_trigger = {**expected_trigger, "strategy": "mirror"}
            self.assertEqual(trigger["trigger"], expected_trigger)
            self.assertEqual(trigger["rules"], expected_rules)

    def test_ons_shell_builds_and_firmware_use_matching_board_products(self):
        for board in ("au250", "au55c", "au280"):
            with self.subTest(board=board):
                build = "build_shell_" + board
                package = "hwapi_shell_" + board
                self.assertEqual(self.ci[build]["extends"], ".bitfile")
                job = self.resolve(build)
                self.assertEqual(job["needs"], ["ons_ip_" + board])
                self.assertEqual(job["variables"]["SN_HW_BOARD"], board)
                self.assertEqual(job["variables"]["SN_HW_APP_NAME"], "shell")
                self.assertEqual(job["variables"]["EXAMPLES_DIR"], "examples")
                self.assertEqual(self.resolve(package)["needs"], [build])
                trigger = self.resolve("fw_shell_" + board)
                self.assertEqual(trigger["needs"], [package])
                self.assertEqual(trigger["variables"]["SN_HW_API_JOB"], package)

    def test_bootstrap_builds_and_trigger_are_required_on_main_and_manual_elsewhere(self):
        jobs = ["ons_ip_au250", "build_shell_au250",
                "build_shell_au55c", "build_shell_au280", "build_esnet_shell_av80",
                "trigger_bootstrap"]
        rules = [
            {"if": '$CI_COMMIT_BRANCH == "main"', "when": "on_success", "allow_failure": False},
            {"when": "manual", "allow_failure": True},
        ]
        for name in jobs:
            with self.subTest(job=name):
                self.assertEqual(self.resolve(name)["rules"], rules)
        for name in ("fw_shell_au250", "fw_shell_au55c", "fw_shell_au280", "fw_shell_av80", "trigger_bootstrap"):
            self.assertEqual(self.resolve(name)["trigger"]["strategy"], "mirror")

    def test_all_firmware_triggers_are_optional_manual_jobs(self):
        firmware_jobs = [name for name, value in self.ci.items()
                         if not name.startswith(".") and isinstance(value, dict)
                         and self.resolve(name).get("trigger", {}).get("project") == "ht/esnet-smartnic-fw"]
        self.assertTrue(firmware_jobs)
        for name in firmware_jobs:
            with self.subTest(job=name):
                self.assertEqual(self.resolve(name)["rules"], [
                    {"when": "manual", "allow_failure": True}])

    def test_ons_shell_validation_uses_zero_tolerance_and_preserves_failure_reports(self):
        for board in ("au250", "au55c", "au280"):
            job = self.resolve("validate_shell_" + board)
            self.assertEqual(job["needs"], ["build_shell_" + board])
            self.assertEqual(job["rules"], [{"when": "on_success"}])
            self.assertIs(job.get("allow_failure", False), False)
            self.assertEqual(job["variables"]["VALIDATE_WNS_MIN"], "0")
            self.assertEqual(job["variables"]["VALIDATE_TNS_MIN"], "0")
            self.assertEqual(job["script"], self.resolve(".validate")["script"])
            self.assertEqual(job["artifacts"]["when"], "always")
            self.assertEqual(len(job["artifacts"]["reports"]["junit"]), 1)
        # Other ONS applications retain their existing advisory thresholds.
        other = self.resolve("validate_p4_only_u280")
        self.assertEqual(other["variables"]["VALIDATE_WNS_MIN"], "-0.100")
        self.assertEqual(other["variables"]["VALIDATE_TNS_MIN"], "-100.0")

    def test_ons_shell_timing_checks_reject_negative_setup_hold_and_pulse_width(self):
        metric_indices = (0, 1, 4, 5, 8, 9)
        for board in ("au250", "au55c", "au280"):
            job = self.resolve("validate_shell_" + board)
            for bad_index in (None, *metric_indices):
                with self.subTest(board=board, bad_metric=bad_index), tempfile.TemporaryDirectory() as tmp:
                    root = Path(tmp)
                    build = root / "build" / (board + "_open-nic-ci")
                    report = build / "open_nic_shell/open_nic_shell.runs/impl_1/open_nic_shell_timing_summary_routed.rpt"
                    report.parent.mkdir(parents=True)
                    values = ["0.010", "0", "0", "100", "0.010", "0", "0", "100", "0.100", "0", "0", "100"]
                    if bad_index is not None:
                        values[bad_index] = "-0.001"
                    report.write_text("Design Timing Summary\n" + "heading\n" * 5 + " ".join(values) + "\n")
                    result = subprocess.run(
                        ["make", "-s", "-f", "makefile.esnet", "validate_build", f"BOARD={board}",
                         "BUILD_NAME=open-nic-ci", f"ONS_ROOT={root}"],
                        cwd=REPO, env={**os.environ, **job["variables"]}, capture_output=True, text=True,
                        timeout=30,
                    )
                    self.assertEqual(result.returncode == 0, bad_index is None, result.stdout + result.stderr)
                    self.assertTrue((build / "build_summary.xml").is_file())

    def test_native_packages_deliver_tests_to_firmware(self):
        for name in ("hwapi_esnet_shell_au55c", "hwapi_esnet_shell_au280",
                     "hwapi_esnet_shell_au250", "hwapi_esnet_shell_av80",
                     "hwapi_p4_only_av80", "hwapi_udplb_fec_av80"):
            job = self.resolve(name)
            self.assertIn("robot-framework-test.tar.bz2", job["artifacts"]["paths"])
            self.assertIn("SHELL_HW_TEST_FILE=${CI_PROJECT_DIR}/robot-framework-test.tar.bz2",
                          job["script"][-1])

    def test_manual_native_builds_remain_optional(self):
        for name in ("build_esnet_shell_au55c", "build_esnet_shell_au280",
                     "build_esnet_shell_au250"):
            job = self.resolve(name)
            self.assertEqual(job["when"], "manual")
            self.assertTrue(job.get("allow_failure", True))
        rule = self.resolve("build_udplb_fec_av80")["rules"][0]
        self.assertEqual(rule["when"], "manual")
        self.assertTrue(rule["allow_failure"])

    def test_ip_job_transcripts_preserve_failure_from_nested_make(self):
        for template in (".shell_ip", ".shell_ip_versal"):
            with self.subTest(template=template), tempfile.TemporaryDirectory() as tmp:
                root = Path(tmp)
                (root / "bin").mkdir()
                fake = root / "bin/make"
                fake.write_text("#!/bin/sh\necho \"$*\" >> \"$CALLS\"\ncase \" $* \" in *' synth '*) echo 'CRITICAL WARNING: [TEST-1] Nested failure'; exit 17;; esac\n")
                fake.chmod(0o755)
                script = self.resolve(template)["script"][0].replace("esnet-fpga-library/scripts/run_logged.py", str(REPO / "esnet-fpga-library/scripts/run_logged.py"))
                env = os.environ.copy()
                env.update(PATH=str(root / "bin") + os.pathsep + env["PATH"], SN_HW_BOARD="av80" if template.endswith("versal") else "au55c", BUILD_ID="1234", CI_PROJECT_DIR=tmp, CALLS=str(root / "calls"))
                result = subprocess.run(["bash", "-eu", "-c", script], cwd=root, env=env, capture_output=True, text=True)
                self.assertEqual(result.returncode, 17, result.stdout + result.stderr)
                log = root / "examples/esnet_shell/build" / env["SN_HW_BOARD"] / "out/validation-inputs/ip.log"
                self.assertIn("CRITICAL WARNING", log.read_text())
                self.assertTrue(log.read_text().endswith("BUILD_EXIT_CODE=17\n"))
                calls = (root / "calls").read_text().splitlines()
                self.assertEqual(len(calls), 4 if template.endswith("versal") else 3)
                if template.endswith("versal"):
                    self.assertIn("_bd_refresh", calls[2])
                    self.assertIn("COMPONENT=xilinx.alveo.versal.bd@smartnic", calls[3])
                    for call in (calls[0], calls[2], calls[3]):
                        self.assertIn("BUILD_ID=1234", call.split())

    def test_make_validate_only_schedules_the_checker_for_all_native_examples(self):
        for example, board in [("esnet_shell", "au55c"), ("esnet_shell", "au280"), ("esnet_shell", "au250"),
                               ("esnet_shell", "av80"), ("p4_only_av80", "av80"), ("udplb_fec_av80", "av80")]:
            with self.subTest(example=example, board=board), tempfile.TemporaryDirectory() as tmp:
                env = os.environ.copy()
                for key in ("MAKEFLAGS", "MFLAGS", "MAKELEVEL"):
                    env.pop(key, None)
                env["XILINX_VIVADO"] = "/tools/Xilinx/2025.2/Vivado"
                result = subprocess.run(["make", "-sn", "-f", str(REPO / "examples" / example / "Makefile"), "validate",
                                         f"BOARD={board}", f"SMARTNIC_ROOT={REPO}", f"BUILD_DIR={tmp}/build"],
                                        cwd=tmp, env=env, capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIn("validate_build.py", result.stdout)
                if board.startswith("au"):
                    for n in (0, 1):
                        self.assertIn(f'--waiver-input "cmac_{n}={tmp}/build/out/smartnic/xilinx/cmac/ip/xilinx_cmac_{n}/xilinx_cmac_{n}.dcp"', result.stdout)
                    self.assertIn("cfg/validation/usplus.json", result.stdout)
                    self.assertIn('--waiver-ref "ltlib_v1_0_3_all_typeA=', result.stdout)
                    self.assertNotIn('--waiver-ref "xilinx_aved=', result.stdout)
                else:
                    self.assertIn(f'--waiver-ref "xilinx_aved={REPO}/src/xilinx/alveo/versal/bd/xilinx_aved.waivers.xdc"', result.stdout)
                    self.assertNotIn("--waiver-input", result.stdout)
                    self.assertNotIn("cfg/validation/usplus.json", result.stdout)
                    self.assertNotIn("ltlib_v1_0_3_all_typeA", result.stdout)
                self.assertIn(("esnet_shell" if board.startswith("au") else "esnet_smartnic") + ".route_opt.dcp", result.stdout)
                self.assertNotIn("vivado -", result.stdout)
                self.assertNotIn("Configuring", result.stdout)
                self.assertFalse((Path(tmp) / "build").exists())


if __name__ == "__main__":
    unittest.main()
