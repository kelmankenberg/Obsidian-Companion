.pragma library

function escapeText(text) {
  return String(text).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
}

function render(text) {
  var lines = String(text).split("\n")
  var fence = ""
  var output = []
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i]
    var marker = line.match(/^ {0,3}(`{3,}|~{3,})(.*)$/)
    if (marker && (!fence || (marker[1][0] === fence[0]
        && marker[1].length >= fence.length && !marker[2].trim()))) {
      fence = fence ? "" : marker[1]
      continue
    }
    var safe = escapeText(line)
    if (fence) {
      output.push({ html: "<tt>" + safe.replace(/ /g, "&nbsp;") + "</tt>", heading: false })
      continue
    }
    safe = safe.replace(/`([^`]+)`/g, "<tt>$1</tt>")
      .replace(/\*\*([^*]+)\*\*/g, "<b>$1</b>")
      .replace(/\*([^*]+)\*/g, "<i>$1</i>")
    var heading = safe.match(/^ {0,3}(#{1,6})(?:[ \t]+(.*)|[ \t]*)$/)
    if (heading) {
      var level = heading[1].length
      var title = String(heading[2] || "").replace(/[ \t]+#+[ \t]*$/, "").trim()
      output.push({ html: "<h" + level + ">" + (title || "&nbsp;") + "</h" + level + ">", heading: true })
      continue
    }
    else safe = safe.replace(/^(\s*)[-*+] \[ \]\s*/, "$1☐ ")
      .replace(/^(\s*)[-*+] \[[xX]\]\s*/, "$1☑ ")
      .replace(/^(\s*)[-*+]\s+/, "$1• ")
    output.push({ html: safe || "&nbsp;", heading: false })
  }
  var rendered = ""
  for (var j = 0; j < output.length; j++) {
    if (j && !output[j - 1].heading && !output[j].heading) rendered += "<br/>"
    rendered += output[j].html
  }
  return rendered
}

function blocks(text) {
  text = String(text)
  if (!text) return [{ kind: "text", text: "This note is empty.", checked: false, offset: -1, indent: 0 }]
  var lines = text.split("\n")
  var result = []
  var pending = []
  var offset = 0
  var fence = ""
  var frontmatter = lines[0].replace(/\r$/, "").replace(/^\uFEFF/, "") === "---"
  var comment = false
  function flush() {
    if (!pending.length) return
    result.push({ kind: "text", text: render(pending.join("\n")), checked: false, offset: -1, indent: 0 })
    pending = []
  }
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i].replace(/\r$/, "")
    var content = line.replace(/^(?:[ \t]*>[ \t]?)+/, "")
    var marker = content.match(/^ {0,3}(`{3,}|~{3,})(.*)$/)
    var isFence = marker && (!fence || (marker[1][0] === fence[0]
      && marker[1].length >= fence.length && !marker[2].trim()))
    var inFrontmatter = frontmatter
    if (frontmatter && i > 0 && (line === "---" || line === "...")) frontmatter = false
    var task = !frontmatter && !inFrontmatter && !fence && !isFence && !comment
      ? line.match(/^((?:[ \t]*>[ \t]?)*[ \t]*(?:[-*+]|\d+[.)])[ \t]+\[)([ xX])(\](?:[ \t]+|$))(.*)$/)
      : null
    if (task) {
      flush()
      result.push({
        kind: "task", text: render(task[4]), checked: task[2] !== " ",
        offset: offset + task[1].length,
        indent: Math.min(6, (task[1].match(/^[ \t]*/) || [""])[0].length)
      })
    } else {
      pending.push(lines[i])
    }
    if (!inFrontmatter && isFence) fence = fence ? "" : marker[1]
    if (!fence && !inFrontmatter) {
      var rest = line
      while (rest) {
        var index = rest.indexOf(comment ? "-->" : "<!--")
        if (index < 0) break
        rest = rest.substring(index + (comment ? 3 : 4))
        comment = !comment
      }
    }
    offset += lines[i].length + 1
  }
  flush()
  return result
}
