import QtQuick
import Quickshell
import "." as Plugin

ShellRoot {
  Window {
    id: window
    visible: true
    width: 540
    height: 760
    QtObject {
      id: testBar
      property string fontFamily: "Sans Serif"
      property color barForeground: "#e5e5e5"
    }
    Plugin.Panel {
      id: panel
      anchors.fill: parent
      bar: testBar
      anchorItem: panel
    }
    function find(item, name) {
      if (item.objectName === name) return item
      for (var i = 0; i < item.children.length; i++) {
        var result = find(item.children[i], name)
        if (result) return result
      }
      return null
    }
    Timer {
      interval: 100
      repeat: true
      running: true
      property int stage: 0
      property int ticks: 0
      onTriggered: {
        if (++ticks > 100) {
          console.error("To-do panel fixture timed out: " + panel.errorMessage)
          Qt.exit(1); return
        }
        if (stage === 0 && panel.initialized && !panel.busy) {
          panel.request("save_vault_settings", {
            vault: panel.selectedVault, settings: { todoFile: "todo.md" }
          })
          stage = 1
        } else if (stage === 1 && !panel.busy && panel.vaultSettings.todoFile === "todo.md") {
          panel.open()
          panel.changeTab("todo")
          stage = 2
        } else if (stage === 2 && !panel.busy && panel.todoLoaded) {
          if (panel.todoDraft !== "# List\n- [ ] first\n") {
            console.error("The configured to-do note was not loaded")
            Qt.exit(1); return
          }
          var edit = window.find(panel, "todoEditButton")
          var editor = window.find(panel, "todoEditor")
          var preview = window.find(panel, "todoPreview")
          var checkbox = preview && preview.itemAtIndex(1)
            ? window.find(preview.itemAtIndex(1), "todoCheckbox") : null
          if (!edit || !editor || !checkbox || !edit.visible) {
            console.error("To-do editor is not visible")
            Qt.exit(1); return
          }
          checkbox.clicked()
          if (panel.todoDraft !== "# List\n- [x] first\n" || !panel.todoDirty) {
            console.error("Checking a task must update the unsaved draft")
            Qt.exit(1); return
          }
          edit.clicked()
          editor.insert(editor.length, "- [ ] second\n")
          editor.textEdited()
          if (!panel.todoDirty) {
            console.error("Editing must mark the draft as unsaved")
            Qt.exit(1); return
          }
          panel.changeTab("search")
          panel.changeTab("todo")
          stage = 3
        } else if (stage === 3 && !panel.busy) {
          if (!panel.todoDirty || panel.todoDraft.indexOf("second") < 0) {
            console.error("Switching tabs lost the draft")
            Qt.exit(1); return
          }
          panel.saveTodo()
          stage = 4
        } else if (stage === 4 && !panel.busy) {
          if (panel.todoDirty || panel.errorMessage) {
            console.error("Could not save to-do draft: " + panel.errorMessage)
            Qt.exit(1); return
          }
          panel.todoDraft = panel.todoDraft + "Unsaved draft\n"
          var draftBeforeFileSwitch = panel.todoDraft
          panel.request("save_vault_settings", {
            vault: panel.selectedVault, settings: { todoFile: "other.md" }
          })
          if (panel.busy) { console.error("A dirty draft must block a file switch"); Qt.exit(1); return }
          if (panel.vaultSettings.todoFile !== "todo.md") { console.error("Dirty draft lost its original note"); Qt.exit(1); return }
          if (panel.todoDraft !== draftBeforeFileSwitch) { console.error("Dirty draft was changed"); Qt.exit(1); return }
          if (panel.todoDirty !== true) { console.error("Dirty draft was discarded"); Qt.exit(1); return }
          if (panel.errorMessage.indexOf("Save or reload") < 0) { console.error("Missing dirty-draft guidance"); Qt.exit(1); return }
          console.log("To-do panel integration passed")
          Qt.quit()
        }
      }
    }
  }
}
