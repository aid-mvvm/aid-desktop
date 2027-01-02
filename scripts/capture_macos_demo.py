#!/usr/bin/env python3
from __future__ import annotations

import argparse
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from typing import Any, Optional

sys.path.insert(0, str(Path(__file__).resolve().parent))

import macos_demo_media

FRAMEWORK_COMMIT = "207c33a69f76c899d7dfdc498fba3ef1373d9de8"
FRAMEWORK_URL = "https://github.com/aid-mvvm/aid-mvvm.git"
IOS_COMMIT = "b97c139897b861d8c3e6e0f114ba67570f4c1437"
IOS_URL = "https://github.com/aid-mvvm/aid-ios.git"
REQUIRED_TOOLS = ["git", "cargo", "rustup", "xcodebuild", "xcrun", "swiftc", "screencapture", "ffmpeg", "ffprobe"]
UI_TEST_TIMEOUT_SECONDS = 900
VIDEO_STOP_TIMEOUT_SECONDS = 30
EXPECTED_SCENE_COUNT = 13


class CaptureError(RuntimeError):
    pass


def _is_relative_to(path: Path, parent: Path) -> bool:
    try:
        return path.is_relative_to(parent)
    except AttributeError:
        try:
            return os.path.commonpath([str(path), str(parent)]) == str(parent)
        except ValueError:
            return False


def _run_checked(command: list[str], cwd: Optional[Path] = None, env: Optional[dict[str, str]] = None, log_path: Optional[Path] = None) -> subprocess.CompletedProcess[str]:
    try:
        result = subprocess.run(command, cwd=str(cwd) if cwd is not None else None, env=env, check=True, capture_output=True, text=True)
    except FileNotFoundError as exc:
        raise CaptureError(f"required command not found: {command[0]}") from exc
    except subprocess.CalledProcessError as exc:
        if log_path is not None:
            try:
                log_path.parent.mkdir(parents=True, exist_ok=True)
                log_path.write_text(f"{exc.stdout or ''}{exc.stderr or ''}", encoding="utf-8")
            except OSError:
                pass
        details = [part.strip() for part in (exc.stdout or "", exc.stderr or "") if part.strip()]
        message = f"command failed: {' '.join(command)}"
        if details:
            message = f"{message}: {'\n'.join(details)}"
        raise CaptureError(message) from exc
    if log_path is not None:
        try:
            log_path.parent.mkdir(parents=True, exist_ok=True)
            log_path.write_text(f"{result.stdout or ''}{result.stderr or ''}", encoding="utf-8")
        except OSError:
            pass
    return result


def _run_build(command: list[str], cwd: Optional[Path] = None, log_path: Optional[Path] = None) -> None:
    try:
        result = subprocess.run(command, cwd=str(cwd) if cwd is not None else None, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, check=False)
    except FileNotFoundError as exc:
        raise CaptureError(f"required command not found: {command[0]}") from exc
    output = result.stdout or ""
    if log_path is not None:
        try:
            log_path.parent.mkdir(parents=True, exist_ok=True)
            log_path.write_text(output, encoding="utf-8")
        except OSError:
            pass
    if result.returncode != 0:
        lines = output.splitlines()
        for line in [line for line in lines if any(marker in line for marker in ("error:", "warning:", "failed", "incompatible"))][:60]:
            print(line, file=sys.stderr)
        if lines:
            print("\n".join(lines[-20:]), file=sys.stderr)
        if log_path is not None:
            print(f"build log: {log_path}", file=sys.stderr)
        message = f"build failed with exit code {result.returncode}: {' '.join(command)}"
        if log_path is not None:
            message = f"{message} (see {log_path})"
        raise CaptureError(message)


def _git_head(path: Path) -> str:
    return _run_checked(["git", "-C", str(path), "rev-parse", "HEAD"]).stdout.strip()


