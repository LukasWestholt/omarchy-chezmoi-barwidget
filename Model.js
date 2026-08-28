// Parses the two-column `chezmoi status` porcelain format:
// column 1 = drift between the last-applied state and the actual target,
// column 2 = pending change `chezmoi apply` would make, followed by the path.
function parseStatus(raw) {
  var lines = String(raw || "").split("\n")
  var entries = []
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i]
    if (line.length < 4) continue
    var drift = line.charAt(0)
    var pending = line.charAt(1)
    var path = line.substring(3)
    if (path === "") continue
    entries.push({ drift: drift, pending: pending, path: path })
  }
  return entries
}

function codeLabel(code) {
  switch (code) {
    case "A": return "Add"
    case "D": return "Delete"
    case "M": return "Modify"
    case "R": return "Run"
    default: return ""
  }
}

function codeGlyph(code) {
  switch (code) {
    case "A": return "+"
    case "D": return "-"
    case "M": return "~"
    case "R": return "!"
    default: return " "
  }
}
