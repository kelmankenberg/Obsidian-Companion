import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "TodoMarkdown.js" as Markdown

Column {
  id: root
  property string path: ""
  property string draft: ""
  property bool loaded: false
  property bool dirty: false
  property bool busy: false
  property bool editing: false
  property bool confirmReload: false
  readonly property bool interactivePreview: true
  property string fontFamily: Style.font.family
  property string newTask: ""
  signal draftEdited(string value)
  signal saveRequested()
  signal reloadRequested()
  signal settingsRequested()
  spacing: Style.space(8)

  ListModel { id: previewModel }

  function syncPreview() {
    var blocks = Markdown.blocks(draft)
    if (blocks.length !== previewModel.count) {
      previewModel.clear()
      for (var i = 0; i < blocks.length; i++) previewModel.append(blocks[i])
      return
    }
    for (var j = 0; j < blocks.length; j++) {
      var old = previewModel.get(j)
      for (var key in blocks[j])
        if (old[key] !== blocks[j][key]) previewModel.setProperty(j, key, blocks[j][key])
    }
  }

  function toggleTask(offset) {
    var marker = draft.charAt(offset)
    if (busy || (marker !== " " && marker !== "x" && marker !== "X")) return
    draftEdited(draft.substring(0, offset) + (marker === " " ? "x" : " ") + draft.substring(offset + 1))
  }

  function addTask() {
    var text = newTask.trim().replace(/[\r\n\u2028\u2029]+/g, " ")
    if (!text || busy || !loaded) return
    draftEdited(draft + (draft && !draft.endsWith("\n") ? "\n" : "") + "- [ ] " + text + "\n")
    newTask = ""
  }

  onDraftChanged: syncPreview()
  Component.onCompleted: syncPreview()

  Text {
    width: parent.width
    textFormat: Text.PlainText
    text: root.path ? root.path + (root.dirty ? "  · Unsaved" : "") : "Choose a to-do note in Settings."
    color: Commons.Color.popups.text
    font.family: root.fontFamily
    font.pixelSize: Style.font.bodySmall
    elide: Text.ElideMiddle
  }
  RowLayout {
    width: parent.width
    spacing: Style.space(6)
    Button {
      text: "Choose note…"
      visible: !root.path
      enabled: !root.busy
      onClicked: root.settingsRequested()
    }
    Button {
      objectName: "todoPreviewButton"
      visible: !!root.path
      text: "Preview"
      selected: !root.editing
      enabled: root.loaded && !root.busy
      onClicked: root.editing = false
    }
    Button {
      objectName: "todoEditButton"
      visible: !!root.path
      text: "Edit"
      selected: root.editing
      enabled: root.loaded && !root.busy
      onClicked: { root.editing = true; editor.forceActiveFocus() }
    }
    Item { Layout.fillWidth: true }
    Button {
      objectName: "todoReloadButton"
      visible: !!root.path
      text: root.confirmReload ? "Discard draft and reload" : "Reload"
      enabled: !root.busy
      onClicked: {
        if (root.dirty && !root.confirmReload) root.confirmReload = true
        else { root.confirmReload = false; root.reloadRequested() }
      }
    }
    Button {
      visible: root.confirmReload
      text: "Cancel"
      onClicked: root.confirmReload = false
    }
    Button {
      objectName: "todoSaveButton"
      visible: !!root.path
      text: "Save"
      bordered: true
      enabled: root.loaded && root.dirty && !root.busy
      onClicked: root.saveRequested()
    }
  }
  Text {
    visible: root.confirmReload
    width: parent.width
    textFormat: Text.PlainText
    text: "Reloading discards your unsaved draft. Copy it first if you need to keep it."
    color: Commons.Color.popups.text
    font.family: root.fontFamily
    font.pixelSize: Style.font.bodySmall
    wrapMode: Text.Wrap
  }
  RowLayout {
    visible: root.loaded
    width: parent.width
    spacing: Style.space(6)
    SafeTextField {
      objectName: "todoNewTask"
      Layout.fillWidth: true
      placeholderText: "Add a to-do item…"
      text: root.newTask
      enabled: !root.busy
      onTextEdited: root.newTask = text
      onAccepted: root.addTask()
    }
    Button {
      objectName: "todoAddButton"
      text: "Add"
      tooltipText: "Add this item to the draft; save to update the note"
      enabled: !!root.newTask.trim() && !root.busy
      onClicked: root.addTask()
    }
  }
  Rectangle {
    visible: root.loaded
    width: parent.width
    height: Style.space(360)
    color: Commons.Color.popups.background
    border.color: Commons.Color.popups.border
    radius: Style.cornerRadius
    Flickable {
      id: viewport
      visible: root.editing
      anchors.fill: parent
      anchors.margins: Style.space(8)
      contentWidth: width
      contentHeight: Math.max(height, editor.contentHeight)
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
      SafeTextEdit {
        id: editor
        objectName: "todoEditor"
        visible: root.editing
        width: viewport.width
        height: Math.max(viewport.height, contentHeight)
        text: root.draft
        multiline: true
        pasteLimit: 32768
        wrapMode: TextEdit.Wrap
        color: Commons.Color.popups.text
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
        enabled: !root.busy
        onTextEdited: root.draftEdited(text)
        onPasteFailed: function(message) { root.pasteError = message }
        onCursorRectangleChanged: {
          if (!visible) return
          if (cursorRectangle.y < viewport.contentY) viewport.contentY = cursorRectangle.y
          else if (cursorRectangle.y + cursorRectangle.height > viewport.contentY + viewport.height)
            viewport.contentY = cursorRectangle.y + cursorRectangle.height - viewport.height
        }
      }
      ClipboardPaste { editor: editor }
    }
    ListView {
      id: preview
      objectName: "todoPreview"
      visible: !root.editing
      anchors.fill: parent
      anchors.margins: Style.space(8)
      clip: true
      model: previewModel
      boundsBehavior: Flickable.StopAtBounds
      ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
      delegate: RowLayout {
        required property string kind
        required property string text
        required property bool checked
        required property int offset
        required property int indent
        width: preview.width
        spacing: 0
        Item {
          visible: kind === "task"
          Layout.preferredWidth: Style.space(indent * 3)
        }
        CheckBox {
          id: taskCheck
          objectName: "todoCheckbox"
          visible: kind === "task"
          checked: parent.checked
          enabled: !root.busy
          Layout.alignment: Qt.AlignTop
          implicitWidth: Style.space(26)
          implicitHeight: Math.max(Style.space(24), taskText.font.pixelSize + Style.space(4))
          Accessible.name: checked ? "Mark task incomplete" : "Mark task complete"
          onClicked: root.toggleTask(parent.offset)
          indicator: Rectangle {
            implicitWidth: Style.space(16)
            implicitHeight: Style.space(16)
            x: Style.space(2)
            y: (taskCheck.height - height) / 2
            radius: Style.space(3)
            color: taskCheck.checked ? Commons.Color.accent : Commons.Color.popups.background
            border.color: taskCheck.activeFocus ? Commons.Color.accent : Commons.Color.popups.text
            border.width: taskCheck.activeFocus ? 2 : 1
            Text {
              anchors.centerIn: parent
              text: "✓"
              visible: taskCheck.checked
              color: Commons.Color.popups.background
              font.bold: true
              font.pixelSize: Style.font.bodySmall
            }
          }
        }
        Text {
          id: taskText
          objectName: "todoPreviewText"
          Layout.fillWidth: true
          Layout.alignment: Qt.AlignVCenter
          textFormat: Text.RichText
          text: parent.text
          color: Commons.Color.popups.text
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          wrapMode: Text.Wrap
        }
      }
    }
  }
  property string pasteError: ""
  Text {
    visible: root.pasteError !== ""
    width: parent.width
    textFormat: Text.PlainText
    text: root.pasteError
    color: "#ff8a80"
    font.family: root.fontFamily
    font.pixelSize: Style.font.bodySmall
    wrapMode: Text.Wrap
  }
}
