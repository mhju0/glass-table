"""Run real child processes through the observer's stall and cancellation boundaries."""
import io
import json
import os
from pathlib import Path
import select
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from types import SimpleNamespace
from unittest.mock import Mock, patch


OBSERVER = Path(__file__).resolve().parents[1] / "ci_ui_observer.py"
sys.path.insert(0, str(OBSERVER.parent))
import ci_ui_observer as observer

LAUNCH = "    t =     0.01s     Launch com.michaelju.glasstable"


class UIObserverTests(unittest.TestCase):
    # Every wait ends when its event arrives, so these limits only bound a broken run. They are
    # far above the second or two a test takes, because a loaded runner is many times slower.
    HANDSHAKE_SECONDS = 60
    LIMIT_SECONDS = 180  # Above one handshake, so the child reports what it was waiting for.

    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.device = self.root / "SELECTED-SIM"
        self.diagnostics = self.root / "diagnostics"
        self.log = self.root / "ui-tests.log"
        self.sampler = self.script("sampler", """
import os, pathlib, sys
pathlib.Path(sys.argv[-1]).write_text('sampled pid=' + sys.argv[1])
""")

    def script(self, name, body):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(f"#!{sys.executable}\n" + body)
        path.chmod(0o755)
        return path

    def command(self, body, extra=()):
        child = self.script("original-command.py", body)
        return [sys.executable, str(OBSERVER), "--simulator", "SELECTED-SIM",
                "--device-path", str(self.device), "--log", str(self.log),
                "--diagnostics", str(self.diagnostics), "--sampler", str(self.sampler),
                "--launch-seconds", "0.18", "--second-checkpoint", "0.48",
                "--helper-timeout", "30", "--control-timeout", "30", "--cancel-grace", "0.15",
                "--inventory-seconds", "0.05", "--poll-seconds", "0.01",
                *extra, "--", sys.executable, str(child)]

    def events(self):
        path = self.diagnostics / "timeline.jsonl"
        return [json.loads(line) for line in path.read_text().splitlines()] if path.exists() else []

    def run_command(self, body, extra=()):
        return subprocess.run(self.command(body, extra), capture_output=True, text=True,
                              timeout=self.LIMIT_SECONDS)

    def assert_exit(self, result, code):
        self.assertEqual(result.returncode, code, self.failure_evidence(result.stderr))

    def failure_evidence(self, stderr=""):
        parts = [stderr]
        for label, path in (("Original command log", self.log),
                            ("Observer events", self.diagnostics / "timeline.jsonl")):
            try:
                content = path.read_text()[-65536:]
            except OSError as error:
                content = str(error)
            parts.append(label + ":\n" + content)
        return "\n".join(parts)

    def assert_interrupted_sample(self, evidence):
        samples = [event for event in self.events() if event["event"] == "sample_finish"]
        self.assertEqual(len(samples), 1, evidence)
        self.assertTrue(samples[0]["interrupted"], evidence)
        self.assertFalse(samples[0]["timed_out"], evidence)

    def assert_recorded_processes_stopped(self, path, evidence):
        try:
            for pid in json.loads(path.read_text()):
                self.assert_not_running(pid)
        except (OSError, ValueError, AssertionError) as error:
            self.fail(str(error) + "\n" + evidence)

    def external_runner(self, device=None):
        device = device or self.device
        relative = device.relative_to(self.root) / "data/Containers/Bundle/Application/fixture/GlassTableUITests-Runner.app/GlassTableUITests-Runner"
        script = self.script(str(relative), f"import time\ntime.sleep({2 * self.LIMIT_SECONDS})\n")
        process = subprocess.Popen([str(script)], start_new_session=True)
        self.addCleanup(self.stop, process)
        return process

    def stop(self, process):
        if process.poll() is None:
            os.killpg(process.pid, signal.SIGKILL)
        process.wait(timeout=self.LIMIT_SECONDS)

    def wait_for(self, condition):
        end = time.monotonic() + self.HANDSHAKE_SECONDS
        while time.monotonic() < end:
            if condition():
                return
            time.sleep(0.01)
        self.fail(self.failure_evidence("controlled subprocess did not reach the expected boundary"))

    def child_wait_for(self, expression):
        return (f"\nimport pathlib, time\nend = time.monotonic() + {self.HANDSHAKE_SECONDS}\n"
                f"while not ({expression}) and time.monotonic() < end: time.sleep(0.01)\n"
                f"assert {expression}, 'fixture handshake did not complete'\n")

    def wait_event(self, name, count=1):
        expression = (f"pathlib.Path({str(self.diagnostics / 'timeline.jsonl')!r}).read_text()"
                      f".count({json.dumps(chr(34) + 'event' + chr(34) + ': ' + chr(34) + name + chr(34))}) >= {count}")
        return self.child_wait_for(expression)

    def assert_not_running(self, pid):
        def stopped():
            result = subprocess.run(["/bin/ps", "-p", str(pid), "-o", "stat="], capture_output=True, text=True)
            return not result.stdout.strip() or result.stdout.strip().startswith("Z")
        self.wait_for(stopped)

    def until_test_ends(self):
        # Never a fixed time: one that ends within a limit would hide a process left running.
        return f"import os, time\nwhile os.path.exists({str(self.root)!r}): time.sleep(0.1)\n"

    def blocking_sampler(self, oversized=False, startup_delay=0):
        self.sampler = self.script("blocking-sampler", f"""
import json, os, pathlib, signal, subprocess, sys, time
signal.signal(signal.SIGTERM, signal.SIG_IGN)
time.sleep({startup_delay!r})
child = subprocess.Popen([sys.executable, '-c', {self.until_test_ends()!r}])
if {oversized!r}:
    pathlib.Path(sys.argv[-1]).write_bytes(b'x' * (2 * 1024 * 1024 + 4096))
record = pathlib.Path({str(self.root / 'sample-pids.json')!r})
pending = record.with_suffix('.tmp')
pending.write_text(json.dumps([os.getpid(), child.pid]))
pending.replace(record)
{self.until_test_ends()}""")

    def run_instrumented(self, body, instrumentation, extra=()):
        command = self.command(body, extra)
        launcher = self.script("instrumented-observer.py", f"""
import sys
sys.path.insert(0, {str(OBSERVER.parent)!r})
import ci_ui_observer as observer
{instrumentation}
sys.exit(observer.main(sys.argv[1:]))
""")
        command[1] = str(launcher)
        return subprocess.run(command, capture_output=True, text=True, timeout=self.LIMIT_SECONDS)

    def test_slow_global_inventory_retries_once_but_host_sample_survives(self):
        slow = self.script("slow-inventory", "import time\ntime.sleep(2)\n")
        body = (f"print({LAUNCH!r}, flush=True)\n" + self.wait_event("capture_inventory_failed")
                + self.wait_event("sample_finish") + "import sys\nsys.exit(29)\n")
        result = self.run_instrumented(body, f"""
original_helper = observer.Observer.helper
def slow_inventory(self, command, kind, timeout, context=None):
    if kind == 'inventory':
        command = [{str(slow)!r}]
        timeout = 0.15
    return original_helper(self, command, kind, timeout, context)
observer.Observer.helper = slow_inventory
""")
        self.assert_exit(result, 29)
        events = self.events()
        self.assertEqual(len([e for e in events if e['event'] == 'capture_inventory_retry']), 1)
        self.assertEqual(len([e for e in events if e['event'] == 'capture_inventory_failed']), 1)
        # Two for the capture, plus a periodic one that waits five seconds after each failure.
        failures = [e for e in events if e['event'] == 'helper_failure' and e['helper_kind'] == 'inventory']
        self.assertLessEqual(len(failures), 3 + events[-1]['elapsed'] // 5)
        sample = next(e for e in events if e['event'] == 'sample_finish')
        self.assertEqual(sample['role'], 'host')
        self.assertTrue(sample['usable'])
        self.assertGreater(sample['retained_bytes'], 0)

    def test_sampler_delayed_file_output_gets_distinct_completion_budget(self):
        self.sampler = self.script("delayed-sampler", """
import pathlib, sys, time
assert sys.argv[2] == '2', 'sampling duration must remain two seconds'
print('Sampling process ' + sys.argv[1] + ' for 2 seconds', flush=True)
time.sleep(5.2)
pathlib.Path(sys.argv[-1]).write_text('symbolicated stack after delayed output')
""")
        command = self.command(f"print({LAUNCH!r}, flush=True)\n" + self.wait_event("sample_finish"))
        index = command.index("--helper-timeout")
        del command[index:index + 2]  # Exercise the production completion deadline.
        result = subprocess.run(command, capture_output=True, text=True, timeout=self.LIMIT_SECONDS)
        self.assert_exit(result, 0)
        sample = next(e for e in self.events() if e['event'] == 'sample_finish')
        self.assertGreater(sample['retained_bytes'] or 0, 0)
        self.assertTrue(sample['usable'])
        self.assertFalse(sample['timed_out'])
        self.assertGreaterEqual(sample['duration'], 5.2)

    def test_sample_bytes_and_nonzero_status_are_both_retained(self):
        self.sampler = self.script("oversized-failing-sampler", """
import pathlib, sys
pathlib.Path(sys.argv[-1]).write_bytes(b'x' * (2 * 1024 * 1024 + 4096))
sys.exit(19)
""")
        result = self.run_command(f"print({LAUNCH!r}, flush=True)\n" + self.wait_event("sample_finish") + "import sys\nsys.exit(31)\n")
        self.assert_exit(result, 31)
        sample = next(e for e in self.events() if e['event'] == 'sample_finish')
        self.assertEqual(sample['returncode'], 19)
        self.assertEqual(sample['retained_bytes'], 2 * 1024 * 1024)
        self.assertFalse(sample['usable'])
        self.assertFalse(sample['output_missing'])
        self.assert_capped_sample()

    def test_normal_completion_preserves_original_output_and_zero(self):
        result = self.run_command("import sys\nprint('original stdout', flush=True)\nprint('original stderr', file=sys.stderr, flush=True)\n")
        self.assert_exit(result, 0)
        self.assertEqual(self.log.read_bytes(), b"original stdout\noriginal stderr\n")
        self.assertFalse(any(e["event"] == "capture" for e in self.events()))

    def test_case_failure_is_reported_before_child_exits(self):
        failed = ("Test Case '-[GlassTableUITests.AccessibilityAuditTests testLessonSummaryWithMilestone]'"
                  " failed (54.272 seconds).")
        passed = "Test Case '-[GlassTableUITests.AccessibilityAuditTests testLessonQuestion]' passed (1.000 seconds)."
        release = self.root / "finish-command"
        body = (f"print({passed!r}, flush=True)\nprint({failed!r}, flush=True)\n"
                + self.child_wait_for(f"pathlib.Path({str(release)!r}).exists()")
                + "import sys\nsys.exit(65)\n")
        with subprocess.Popen(self.command(body), stderr=subprocess.PIPE, text=True) as process:
            try:
                self.assertTrue(select.select([process.stderr], [], [], self.HANDSHAKE_SECONDS)[0],
                                "No failure was printed while the test command was still running")
                self.assertEqual(process.stderr.readline().strip(),
                                 f"UI observer: XCTest failure (run still in progress): {failed}")
                self.assertIsNone(process.poll())
            finally:
                release.touch()
            self.assertEqual(process.wait(timeout=self.LIMIT_SECONDS), 65)
        self.assertEqual(self.log.read_text(), passed + "\n" + failed + "\n")

    def test_nonzero_exit_survives_unavailable_diagnostics(self):
        self.diagnostics.write_text("cannot create a directory here")
        result = self.run_command("import sys\nprint('original failure')\nsys.exit(37)\n")
        self.assert_exit(result, 37)
        self.assertIn("diagnostics unavailable", result.stderr)
        self.assertEqual(self.log.read_text(), "original failure\n")

    def test_pending_launch_samples_owned_host_before_app_exists_despite_warnings(self):
        result = self.run_command(f"""
import sys, time
print({LAUNCH!r}, flush=True)
{self.wait_event("launch_observed")}
print('unrelated Xcode warning', flush=True)
for line in ['    t =     0.02s Setting up automation session',
             '    t =     0.03s Wait for com.michaelju.glasstable to idle']:
    print(line, flush=True)
    time.sleep(0.09)
for _ in range(10):
    print('unrelated Xcode warning', flush=True)
    time.sleep(0.035)
""" + self.wait_event("sample_start") + "sys.exit(23)\n")
        self.assert_exit(result, 23)
        events = self.events()
        captures = [e for e in events if e["event"] == "capture"]
        self.assertEqual([e["reason"] for e in captures], ["pending-launch"])
        host = next(e for e in events if e["event"] == "command_start")["pid"]
        samples = [e for e in events if e["event"] == "sample_start"]
        self.assertEqual([(e["role"], e["identity"]["pid"]) for e in samples], [("host", host)])
        self.assertGreaterEqual(captures[0]["trigger_elapsed"], 0.18)
        self.assertIn("observed_at", captures[0])
        self.assertIn("offset", captures[0])

    def test_postlaunch_control_query_ends_pending_launch(self):
        query = '    t =     0.04s Waiting 15.0s for "answer" Button to exist'
        # One write, so a paused child cannot leave the launch pending without its query.
        result = self.run_command(f"import time\nprint({LAUNCH + chr(10) + query!r}, flush=True)\ntime.sleep(0.35)\n")
        self.assert_exit(result, 0)
        self.assertFalse(any(e["event"] == "capture" for e in self.events()))
        self.assertTrue(any(e["event"] == "launch_boundary" for e in self.events()))

    def test_silent_selected_runner_two_checkpoints_reserve_explicit_budget(self):
        runner = self.external_runner()
        body = self.wait_event("capture", 2)
        for number in range(2):
            body += f"print(\"Test Case 'controlled' started.\", flush=True)\nprint({LAUNCH!r}, flush=True)\n"
            body += self.wait_event("capture", number + 3)
            body += "print(\"Test Case 'controlled' passed.\", flush=True)\n"
        body += self.child_wait_for(f"any(e['event']=='sample_start' and e.get('role')=='runner' for e in __import__('json').loads('[' + ','.join(pathlib.Path({str(self.diagnostics / 'timeline.jsonl')!r}).read_text().splitlines()) + ']'))")
        result = self.run_command(body)
        self.assert_exit(result, 0)
        captures = [e for e in self.events() if e["event"] == "capture"]
        self.assertEqual([e["reason"] for e in captures],
                         ["runner-no-progress", "runner-no-progress", "pending-launch", "pending-launch"])
        self.assertIsNone(runner.poll(), "observed runner is not an owned cancellation target")
        roles = {e["role"] for e in self.events() if e["event"] == "sample_start"}
        self.assertEqual(roles, {"host", "runner"})

    def test_progress_resumption_cancels_second_fallback_checkpoint(self):
        self.external_runner()
        result = self.run_command(self.wait_event("capture") +
            "print(\"Test Case 'resumed' started.\", flush=True)\n" +
            self.wait_event("runner_no_progress_resumed") + "time.sleep(2.1)\n",
            extra=("--second-checkpoint", "2"))
        self.assert_exit(result, 0)
        self.assertEqual(len([e for e in self.events() if e["event"] == "capture"]), 1)

    def test_unrelated_simulator_never_arms_or_is_sampled(self):
        runner = self.external_runner(self.root / "OTHER-SIM")
        # Counted from the first inventory, which a busy machine delivers late.
        result = self.run_command(self.wait_event("host_identity") + "time.sleep(0.65)\n")
        self.assert_exit(result, 0)
        self.assertFalse(any(e["event"] == "capture" for e in self.events()))
        self.assertIsNone(runner.poll())

    def test_runner_disappearance_cancels_second_checkpoint(self):
        runner = self.external_runner()
        result = self.run_command(self.wait_event("capture") +
            f"import os,signal\nos.kill({runner.pid}, signal.SIGTERM)\n" +
            self.wait_event("runner_no_progress_cancelled"),
            extra=("--second-checkpoint", str(self.LIMIT_SECONDS)))
        runner.wait(timeout=self.LIMIT_SECONDS)
        self.assert_exit(result, 0)
        self.assertEqual(len([e for e in self.events() if e["event"] == "capture"]), 1)
        self.assertTrue(any(e["event"] == "runner_no_progress_cancelled" for e in self.events()))

    def test_sample_failure_cannot_replace_test_failure(self):
        self.sampler = self.script("bad-sampler", "import sys\nsys.exit(19)\n")
        expression = f"'sample_finish' in pathlib.Path({str(self.diagnostics / 'timeline.jsonl')!r}).read_text()"
        result = self.run_command(f"import sys\nprint({LAUNCH!r}, flush=True)\n" +
                                  self.child_wait_for(expression) + "sys.exit(31)\n")
        self.assert_exit(result, 31)
        self.assertTrue(any(e["event"] == "sample_finish" and e["returncode"] == 19 for e in self.events()),
                        self.failure_evidence(result.stderr))

    def test_sample_timeout_reaps_only_its_created_group(self):
        self.blocking_sampler(startup_delay=0.5)
        unrelated = self.external_runner(self.root / "OTHER-SIM")
        record = self.root / "sample-pids.json"
        result = self.run_instrumented(f"print({LAUNCH!r}, flush=True)\n" + self.wait_event("sample_finish"), f"""
original_poll = observer.Observer.poll_helpers
def arm_ready_sample(self):
    record = __import__('pathlib').Path({str(record)!r})
    if record.exists() and not getattr(self, 'fixture_timeout_armed', False):
        pid = __import__('json').loads(record.read_text())[0]
        for helper in self.helpers:
            if (helper['kind'] == 'sample' and helper['process'].pid == pid and
                    not helper['stopped'] and helper['process'].poll() is None):
                helper['deadline'] = observer.time.monotonic() + 0.35
                self.fixture_timeout_armed = True
                self.event('fixture_timeout_armed', pid=pid)
                break
    original_poll(self)
observer.Observer.poll_helpers = arm_ready_sample
""")
        evidence = self.failure_evidence(result.stderr)
        self.assertEqual(result.returncode, 0, evidence)
        events = self.events()
        armed = [event for event in events if event["event"] == "fixture_timeout_armed"]
        samples = [event for event in events if event["event"] == "sample_finish"]
        self.assertEqual(len(armed), 1, evidence)
        self.assertEqual(len(samples), 1, evidence)
        self.assertEqual(armed[0]["pid"], json.loads(record.read_text())[0], evidence)
        self.assertGreaterEqual(samples[0]["elapsed"] - armed[0]["elapsed"], 0.35, evidence)
        self.assertTrue(samples[0]["timed_out"], evidence)
        self.assertFalse(samples[0]["interrupted"], evidence)
        self.assert_recorded_processes_stopped(record, evidence)
        self.assertIsNone(unrelated.poll(), evidence)

    def test_original_exit_during_sampling_cleans_sampler_and_preserves_code(self):
        self.exit_during_sample()

    def test_original_exit_caps_interrupted_oversized_sample(self):
        self.exit_during_sample(oversized=True)
        self.assert_capped_sample()

    def assert_capped_sample(self):
        paths = list(self.diagnostics.rglob("*.sample.txt"))
        self.assertEqual(len(paths), 1)
        self.assertEqual(paths[0].stat().st_size, 2 * 1024 * 1024)
        with paths[0].open("rb") as handle:
            self.assertEqual(handle.read(32), b"x" * 32)

    def exit_during_sample(self, oversized=False):
        self.blocking_sampler(oversized=oversized, startup_delay=0.5)
        expression = f"pathlib.Path({str(self.root / 'sample-pids.json')!r}).exists()"
        result = self.run_command(f"import sys\nprint({LAUNCH!r}, flush=True)\n" +
                                  self.child_wait_for(expression) + "sys.exit(41)\n")
        evidence = self.failure_evidence(result.stderr)
        self.assertEqual(result.returncode, 41, evidence)
        self.assert_interrupted_sample(evidence)
        self.assertTrue(any(event["event"] == "command_exit" and
                            event["original_returncode"] == 41 for event in self.events()), evidence)
        self.assert_recorded_processes_stopped(self.root / "sample-pids.json", evidence)

    def test_observer_exception_cleans_active_sampler_and_keeps_command_result(self):
        self.blocking_sampler(startup_delay=0.5)
        original = self.command(f"import sys\nprint({LAUNCH!r}, flush=True)\n" +
                                self.wait_event("observer_error") + "sys.exit(43)\n")
        launcher = self.script("observer-fault.py", f"""
import sys
sys.path.insert(0, {str(OBSERVER.parent)!r})
import ci_ui_observer as observer
original = observer.Observer.poll_helpers
def fail_during_sample(self):
    original(self)
    if __import__('pathlib').Path({str(self.root / 'sample-pids.json')!r}).exists():
        raise RuntimeError('controlled observer exception')
observer.Observer.poll_helpers = fail_during_sample
sys.exit(observer.main(sys.argv[1:]))
""")
        original[1] = str(launcher)
        result = subprocess.run(original, capture_output=True, text=True, timeout=self.LIMIT_SECONDS)
        evidence = self.failure_evidence(result.stderr)
        self.assertEqual(result.returncode, 43, evidence)
        self.assertIn("controlled observer exception", result.stderr, evidence)
        self.assertTrue(any(e["event"] == "observer_error" for e in self.events()), evidence)
        self.assert_interrupted_sample(evidence)
        self.assert_recorded_processes_stopped(self.root / "sample-pids.json", evidence)

    def test_cancellation_interrupts_blocked_sample_and_owned_command_group(self):
        self.cancel_during_sample()

    def test_cancellation_caps_interrupted_oversized_sample(self):
        self.cancel_during_sample(oversized=True)
        self.assert_capped_sample()

    def cancel_during_sample(self, oversized=False):
        self.blocking_sampler(oversized=oversized, startup_delay=0.5)
        unrelated = self.external_runner(self.root / "OTHER-SIM")
        command = self.command(f"""
import json, os, pathlib, signal, subprocess, sys, time
signal.signal(signal.SIGTERM, signal.SIG_IGN)
child = subprocess.Popen([sys.executable, '-c', {self.until_test_ends()!r}])
pathlib.Path({str(self.root / 'original-pids.json')!r}).write_text(json.dumps([os.getpid(), child.pid]))
print({LAUNCH!r}, flush=True)
{self.until_test_ends()}""")
        process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        self.addCleanup(lambda: process.poll() is None and process.kill())
        self.wait_for(lambda: (self.root / "sample-pids.json").exists())
        process.send_signal(signal.SIGTERM)
        _, stderr = process.communicate(timeout=self.LIMIT_SECONDS)
        evidence = self.failure_evidence(stderr)
        self.assertEqual(process.returncode, 143, evidence)
        self.assertTrue(any(e["event"] == "cancel" for e in self.events()), evidence)
        self.assert_interrupted_sample(evidence)
        for name in ("sample-pids.json", "original-pids.json"):
            self.assert_recorded_processes_stopped(self.root / name, evidence)
        self.assertIsNone(unrelated.poll(), evidence)

    def test_completed_sampler_leader_cannot_leave_a_descendant_behind(self):
        self.sampler = self.script("exiting-sampler", f"""
import json, os, pathlib, subprocess, sys
child = subprocess.Popen([sys.executable, '-c', {self.until_test_ends()!r}])
pathlib.Path({str(self.root / 'sample-pids.json')!r}).write_text(json.dumps([os.getpid(), child.pid]))
""")
        expression = f"'sample_finish' in pathlib.Path({str(self.diagnostics / 'timeline.jsonl')!r}).read_text()"
        result = self.run_command(f"print({LAUNCH!r}, flush=True)\n" + self.child_wait_for(expression))
        self.assert_exit(result, 0)
        for pid in json.loads((self.root / "sample-pids.json").read_text()):
            self.assert_not_running(pid)

    def test_long_unterminated_output_is_bounded_without_changing_log_or_offsets(self):
        timeline = str(self.diagnostics / "timeline.jsonl")
        partial_seen = f"'log_line_truncated' in pathlib.Path({timeline!r}).read_text()"
        sample_done = f"'sample_finish' in pathlib.Path({timeline!r}).read_text()"
        result = self.run_command("import sys\nsys.stdout.write('x' * 32768)\nsys.stdout.flush()\n" +
            self.child_wait_for(partial_seen) + f"print()\nprint({LAUNCH!r}, flush=True)\n" +
            self.child_wait_for(sample_done))
        self.assert_exit(result, 0)
        self.assertEqual(self.log.read_bytes(), b"x" * 32768 + b"\n" + LAUNCH.encode() + b"\n")
        launch = next(e for e in self.events() if e["event"] == "launch_observed")
        self.assertEqual(launch["offset"], 32769)
        self.assertTrue(any(e["event"] == "log_line_truncated" and e["retained_bytes"] == 16384
                            for e in self.events()))


class ProviderCaptureTests(unittest.TestCase):
    # The short launcher execs the selected Xcode binary without changing PID/start.
    INITIAL = "2159 2158 Wed Oct 21 15:36:17 2026 xcodebuild -project GlassTable.xcodeproj"
    EXECUTED = "2159 2158 Wed Oct 21 15:36:17 2026 /Applications/Xcode_26.3.0.app/Contents/Developer/usr/bin/xcodebuild -project GlassTable.xcodeproj"

    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.device = self.root / "SELECTED-SIM"
        self.observer = observer.Observer(SimpleNamespace(device_path=self.device, sampler="sample",
            sample_seconds=2, helper_timeout=30, control_timeout=5, diagnostics=str(self.root)))
        self.observer.timeline = io.StringIO()
        self.observer.child = SimpleNamespace(pid=2159, poll=lambda: None)
        self.observer.helper = Mock()
        self.observer.metadata = Mock()

    def test_provider_exec_transition_keeps_owned_host_capture(self):
        self.observer.inventory(self.INITIAL, None)
        self.observer.capture("pending-launch", time.monotonic())
        self.observer.inventory(self.EXECUTED, self.root)
        hosts = [t for t in self.observer.sample_queue if t["role"] == "host"]
        self.assertEqual(len(hosts), 1, self.observer.timeline.getvalue())
        self.observer.verify_sample(self.EXECUTED, hosts[0])
        self.assertEqual(self.observer.helper.call_args.args[1:3], ("sample", 30))
        self.assertIn("Xcode_26.3.0", json.loads(self.observer.timeline.getvalue().splitlines()[-1])["identity"]["command"])

    def test_capture_queues_host_before_global_inventory_returns(self):
        self.observer.capture("pending-launch", time.monotonic())
        self.assertEqual([t["role"] for t in self.observer.sample_queue], ["host"])
        self.assertEqual(self.observer.helper.call_args.args[1], "inventory")
        observer.Observer.helper(self.observer, ["/bin/sleep", "600"], "inventory", 600, self.root)
        self.addCleanup(self.observer.clean_helpers)
        self.observer.poll_helpers()
        self.assertEqual(self.observer.helper.call_args.args[1], "verify_sample",
                         "the running inventory must not hold back the host")

    def test_first_inventory_without_the_runner_cancels_the_checkpoint(self):
        runner = self.device / "data/Containers/Bundle/Application/fixture/GlassTableUITests-Runner.app/GlassTableUITests-Runner"
        self.observer.inventory(f"{self.INITIAL}\n99 88 Wed Oct 21 15:36:17 2026 {runner}", None)
        self.assertIsNotNone(self.observer.fallback)
        self.observer.inventory(self.INITIAL, None)
        self.assertIsNone(self.observer.fallback)

    def test_owned_host_disappearance_or_reused_pid_never_samples(self):
        self.observer.inventory(self.INITIAL, None)
        task = dict(role="host", identity=self.observer.host_identity, directory=self.root, queued_at=time.monotonic())
        for output in ("", self.EXECUTED.replace("15:36:17", "15:36:18"),
                       self.EXECUTED.replace("2159 2158", "2159 9999")):
            with self.subTest(output=output):
                self.observer.verify_sample(output, task)
                self.observer.helper.assert_not_called()

    def test_exited_owned_host_never_samples_even_if_ps_still_reports_it(self):
        self.observer.inventory(self.INITIAL, None)
        self.observer.child.poll = lambda: 0
        self.observer.verify_sample(self.INITIAL, dict(role="host", identity=self.observer.host_identity,
            directory=self.root, queued_at=time.monotonic()))
        self.observer.helper.assert_not_called()

    def test_default_sample_completion_and_control_budgets_are_separate(self):
        with patch.object(observer, "Observer") as observer_type:
            observer_type.return_value.run.return_value = 0
            observer.main(["--simulator", "SIM", "--log", "log", "--diagnostics", "diagnostics", "--", "true"])
        args = observer_type.call_args.args[0]
        self.assertEqual((args.sample_seconds, args.helper_timeout, args.control_timeout), (2, 30, 5))

    def test_external_process_still_requires_current_executable_and_simulator_scope(self):
        command = str(self.device / "data/Containers/Bundle/Application/fixture/GlassTable.app/GlassTable")
        line = "99 88 Wed Oct 21 15:36:17 2026 " + command
        expected = observer.identities(line)[99]
        task = dict(role="app", identity=expected, directory=self.root, queued_at=time.monotonic())
        for output in ("", line.replace("15:36:17", "15:36:18"),
                       line.replace("SELECTED-SIM", "OTHER-SIM"), line + " changed-arguments"):
            with self.subTest(output=output):
                self.observer.verify_sample(output, task)
                self.observer.helper.assert_not_called()


if __name__ == "__main__":
    unittest.main()