def _resolve_checkout(repo_root: Path, explicit_dir: Optional[str], env_name: str, default_name: str, url: str, commit: str) -> tuple[Path, bool]:
    if explicit_dir:
        return Path(explicit_dir).expanduser().resolve(), False
    env_dir = os.environ.get(env_name)
    if env_dir:
        return Path(env_dir).expanduser().resolve(), False
    default_dir = (repo_root / ".generated" / default_name).resolve()
    if default_dir.exists():
        return default_dir, False
    default_dir.parent.mkdir(parents=True, exist_ok=True)
    _run_checked(["git", "clone", url, str(default_dir)], cwd=repo_root)
    _run_checked(["git", "-C", str(default_dir), "checkout", commit])
    return default_dir, True


def _verify_framework(repo_root: Path, framework_dir: Path) -> str:
    if not framework_dir.is_dir():
        raise CaptureError(f"framework directory not found: {framework_dir}")
    head = _git_head(framework_dir)
    if head != FRAMEWORK_COMMIT:
        raise CaptureError(f"framework commit {head} does not match pinned commit {FRAMEWORK_COMMIT}")
    pairs = [
        (repo_root / "fixtures" / "demo" / "demo_tour.json", framework_dir / "samples" / "sample-client-core" / "fixtures" / "demo" / "demo_tour.json"),
        (repo_root / "scripts" / "validate_demo_media.py", framework_dir / "samples" / "sample-client-core" / "scripts" / "validate_demo_media.py"),
    ]
    for local_path, framework_path in pairs:
        if not local_path.is_file():
            raise CaptureError(f"required file not found: {local_path}")
        if not framework_path.is_file():
            raise CaptureError(f"required framework file not found: {framework_path}")
        if local_path.read_bytes() != framework_path.read_bytes():
            raise CaptureError(f"file differs from framework copy: {local_path}")
    return head


def _verify_ios(ios_dir: Path) -> str:
    if not ios_dir.is_dir():
        raise CaptureError(f"aid-ios directory not found: {ios_dir}")
    head = _git_head(ios_dir)
    if head != IOS_COMMIT:
        raise CaptureError(f"aid-ios commit {head} does not match pinned commit {IOS_COMMIT}")
    return head


def _prepare_output_dir(output_dir: Path, repo_root: Path) -> None:
    home = Path.home().resolve()
    if output_dir == repo_root or output_dir == home or output_dir == Path(output_dir.anchor) or _is_relative_to(repo_root, output_dir) or _is_relative_to(home, output_dir):
        raise CaptureError(f"refusing to use unsafe output directory: {output_dir}")
    if output_dir.exists() and not output_dir.is_dir():
        raise CaptureError(f"output path exists and is not a directory: {output_dir}")
    marker = output_dir / ".aid-demo-capture"
    if output_dir.is_dir() and any(output_dir.iterdir()):
        if not marker.is_file():
            raise CaptureError(f"output directory is not empty and has no .aid-demo-capture marker: {output_dir}")
        for stale in list(output_dir.glob("macos-*.png")) + [output_dir / macos_demo_media.VIDEO_FILENAME, output_dir / "manifest.json"]:
            try:
                if stale.is_file() or stale.is_symlink():
                    stale.unlink()
            except OSError as exc:
                raise CaptureError(f"cannot clear stale output file {stale}: {exc}") from exc
    output_dir.mkdir(parents=True, exist_ok=True)
    marker.write_text("", encoding="utf-8")


def _expected_screenshots(tour: dict[str, Any], theme: str) -> list[str]:
    return [macos_demo_media.screenshot_name(scene["id"], checkpoint["id"], theme) for scene in macos_demo_media.macos_scenes(tour) for checkpoint in scene["checkpoints"]]


def _set_appearance(dark: bool) -> None:
    value = "true" if dark else "false"
    _run_checked(["osascript", "-e", f'tell application "System Events" to tell appearance preferences to set dark mode to {value}'])


def _stop_process(process: Optional[subprocess.Popen[Any]], timeout: float = 5.0) -> None:
    if process is None or process.poll() is not None:
        return
    try:
        process.send_signal(signal.SIGINT)
    except OSError:
        pass
    try:
        process.wait(timeout=timeout)
    except subprocess.TimeoutExpired:
        try:
            process.terminate()
        except OSError:
            pass
        try:
            process.wait(timeout=5.0)
        except subprocess.TimeoutExpired:
            try:
                process.kill()
            except OSError:
                pass


