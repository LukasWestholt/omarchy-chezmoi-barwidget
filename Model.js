// Hard caps so a huge managed tree (or a hostile one) can't make the panel
// retain or render an unbounded number of rows or an unbounded string.
var STATUS_MAX_ENTRIES = 2000
var STATUS_MAX_PATH_LEN = 1024

// Parses the two-column `chezmoi status` porcelain format:
// column 1 = drift between the last-applied state and the actual target,
// column 2 = pending change `chezmoi apply` would make, followed by the path.
// Returns { entries, truncated } — truncated is true if the input held more
// than STATUS_MAX_ENTRIES rows, in which case the rest were dropped.
function parseStatus(raw) {
  var lines = String(raw || "").split("\n")
  var entries = []
  var truncated = false
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i]
    if (line.length < 4) continue
    var drift = line.charAt(0)
    var pending = line.charAt(1)
    var path = line.substring(3)
    if (path === "") continue
    if (entries.length >= STATUS_MAX_ENTRIES) { truncated = true; break }
    if (path.length > STATUS_MAX_PATH_LEN) path = path.substring(0, STATUS_MAX_PATH_LEN) + "…"
    entries.push({ drift: drift, pending: pending, path: path })
  }
  return { entries: entries, truncated: truncated }
}

// Clamps arbitrary process output (stderr, diff) to a max length before it
// is retained/rendered, so a runaway or hostile command can't grow the
// panel's state without bound. Returns { text, truncated }.
function clamp(text, maxLen) {
  var s = String(text || "")
  if (s.length <= maxLen) return { text: s, truncated: false }
  return { text: s.substring(0, maxLen) + "\n… (truncated)", truncated: true }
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

// Parses `chezmoi git -- status --porcelain=v2 --branch` for the source
// repo's tracking state, e.g.:
//   # branch.upstream origin/main
//   # branch.ab +1 -0
function parseBranchStatus(raw) {
  var lines = String(raw || "").split("\n")
  var result = { hasUpstream: false, ahead: 0, behind: 0 }
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i]
    if (line.indexOf("# branch.upstream ") === 0) {
      result.hasUpstream = true
    } else if (line.indexOf("# branch.ab ") === 0) {
      var match = line.match(/\+(\d+) -(\d+)/)
      if (match) {
        result.ahead = parseInt(match[1], 10)
        result.behind = parseInt(match[2], 10)
      }
    }
  }
  return result
}
