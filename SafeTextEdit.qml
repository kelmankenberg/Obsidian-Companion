import QtQuick

// TextEdit checks MIME formats, not clipboard payloads, on clipboard changes.
TextEdit {
  id: root

  signal pasteFailed(string message)
  signal pasteRequested()
  signal unhandledKey(var event)
  property string pasteError: ""
  property bool pastePending: false
  property int pasteStart: 0
  property int pasteEnd: 0
  property string pasteOriginal: ""
  property bool multiline: false
  property int pasteLimit: 16384

  textFormat: TextEdit.PlainText
  wrapMode: TextEdit.NoWrap
  selectByMouse: false
  activeFocusOnTab: true
  clip: true

  MouseArea {
    anchors.fill: parent
    // Keep every button sequence out of TextEdit's native selection-paste path.
    acceptedButtons: Qt.AllButtons
    preventStealing: !touchPress
    cursorShape: Qt.IBeamCursor
    property int anchor: 0
    property bool selecting: false
    property bool selectingWords: false
    property int wordStart: 0
    property int wordEnd: 0
    property bool touchPress: false
    onPressed: function(mouse) {
      touchPress = mouse.source !== Qt.MouseEventNotSynthesized
      if (mouse.button !== Qt.LeftButton) return
      root.forceActiveFocus(Qt.MouseFocusReason)
      var position = root.positionAt(mouse.x, mouse.y)
      anchor = mouse.modifiers & Qt.ShiftModifier
        ? (root.cursorPosition === root.selectionStart ? root.selectionEnd : root.selectionStart)
        : position
      root.select(anchor, position)
      selecting = true
      selectingWords = false
    }
    onPositionChanged: function(mouse) {
      if (!selecting || !(pressedButtons & Qt.LeftButton)) return
      var position = root.positionAt(mouse.x, mouse.y)
      if (selectingWords) {
        root.cursorPosition = position
        root.selectWord()
        root.select(position < wordStart ? wordEnd : wordStart,
          position < wordStart ? root.selectionStart : root.selectionEnd)
      } else {
        root.select(anchor, position)
      }
    }
    onDoubleClicked: function(mouse) {
      if (mouse.button !== Qt.LeftButton) return
      root.cursorPosition = root.positionAt(mouse.x, mouse.y)
      root.selectWord()
      wordStart = root.selectionStart
      wordEnd = root.selectionEnd
      selectingWords = true
    }
    onReleased: function(mouse) {
      if (mouse.button === Qt.LeftButton) selecting = false
    }
    onCanceled: selecting = false
  }

  function requestPaste() {
    if (readOnly || !enabled || pastePending) return
    pasteError = ""
    pasteStart = selectionStart
    pasteEnd = selectionEnd
    pasteOriginal = text
    pastePending = true
    pasteRequested()
  }

  function finishPaste(exitCode, output) {
    pastePending = false
    var response
    try {
      response = JSON.parse(output)
    } catch (error) {
      response = { ok: false, error: "Could not read clipboard text." }
    }
    if (exitCode !== 0 || !response || response.ok !== true) {
      pasteError = response && response.error ? String(response.error) : "Clipboard helper failed."
      pasteFailed(pasteError)
      return
    }
    if (!activeFocus || readOnly || !enabled || text !== pasteOriginal
        || selectionStart !== pasteStart || selectionEnd !== pasteEnd) {
      pasteError = "Paste cancelled because the field changed or lost focus. Try again."
      pasteFailed(pasteError)
      return
    }
    var value = String(response.text)
    if (!multiline) value = value.replace(/[\r\n\u2028\u2029]+/g, " ")
    if (text.length - (pasteEnd - pasteStart) + value.length > pasteLimit) {
      pasteError = "Pasting would exceed the field limit."
      pasteFailed(pasteError)
      return
    }
    remove(pasteStart, pasteEnd)
    insert(pasteStart, value)
    cursorPosition = pasteStart + value.length
    textEdited()
  }

  Keys.onPressed: function(event) {
    if (event.matches(StandardKey.Paste)) {
      event.accepted = true
      root.requestPaste()
    } else {
      root.unhandledKey(event)
      if (!root.multiline && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter))
        event.accepted = true
    }
  }
}
