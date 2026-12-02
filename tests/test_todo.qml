import QtQuick
import Quickshell
import "." as Plugin

ShellRoot {
  Window {
    id: window
    visible: true
    width: 600
    height: 600
    Plugin.TodoView {
      id: controls
      width: parent.width
      path: "Tasks/todo.md"
      loaded: true
      draft: "# Title\n- [ ] Task\n<img src=\"https://invalid.example/tracker\">"
      property int reloads: 0
      onDraftEdited: function(value) { draft = value; dirty = true }
      onReloadRequested: reloads++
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
      running: true
      onTriggered: {
        var preview = window.find(controls, "todoPreview")
        var edit = window.find(controls, "todoEditButton")
        var editor = window.find(controls, "todoEditor")
        var reload = window.find(controls, "todoReloadButton")
        if (!preview || !edit || !editor || !reload || !preview.visible
            || preview.model.count !== 3 || preview.model.get(1).kind !== "task"
            || preview.model.get(2).text.indexOf("&lt;img") < 0
            || preview.model.get(2).text.indexOf("<img") >= 0) {
          console.error("To-do preview must render tasks without active note markup")
          Qt.exit(1); return
        }
        edit.clicked()
        if (!editor.visible || !editor.multiline) {
          console.error("To-do editor must support multiple lines")
          Qt.exit(1); return
        }
        editor.forceActiveFocus()
        editor.cursorPosition = editor.length
        editor.requestPaste()
        editor.finishPaste(0, JSON.stringify({ok: true, text: "\nnew task"}))
        if (!controls.dirty || controls.draft.indexOf("\nnew task") < 0) {
          console.error("To-do editor must preserve multiline explicit paste")
          Qt.exit(1); return
        }
        reload.clicked()
        if (!controls.confirmReload || controls.reloads !== 0) {
          console.error("Reload must confirm before discarding a draft")
          Qt.exit(1); return
        }
        reload.clicked()
        if (controls.reloads !== 1) {
          console.error("Confirmed reload must be requested")
          Qt.exit(1); return
        }
        console.log("To-do controls passed")
        Qt.quit()
      }
    }
  }
}
