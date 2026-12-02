import os
import json
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path
from bridge_fixture import running_bridge


class SearchActionTests(unittest.TestCase):
    def run_qml_fixture(self, components, fixture, expected):
        root = Path(__file__).resolve().parents[1]
        shell = Path(os.environ.get("OMARCHY_PATH", "/usr/share/omarchy")) / "shell"
        with tempfile.TemporaryDirectory() as directory:
            config = Path(directory)
            for component in components:
                shutil.copyfile(root / component, config / component)
            shutil.copyfile(root / "tests" / fixture, config / "shell.qml")
            (config / "qs").symlink_to(shell, target_is_directory=True)
            environment = {
                **os.environ,
                "QT_QPA_PLATFORM": "offscreen",
                "QML_IMPORT_PATH": str(config) + os.pathsep + os.environ.get("QML_IMPORT_PATH", ""),
            }
            result = subprocess.run(
                ["quickshell", "-p", str(config)],
                env=environment, capture_output=True, text=True, timeout=10,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn(expected, result.stdout + result.stderr)

    @unittest.skipUnless(shutil.which("quickshell"), "Quickshell is required")
    def test_expanding_search_actions(self):
        self.run_qml_fixture(["SearchActionControls.qml"], "test_search_actions.qml",
                             "Search action controls passed")

    @unittest.skipUnless(shutil.which("quickshell"), "Quickshell is required")
    def test_note_path_tooltip_displays_untrusted_text_as_plain_text(self):
        self.run_qml_fixture(["NotePathToolTip.qml"], "test_note_path_tooltip.qml",
                             "Note path tooltip passed")

    @unittest.skipUnless(shutil.which("quickshell"), "Quickshell is required")
    def test_ai_controls_visibility_and_clipboard_warning(self):
        self.run_qml_fixture(
            ["AiPromptControls.qml", "Choice.qml", "SafeTextField.qml", "SafeTextEdit.qml",
             "InputViewport.qml", "ClipboardPaste.qml", "clipboard.py"],
            "test_ai_prompt_controls.qml", "AI prompt controls passed",
        )

    @unittest.skipUnless(shutil.which("quickshell"), "Quickshell is required")
    def test_search_filter_controls_apply_and_clear(self):
        self.run_qml_fixture(
            ["SearchFilterControls.qml", "SafeTextField.qml", "SafeTextEdit.qml",
             "InputViewport.qml", "ClipboardPaste.qml", "clipboard.py"],
            "test_search_filters.qml", "Search filters passed",
        )

    @unittest.skipUnless(shutil.which("quickshell"), "Quickshell is required")
    def test_note_preview_and_copy_controls(self):
        self.run_qml_fixture(
            ["NotePreviewControls.qml"], "test_note_preview.qml", "Note preview controls passed",
        )

    @unittest.skipUnless(shutil.which("quickshell"), "Quickshell is required")
    def test_task_due_date_controls(self):
        self.run_qml_fixture(
            ["TaskDateControls.qml", "Choice.qml"], "test_task_date_controls.qml",
            "Task date controls passed",
        )

    @unittest.skipUnless(shutil.which("quickshell"), "Quickshell is required")
    def test_todo_edit_preview_and_reload_confirmation(self):
        self.run_qml_fixture(
            ["TodoView.qml", "TodoMarkdown.js", "SafeTextEdit.qml", "SafeTextField.qml",
             "InputViewport.qml", "ClipboardPaste.qml", "clipboard.py"],
            "test_todo.qml", "To-do controls passed",
        )

    @unittest.skipUnless(Path("/usr/lib/qt6/bin/qmltestrunner").exists(), "Qt Quick Test is required")
    def test_todo_preview_checkbox_interaction(self):
        root = Path(__file__).resolve().parents[1]
        with tempfile.TemporaryDirectory() as directory:
            base = Path(directory)
            for name in ("TodoView.qml", "TodoMarkdown.js", "SafeTextEdit.qml"):
                shutil.copyfile(root / name, base / name)
            (base / "ClipboardPaste.qml").write_text(
                "import QtQuick\nItem { property var editor }\n", encoding="utf-8"
            )
            (base / "SafeTextField.qml").write_text(
                'import QtQuick\nItem { property string text; property string placeholderText; '
                'signal textEdited(); signal accepted() }\n', encoding="utf-8"
            )
            test = (root / "tests" / "tst_todo_preview.qml").read_text(encoding="utf-8")
            (base / "tst_todo_preview.qml").write_text(
                test.replace('import ".." as Plugin', 'import "." as Plugin'), encoding="utf-8"
            )
            commons = base / "qs" / "Commons"
            commons.mkdir(parents=True)
            (commons / "qmldir").write_text(
                "module qs.Commons\nsingleton Style 1.0 Style.qml\nsingleton Color 1.0 Color.qml\n",
                encoding="utf-8",
            )
            (commons / "Style.qml").write_text(
                'pragma Singleton\nimport QtQuick\nQtObject { '
                'property var font: ({family:"Sans Serif",body:14,bodySmall:12}); '
                'property int cornerRadius: 4; function space(value) { return value } }\n',
                encoding="utf-8",
            )
            (commons / "Color.qml").write_text(
                'pragma Singleton\nimport QtQuick\nQtObject { property color accent: "blue"; '
                'property var popups: ({text:"white",background:"black",border:"gray"}) }\n',
                encoding="utf-8",
            )
            ui = base / "qs" / "Ui"
            ui.mkdir()
            (ui / "qmldir").write_text("module qs.Ui\nButton 1.0 Button.qml\n", encoding="utf-8")
            (ui / "Button.qml").write_text(
                'import QtQuick.Controls\nButton { property string tooltipText; '
                'property bool selected; property bool bordered }\n', encoding="utf-8"
            )
            environment = {
                **os.environ, "QT_QPA_PLATFORM": "offscreen",
                "QML_IMPORT_PATH": directory + os.pathsep + os.environ.get("QML_IMPORT_PATH", ""),
            }
            result = subprocess.run(
                ["/usr/lib/qt6/bin/qmltestrunner", "-input", str(base / "tst_todo_preview.qml"), "-o", "-,txt"],
                env=environment, capture_output=True, text=True, timeout=15,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    @unittest.skipUnless(shutil.which("quickshell"), "Quickshell is required")
    @unittest.skipUnless(shutil.which("node"), "Node.js is required for the bridge fixture")
    def test_todo_panel_saves_the_configured_note(self):
        root = Path(__file__).resolve().parents[1]
        shell = Path(os.environ.get("OMARCHY_PATH", "/usr/share/omarchy")) / "shell"
        with tempfile.TemporaryDirectory() as directory:
            base = Path(directory)
            plugin = base / "plugin"
            plugin.mkdir()
            for pattern in ("*.qml", "*.js", "*.py", "manifest.json"):
                for source in root.glob(pattern):
                    shutil.copyfile(source, plugin / source.name)
            panel = plugin / "Panel.qml"
            panel.write_text(
                panel.read_text(encoding="utf-8").replace(
                    'import "Activity.js" as Activity',
                    'import "." as Preview\nimport qs.Commons as Commons\nimport "Activity.js" as Activity',
                ).replace("  KeyboardPanel {", "  Preview.KeyboardPanel {")
                .replace("Color.", "Commons.Color."),
                encoding="utf-8",
            )
            shutil.copyfile(root / "tests" / "fixtures" / "KeyboardPanel.qml", plugin / "KeyboardPanel.qml")
            shutil.copyfile(root / "tests" / "test_todo_panel.qml", plugin / "shell.qml")
            (plugin / "qs").symlink_to(shell, target_is_directory=True)
            vault = base / "vault"
            vault.mkdir()
            (vault / "todo.md").write_text("# List\n- [ ] first\n", encoding="utf-8")
            config = base / "home" / ".config" / "obsidian"
            config.mkdir(parents=True)
            (config / "obsidian.json").write_text(
                json.dumps({"vaults": {"one": {"path": str(vault), "open": True}}}), encoding="utf-8"
            )
            runtime = base / "runtime"
            runtime.mkdir(mode=0o700)
            environment = {
                **os.environ, "HOME": str(base / "home"), "XDG_STATE_HOME": str(base / "state"),
                "XDG_CONFIG_HOME": str(base / "home" / ".config"), "QT_QPA_PLATFORM": "offscreen",
                "XDG_RUNTIME_DIR": str(runtime),
                "QML_IMPORT_PATH": str(plugin) + os.pathsep + os.environ.get("QML_IMPORT_PATH", ""),
            }
            with running_bridge(vault, runtime):
                result = subprocess.run(
                    ["quickshell", "-p", str(plugin)], env=environment,
                    capture_output=True, text=True, timeout=15,
                )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("To-do panel integration passed", result.stdout + result.stderr)
            self.assertEqual((vault / "todo.md").read_text(), "# List\n- [x] first\n- [ ] second\n")
