import contextlib
import importlib.machinery
import importlib.util
import io
import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest
from unittest import mock
from urllib.parse import unquote, urlparse


ROOT = Path(__file__).resolve().parents[1]


def load_script(name):
    loader = importlib.machinery.SourceFileLoader(
        name, str(ROOT / "home/.local/bin" / name)
    )
    spec = importlib.util.spec_from_loader(name, loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


image_open = load_script("yazi-image-open")
download = load_script("lenovo-image")


class TerminalTests(unittest.TestCase):
    def test_preserves_terminal_identity(self):
        config = (ROOT / "home/.zshrc").read_text()
        term_line = next(line for line in config.splitlines() if line.startswith("export TERM="))
        for term in ("xterm-kitty", "tmux-256color", "xterm-256color", ""):
            env = dict(os.environ, TERM=term)
            actual = subprocess.check_output(
                ["/bin/zsh", "-fc", term_line + '; printf %s "$TERM"'], env=env, text=True
            )
            self.assertEqual(actual, term or "xterm-256color")


class ImageOpenTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.path = Path(self.temp.name) / '图片 with spaces #?[x]".png'
        self.path.write_bytes(b"image")

    def test_ssh_uses_stream_and_holds(self):
        with mock.patch.dict(os.environ, {"SSH_CONNECTION": "remote"}, clear=True), \
                mock.patch.object(image_open.subprocess, "call", return_value=0) as call:
            self.assertEqual(image_open.main([str(self.path)]), 0)
        self.assertEqual(call.call_args.args[0], [
            "kitten", "icat", "--stdin=no", "--transfer-mode=stream",
            "--fit=both", "--hold", "--", str(self.path),
        ])

    def test_mac_opens_preview_without_streaming(self):
        with mock.patch.dict(os.environ, {}, clear=True), \
                mock.patch.object(image_open.sys, "platform", "darwin"), \
                mock.patch.object(image_open.subprocess, "call", return_value=0) as call:
            self.assertEqual(image_open.main([str(self.path)]), 0)
        self.assertEqual(call.call_args.args[0], ["open", "-a", "Preview", "--", str(self.path)])

    def test_linux_desktop_retains_xdg_open(self):
        with mock.patch.dict(os.environ, {}, clear=True), \
                mock.patch.object(image_open.sys, "platform", "linux"), \
                mock.patch.object(image_open.subprocess, "call", return_value=0) as call:
            self.assertEqual(image_open.main([str(self.path)]), 0)
        self.assertEqual(call.call_args.args[0], ["xdg-open", str(self.path)])

    def test_link_roundtrips_special_characters(self):
        output = io.StringIO()
        with mock.patch.dict(os.environ, {"SSH_TTY": "/dev/pts/1"}, clear=True), \
                mock.patch.object(image_open.sys.stdin, "isatty", return_value=False), \
                contextlib.redirect_stdout(output):
            self.assertEqual(image_open.main(["--local-link", str(self.path)]), 0)
        url = output.getvalue().split("\033]8;;", 1)[1].split("\033\\", 1)[0]
        self.assertEqual(urlparse(url).hostname, "lenovo-shell")
        self.assertEqual(unquote(urlparse(url).path), str(self.path))
        self.assertNotIn('"', url)

    def test_missing_file_is_rejected(self):
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as error:
            image_open.main([str(self.path) + "missing"])
        self.assertEqual(error.exception.code, 2)

    def test_link_requires_ssh(self):
        with mock.patch.dict(os.environ, {}, clear=True), \
                contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            image_open.main(["--local-link", str(self.path)])


class DownloadTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.addCleanup(mock.patch.stopall)
        mock.patch.object(download, "CACHE_ROOT", Path(self.temp.name) / "cache").start()
        mock.patch.object(download.sys, "platform", "darwin").start()

    def test_download_preserves_names_and_does_not_overwrite(self):
        def scp(command):
            Path(command[-1]).write_bytes(b"original image")
            return subprocess.CompletedProcess(command, 0)

        path = '/home/nan0in/中文 images/图片 [1]*?#.png'
        with mock.patch.object(download.subprocess, "run", side_effect=scp) as run, \
                mock.patch.object(download.subprocess, "call", return_value=0) as call, \
                contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(download.main([path, path]), 0)
        self.assertEqual(run.call_count, 2)
        command = run.call_args.args[0]
        self.assertEqual(command[-2], "Lenovo-shell:" + download.escape_sftp_path(path))
        targets = call.call_args.args[0][4:]
        self.assertEqual(len(targets), 2)
        self.assertNotEqual(targets[0], targets[1])
        for target in targets:
            self.assertEqual(Path(target).name, Path(path).name)
            self.assertEqual(Path(target).read_bytes(), b"original image")
            self.assertEqual(Path(target).parent.stat().st_mode & 0o777, 0o700)

    def test_failed_download_never_opens_preview(self):
        with mock.patch.object(download.subprocess, "run", return_value=mock.Mock(returncode=255)), \
                mock.patch.object(download.subprocess, "call") as call, \
                contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(download.main(["/home/nan0in/missing.png"]), 255)
        call.assert_not_called()

    def test_relative_paths_rejected(self):
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            download.main(["relative.png"])

    def test_non_mac_rejected(self):
        with mock.patch.object(download.sys, "platform", "linux"), \
                contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit):
            download.main(["/home/nan0in/image.png"])

    def test_open_action_is_scoped_to_lenovo(self):
        config = (ROOT / "config/.config/kitty/open-actions.conf").read_text()
        pattern = next(line[4:] for line in config.splitlines() if line.startswith("url "))
        self.assertTrue(re.search(pattern, "file://Lenovo-shell/home/nan0in/test.png"))
        self.assertFalse(re.search(pattern, "file:///Users/nan0in/test.png"))
        self.assertFalse(re.search(pattern, "file://other-host/test.png"))
        self.assertIn("$FILE_PATH", config)


if __name__ == "__main__":
    unittest.main()