def _remove_stale_xcresult(diagnostics_dir: Path, mode: str) -> None:
    path = diagnostics_dir / f"{mode}.xcresult"
    if path.is_dir():
        shutil.rmtree(path)
    elif path.exists():
        path.unlink()


def _find_app(derived_data: Path) -> Path:
    candidates = sorted((derived_data / "Build" / "Products").glob("**/DesktopItemsSampleApp.app"))
    if not candidates:
        raise CaptureError(f"DesktopItemsSampleApp.app not found under {derived_data / 'Build' / 'Products'}")
    return candidates[0]


def _window_id(helper: Path) -> int:
    result = _run_checked([str(helper), "DesktopItemsSampleApp"])
    try:
        return int(result.stdout.strip().splitlines()[-1])
    except (ValueError, IndexError) as exc:
        raise CaptureError(f"invalid window id output: {result.stdout!r}") from exc


def _run_capture(args: argparse.Namespace) -> int:
    repo_root = Path(__file__).resolve().parent.parent
    output_dir = Path(args.output_dir).expanduser().resolve() if args.output_dir else (repo_root / "demo-capture").resolve()
    diagnostics_dir = Path(args.diagnostics_dir).expanduser().resolve() if args.diagnostics_dir else (repo_root / ".generated" / "macos-capture-diagnostics").resolve()
    if sys.platform != "darwin":
        raise CaptureError("this script requires macOS")
    missing = [tool for tool in REQUIRED_TOOLS if shutil.which(tool) is None]
    if missing:
        raise CaptureError(f"missing required tool(s): {', '.join(missing)}")
    framework_dir, _ = _resolve_checkout(repo_root, args.aid_mvvm_dir, "AID_MVVM_DIR", "aid-mvvm", FRAMEWORK_URL, FRAMEWORK_COMMIT)
    framework_commit = _verify_framework(repo_root, framework_dir)
    ios_dir, _ = _resolve_checkout(repo_root, args.aid_ios_dir, "AID_IOS_DIR", "aid-ios", IOS_URL, IOS_COMMIT)
    _verify_ios(ios_dir)
    capturing_commit = _git_head(repo_root)
    _prepare_output_dir(output_dir, repo_root)
    generated_dir = repo_root / ".generated"
    generated_dir.mkdir(parents=True, exist_ok=True)
    work_dir = Path(tempfile.mkdtemp(prefix="macos-capture-", dir=str(generated_dir)))
    recording_process: Optional[subprocess.Popen[Any]] = None
    recording_path = work_dir / "recording.mov"
    video_started = False

    def _cleanup() -> None:
        nonlocal recording_process
        if recording_process is not None and recording_process.poll() is None:
            _stop_process(recording_process, timeout=5.0)
        recording_process = None
        if work_dir.is_dir() and _is_relative_to(work_dir, generated_dir) and work_dir != generated_dir:
            shutil.rmtree(work_dir, ignore_errors=True)

    try:
        _run_checked(["bash", str(repo_root / "scripts" / "generate-sample-bindings.sh"), "--aid-ios-dir", str(ios_dir), "--aid-mvvm-dir", str(framework_dir)], cwd=repo_root)
        project_result = _run_checked(["python3", str(repo_root / "scripts" / "generate_macos_project.py")], cwd=repo_root)
        project_lines = [line.strip() for line in project_result.stdout.splitlines() if line.strip()]
        if not project_lines:
            raise CaptureError("generate_macos_project.py produced no project path")
        project_path = Path(project_lines[-1])
        if not project_path.is_absolute():
            project_path = (repo_root / project_path).resolve()
        derived_data = work_dir / "DerivedData"
        arch = subprocess.check_output(["uname", "-m"], text=True).strip()
        if not arch:
            raise CaptureError("uname -m returned an empty architecture")
        destination = f"platform=macOS,arch={arch}"
        diagnostics_dir.mkdir(parents=True, exist_ok=True)
        build_log_path = diagnostics_dir / "build.log"
        _run_build(["xcodebuild", "build-for-testing", "-project", str(project_path), "-scheme", "DesktopItemsSampleApp", "-destination", destination, "-derivedDataPath", str(derived_data), "CODE_SIGNING_ALLOWED=NO", f"ARCHS={arch}", "ONLY_ACTIVE_ARCH=YES"], cwd=repo_root, log_path=build_log_path)
        helper_path = work_dir / "macos_window_id"
        _run_checked(["swiftc", str(repo_root / "scripts" / "macos_window_id.swift"), "-o", str(helper_path)], cwd=repo_root)
        tour_path = repo_root / "fixtures" / "demo" / "demo_tour.json"
        tour = json.loads(tour_path.read_text(encoding="utf-8"))
        expected_scene_ids = [scene["id"] for scene in macos_demo_media.macos_scenes(tour)]
        if len(expected_scene_ids) != EXPECTED_SCENE_COUNT:
            raise CaptureError(f"expected {EXPECTED_SCENE_COUNT} macOS scenes, found {len(expected_scene_ids)}")
        expected_by_mode = {"light": _expected_screenshots(tour, "light"), "dark": _expected_screenshots(tour, "dark"), "video": []}

        def _write_response(response_path: Path, request_id: Any, ok: bool, error: Optional[str]) -> None:
            payload: dict[str, Any] = {"id": request_id, "ok": ok}
            if not ok:
                payload["error"] = error or "unknown error"
            temporary_path = response_path.with_name(".host-response.json.tmp")
            with open(temporary_path, "w", encoding="utf-8") as handle:
                handle.write(json.dumps(payload, sort_keys=True) + "\n")
                handle.flush()
                os.fsync(handle.fileno())
            os.replace(temporary_path, response_path)

        def _handle_request(request_path: Path, response_path: Path, mode: str) -> None:
            nonlocal recording_process, video_started
            try:
                request = json.loads(request_path.read_text(encoding="utf-8"))
            except Exception as exc:
                try:
                    request_path.unlink(missing_ok=True)
                except OSError:
                    pass
                _write_response(response_path, None, False, str(exc))
                return
            request_id = request.get("id") if isinstance(request, dict) else None
            try:
                request_path.unlink(missing_ok=True)
            except OSError:
                pass
            try:
                action = request.get("action") if isinstance(request, dict) else None
                if action == "screenshot":
                    if mode == "video":
                        raise CaptureError("screenshot not allowed in video mode")
                    filename = request.get("filename")
                    if filename not in expected_by_mode.get(mode, []):
                        raise CaptureError(f"unexpected screenshot filename: {filename}")
                    destination_path = output_dir / str(filename)
                    destination_path.parent.mkdir(parents=True, exist_ok=True)
                    _run_checked(["screencapture", "-x", "-o", "-l", str(_window_id(helper_path)), str(destination_path)])
                    macos_demo_media.png_dimensions(destination_path)
                elif action == "deeplink":
                    url = request.get("url")
                    if not isinstance(url, str) or not url.startswith("aid://"):
                        raise CaptureError(f"invalid deeplink url: {url}")
                    _run_checked(["open", "-a", str(_find_app(derived_data)), url])
                elif action == "video-start":
                    if mode != "video":
                        raise CaptureError("video-start only allowed in video mode")
                    if video_started:
                        raise CaptureError("video recording already started")
                    video_started = True
                    recording_process = subprocess.Popen(["screencapture", "-v", "-o", "-l", str(_window_id(helper_path)), str(recording_path)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                    time.sleep(1.0)
                    if recording_process.poll() is not None:
                        raise CaptureError("video recording exited early")
                elif action == "video-end":
                    if recording_process is None:
                        raise CaptureError("no video recording is running")
                    process_to_stop = recording_process
                    recording_process = None
                    try:
                        process_to_stop.send_signal(signal.SIGINT)
                    except OSError:
                        pass
                    try:
                        process_to_stop.wait(timeout=VIDEO_STOP_TIMEOUT_SECONDS)
                    except subprocess.TimeoutExpired:
                        try:
                            process_to_stop.terminate()
                        except OSError:
                            pass
                        try:
                            process_to_stop.wait(timeout=5.0)
                        except subprocess.TimeoutExpired:
                            try:
                                process_to_stop.kill()
                            except OSError:
                                pass
                    if not recording_path.is_file():
                        raise CaptureError(f"recording file missing: {recording_path}")
                else:
                    raise CaptureError(f"unknown action: {action}")
                _write_response(response_path, request_id, True, None)
            except Exception as exc:
                _write_response(response_path, request_id, False, str(exc))

        for mode in ("light", "dark", "video"):
            _set_appearance(mode == "dark")
            control_dir = work_dir / f"control-{mode}"
            if control_dir.exists():
                shutil.rmtree(control_dir)
            control_dir.mkdir(parents=True, exist_ok=True)
            diagnostics_dir.mkdir(parents=True, exist_ok=True)
            _remove_stale_xcresult(diagnostics_dir, mode)
            log_path = diagnostics_dir / f"{mode}.log"
            test_env = os.environ.copy()
            test_env["TEST_RUNNER_AID_DEMO_CONTROL_DIR"] = str(control_dir)
            test_env["TEST_RUNNER_AID_DEMO_MODE"] = mode
            test_command = ["xcodebuild", "test-without-building", "-project", str(project_path), "-scheme", "DesktopItemsSampleApp", "-destination", destination, "-derivedDataPath", str(derived_data), "CODE_SIGNING_ALLOWED=NO", f"ARCHS={arch}", "ONLY_ACTIVE_ARCH=YES", "-parallel-testing-enabled", "NO", "-only-testing:DesktopItemsSampleAppUITests/DemoTourUITests/testDemoTourVisitsEverySceneAndCheckpoint", "-resultBundlePath", str(diagnostics_dir / f"{mode}.xcresult")]
            request_path = control_dir / "host-request.json"
            response_path = control_dir / "host-response.json"
            process: Optional[subprocess.Popen[Any]] = None
            try:
                with open(log_path, "w", encoding="utf-8") as log_handle:
                    process = subprocess.Popen(test_command, stdout=log_handle, stderr=subprocess.STDOUT, env=test_env, cwd=str(repo_root))
                    started_at = time.monotonic()
                    while process.poll() is None:
                        if time.monotonic() - started_at > UI_TEST_TIMEOUT_SECONDS:
                            _stop_process(process, timeout=5.0)
                            raise CaptureError(f"UI test timed out after 15 minutes: {mode}")
                        if request_path.is_file():
                            _handle_request(request_path, response_path, mode)
                        time.sleep(0.1)
            except CaptureError:
                raise
            except Exception as exc:
                if process is not None and process.poll() is None:
                    _stop_process(process, timeout=5.0)
                raise CaptureError(f"failed to run UI test for mode {mode}: {exc}") from exc
            finally:
                if process is not None and process.poll() is None:
                    _stop_process(process, timeout=5.0)
                if recording_process is not None and recording_process.poll() is None:
                    _stop_process(recording_process, timeout=5.0)
                    recording_process = None
            if process is not None and process.returncode != 0:
                try:
                    lines = log_path.read_text(encoding="utf-8", errors="ignore").splitlines()
                except OSError:
                    lines = []
                for line in lines[-20:]:
                    print(line, file=sys.stderr)
                for line in [line for line in lines if any(marker in line for marker in ("error:", "failed", "XCTAssert", "TourError"))][:60]:
                    print(line, file=sys.stderr)
                for kind in ("summary", "tests"):
                    try:
                        result = subprocess.run(["xcrun", "xcresulttool", "get", "test-results", kind, "--path", str(diagnostics_dir / f"{mode}.xcresult")], capture_output=True, text=True, timeout=60)
                        if result.stdout:
                            print(result.stdout, file=sys.stderr)
                        if result.stderr:
                            print(result.stderr, file=sys.stderr)
                        (diagnostics_dir / f"{mode}-{kind}.json").write_text(result.stdout, encoding="utf-8")
                    except Exception as exc:
                        print(f"warning: failed to extract xcresult {kind} for mode {mode}: {exc}", file=sys.stderr)
                try:
                    status_source = control_dir / "status.json"
                    if status_source.is_file():
                        shutil.copy2(status_source, diagnostics_dir / f"{mode}-status.json")
                        print(status_source.read_text(encoding="utf-8", errors="ignore"), file=sys.stderr)
                except Exception as exc:
                    print(f"warning: failed to copy status.json for mode {mode}: {exc}", file=sys.stderr)
                try:
                    subprocess.run(["screencapture", "-x", str(diagnostics_dir / f"{mode}-failure.png")], timeout=30, capture_output=True)
                except Exception:
                    pass
                raise CaptureError(f"UI test failed for mode {mode} (exit code {process.returncode})")
            completed_path = control_dir / f"completed-{mode}.json"
            if not completed_path.is_file():
                raise CaptureError(f"missing completed file: {completed_path}")
            completed = json.loads(completed_path.read_text(encoding="utf-8"))
            if not isinstance(completed, dict):
                raise CaptureError(f"invalid completed file: {completed_path}")
            completed_scenes = completed.get("scenes", [])
            if not isinstance(completed_scenes, list) or set(completed_scenes) != set(expected_scene_ids) or len(completed_scenes) != len(expected_scene_ids):
                raise CaptureError(f"completed scenes do not match expected macOS scenes for mode {mode}")
            if mode in ("light", "dark"):
                completed_screenshots = completed.get("screenshots", [])
                expected = expected_by_mode[mode]
                if not isinstance(completed_screenshots, list) or set(completed_screenshots) != set(expected) or len(completed_screenshots) != len(expected):
                    raise CaptureError(f"completed screenshots do not match expected screenshots for mode {mode}")
            status_path = control_dir / "status.json"
            if status_path.is_file():
                status = json.loads(status_path.read_text(encoding="utf-8"))
                if isinstance(status, dict) and status.get("error"):
                    raise CaptureError(f"app reported error in {mode} mode: {status['error']}")
                if isinstance(status, dict) and status.get("status") == "error":
                    raise CaptureError(f"app reported error status in {mode} mode")
        _set_appearance(False)
        if not recording_path.is_file():
            raise CaptureError(f"recording file missing: {recording_path}")
        macos_demo_media.convert_video(recording_path, output_dir / macos_demo_media.VIDEO_FILENAME)
        manifest = macos_demo_media.build_manifest(tour, output_dir, framework_commit, capturing_commit)
        dimensions: set[tuple[int, int]] = set()
        for entry in manifest.get("screenshots", []):
            for theme in ("light", "dark"):
                if theme in entry:
                    dimensions.add((entry[theme]["width"], entry[theme]["height"]))
        if len(dimensions) != 1:
            raise CaptureError(f"screenshots have differing dimensions: {sorted(dimensions)}")
        print(output_dir)
        print(f"{len(manifest.get('screenshots', []))} screenshots")
        return 0
    finally:
        try:
            _set_appearance(False)
        except Exception:
            pass
        _cleanup()


def _handle_sigterm(signum: int, frame: Any) -> None:
    raise CaptureError("terminated by SIGTERM")


def main(argv: Optional[list[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Capture the macOS demo tour.")
    parser.add_argument("--aid-mvvm-dir", default=None, help="Path to the aid-mvvm repository (or set AID_MVVM_DIR).")
    parser.add_argument("--aid-ios-dir", default=None, help="Path to the aid-ios repository (or set AID_IOS_DIR).")
    parser.add_argument("--output-dir", default=None, help="Output directory (default: <repo>/demo-capture).")
    parser.add_argument("--diagnostics-dir", default=None, help="Diagnostics directory (default: <repo>/.generated/macos-capture-diagnostics).")
    args = parser.parse_args(argv)
    try:
        signal.signal(signal.SIGTERM, _handle_sigterm)
    except (ValueError, OSError):
        pass
    try:
        return _run_capture(args)
    except KeyboardInterrupt:
        print("error: interrupted", file=sys.stderr)
        return 1
    except CaptureError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1
    except Exception as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
