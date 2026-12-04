// What the menu remembers about what has been picked, kept as plain JS so it
// stays testable outside QML. Adapted from omacom/omarchy#9159.
//
// The file this reads is hand-editable and can be read half-written, so every
// record is checked before it is believed: a bad one is dropped rather than
// carried into the ranking.

function normalizeRecord(record) {
  var count = Math.max(0, Number(record && record.count) || 0)
  var lastUsedAt = Math.max(0, Number(record && record.lastUsedAt) || 0)
  // A hand-edited file can carry "Infinity" as a string, which Number() turns
  // into a value every later comparison answers NaN for, silently dropping the
  // tiebreak for every row it is compared against. A bare 1e400 never reaches
  // here: the engine the shell runs in throws out of JSON.parse on an overflow
  // literal, where Node reads it as Infinity.
  if (!isFinite(count) || !isFinite(lastUsedAt)) return null
  return count > 0 ? { count: count, lastUsedAt: lastUsedAt } : null
}

// Unreadable JSON is the only thing that costs the whole file. Past that,
// each record stands on its own: normalizeRecord drops the one it cannot
// believe and the loop keeps its neighbours, so one hand-edited line does not
// cost every row its ranking.
function parse(rawText) {
  var parsed = null
  try {
    parsed = JSON.parse(String(rawText || "{}"))
  } catch (e) {
    return {}
  }

  var next = {}
  var source = parsed && parsed.version === 1 && parsed.records && typeof parsed.records === "object" ? parsed.records : {}
  for (var id in source) {
    var record = normalizeRecord(source[id])
    if (id && record) next[id] = record
  }
  return next
}

function count(records, itemId) {
  var record = records && records[String(itemId || "")]
  return record ? Math.max(0, Number(record.count) || 0) : 0
}

function lastUsedAt(records, itemId) {
  var record = records && records[String(itemId || "")]
  return record ? Math.max(0, Number(record.lastUsedAt) || 0) : 0
}

// A new map rather than a mutation: the records are a QML property, and
// assigning the same object back would not notify anything bound to it.
function record(records, itemId, now) {
  var id = String(itemId || "")
  var next = Object.assign({}, records || {})
  if (!id) return next
  next[id] = {
    count: count(next, id) + 1,
    lastUsedAt: Math.max(0, Number(now) || 0)
  }
  return next
}

if (typeof module !== "undefined") {
  module.exports = {
    parse: parse,
    count: count,
    lastUsedAt: lastUsedAt,
    record: record
  }
}
