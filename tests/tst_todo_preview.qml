import QtQuick
import QtTest
import ".." as Plugin

Item {
  width: 600
  height: 600

  Plugin.TodoView {
    id: controls
    width: parent.width
    path: "todo.md"
    loaded: true
    onDraftEdited: function(value) { draft = value; dirty = true }
  }

  Text {
    id: bodyMeasure
    visible: false
    textFormat: Text.RichText
    text: "Heading"
    font.pixelSize: 14
  }

  TestCase {
    name: "TodoPreview"
    when: windowShown

    function init() {
      controls.editing = false
      controls.dirty = false
      controls.busy = false
      controls.draft = "# Tasks\n- [ ] first **bold**\n  - [X] nested\n"
        + "~~~\n- [ ] code example\n~~~\n<!--\n- [ ] comment\n-->\n"
        + "1. [ ] ordered <img src='https://invalid.example/tracker'>\n"
      wait(50)
    }

    function test_checkbox_click_changes_only_marker_and_can_uncheck() {
      var preview = findChild(controls, "todoPreview")
      verify(preview)
      tryVerify(function() { return preview.itemAtIndex(1) !== null })
      var box = findChild(preview.itemAtIndex(1), "todoCheckbox")
      verify(box)
      var original = controls.draft
      mouseClick(box)
      compare(controls.draft, original.replace("- [ ] first", "- [x] first"))
      verify(controls.dirty)
      verify(box.checked)
      mouseClick(box)
      compare(controls.draft, original)
      verify(!box.checked)
    }

    function test_nested_and_ordered_tasks_ignore_code_and_comments() {
      var preview = findChild(controls, "todoPreview")
      var model = preview.model
      var taskCount = 0
      var nestedOffset = -1
      for (var i = 0; i < model.count; i++) {
        var block = model.get(i)
        if (block.kind === "task") {
          taskCount++
          if (block.text === "nested") nestedOffset = block.offset
          if (block.text.indexOf("ordered") >= 0) {
            verify(block.text.indexOf("&lt;img") >= 0)
            verify(block.text.indexOf("<img") < 0)
          }
        }
      }
      compare(taskCount, 3)
      verify(nestedOffset >= 0)
      controls.toggleTask(nestedOffset)
      verify(controls.draft.indexOf("  - [ ] nested") >= 0)
      verify(controls.draft.indexOf("- [ ] code example") >= 0)
      verify(controls.draft.indexOf("- [ ] comment") >= 0)
    }

    function test_disabled_while_busy() {
      var preview = findChild(controls, "todoPreview")
      tryVerify(function() { return preview.itemAtIndex(1) !== null })
      var box = findChild(preview.itemAtIndex(1), "todoCheckbox")
      controls.busy = true
      verify(!box.enabled)
      var before = controls.draft
      controls.toggleTask(preview.model.get(1).offset)
      compare(controls.draft, before)
    }

    function test_frontmatter_and_crlf_unicode_offsets() {
      controls.draft = "---\r\ntasks:\r\n- [ ] metadata\r\n---\r\n"
        + "🌟 title\r\n- [ ] real task\r\n"
      var preview = findChild(controls, "todoPreview")
      var model = preview.model
      var tasks = []
      for (var i = 0; i < model.count; i++)
        if (model.get(i).kind === "task") tasks.push(model.get(i).offset)
      compare(tasks.length, 1)
      var before = controls.draft
      controls.toggleTask(tasks[0])
      compare(controls.draft, before.replace("- [ ] real task", "- [x] real task"))
    }

    function test_add_task_preserves_existing_content() {
      controls.draft = "# My list"
      controls.newTask = "  Call Sam  "
      controls.addTask()
      compare(controls.draft, "# My list\n- [ ] Call Sam\n")
      verify(controls.dirty)
      compare(controls.newTask, "")
    }

    function test_headings_render_at_their_levels_and_escape_content() {
      controls.draft = "# First\n## Second **bold** ##\n### <img src='https://invalid.example/a'>\n"
        + "#### Four\n##### Five\n###### Six\n####### not a heading\n"
        + "```\n# code, not a heading\n```\n- [ ] task\n"
      var preview = findChild(controls, "todoPreview")
      var html = preview.model.get(0).text
      verify(html.indexOf("<h1>First</h1>") >= 0)
      verify(html.indexOf("<h2>Second <b>bold</b></h2>") >= 0)
      verify(html.indexOf("<h3>&lt;img") >= 0)
      verify(html.indexOf("<img") < 0)
      verify(html.indexOf("<h4>Four</h4>") >= 0)
      verify(html.indexOf("<h5>Five</h5>") >= 0)
      verify(html.indexOf("<h6>Six</h6>") >= 0)
      verify(html.indexOf("####### not a heading") >= 0)
      verify(html.indexOf("<tt>#&nbsp;code,&nbsp;not&nbsp;a&nbsp;heading</tt>") >= 0)
      compare(preview.model.get(1).kind, "task")
    }

    function test_heading_is_visibly_larger_than_body_text() {
      controls.draft = "# Heading"
      var preview = findChild(controls, "todoPreview")
      tryVerify(function() { return preview.itemAtIndex(0) !== null })
      var label = findChild(preview.itemAtIndex(0), "todoPreviewText")
      verify(label.implicitHeight > bodyMeasure.implicitHeight)
    }
  }
}
