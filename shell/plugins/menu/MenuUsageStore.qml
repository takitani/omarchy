import QtQuick
import Quickshell
import Quickshell.Io

import "MenuUsage.js" as MenuUsage

// What the menu has been told by being used: how often each row was picked and
// when it was picked last, so search can put the browser someone opens every
// day above the row that uninstalls it. State, not cache: it is small, but
// nothing regenerates it.
//
// QtObject, not Item: it draws nothing, and an Item here would join the
// menu's visual children, where a stray zero-sized child sits in the layout
// the rows are measured in.
QtObject {
  id: root

  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/omarchy"
  readonly property string statePath: stateDir + "/menu-usage.json"
  property var records: ({})
  property bool directoryReady: false
  property bool loaded: false
  // Serialised state waiting for the prepare to finish. Held here rather than
  // written straight out, so the file is re-checked before every write.
  property string pending: ""

  function load(rawText) {
    root.records = MenuUsage.parse(rawText)
    root.loaded = true
  }

  function count(itemId) {
    return MenuUsage.count(root.records, itemId)
  }

  function lastUsedAt(itemId) {
    return MenuUsage.lastUsedAt(root.records, itemId)
  }

  // Nothing is written before the file has been read, or the first pick after
  // a shell start would replace everything earlier sessions learned.
  //
  // The write leaves through the prepare below rather than going straight to
  // the file. A shell stays up for days, so preparing the path once at startup
  // guarded only the session's first write: deleting the file to reset the
  // ranking brought it back readable by every local account, and a symlink
  // planted after the menu had started still had its target overwritten.
  function record(itemId) {
    if (!root.loaded || !itemId) return
    var next = MenuUsage.record(root.records, itemId, Date.now())
    root.records = next
    root.pending = JSON.stringify({ version: 1, records: next }, null, 2) + "\n"
    if (!root.initState.running) root.initState.running = true
  }

  // Prepare the file before it is read and before every write.
  //
  // A symlink left at the path is removed rather than followed: atomicWrites
  // resolves it and renames onto the target, so a link pointing at a script
  // had that script replaced by this file on the first pick, and again on
  // every pick after.
  //
  // The file is created at 0600 when it is absent, and re-moded when it was
  // left readable, the way the clipboard and notification stores prepare
  // theirs: atomicWrites keeps the mode it finds, and this file is a log of
  // which applications the user runs and when, which the 0755 state directory
  // would otherwise hand to every local account.
  //
  // Only that creation runs under umask 077. mkdir keeps the inherited umask
  // because the directory is shared with the clipboard, notifications, agents
  // and toggles state: creating it 0700 here would decide its mode for every
  // one of them.
  readonly property Process initState: Process {
    command: ["bash", "-c",
      "file=$1\n" +
      "mkdir -p -- \"$(dirname -- \"$file\")\"\n" +
      "if [[ -L $file ]]; then rm -f -- \"$file\"; fi\n" +
      "if [[ -f $file ]]; then chmod 600 -- \"$file\"; elif [[ ! -e $file ]]; then (umask 077; : >\"$file\"); fi\n",
      "omarchy-menu-usage-state", root.statePath]
    onExited: {
      root.directoryReady = true
      if (root.pending.length > 0) {
        var text = root.pending
        root.pending = ""
        root.stateFile.setText(text)
      }
    }
  }

  // Sole writer, so no watchChanges: re-reading on our own write would only
  // parse back what was just serialised. A pick is human-paced, so it is
  // written as it happens rather than batched behind a timer.
  readonly property FileView stateFile: FileView {
    path: root.directoryReady ? root.statePath : ""
    atomicWrites: true
    printErrors: false
    onLoaded: root.load(root.stateFile.text())
    // The prepared file is empty, and a read that fails leaves nothing to
    // parse. Loading either as empty is what makes the store ready to be
    // written, and the guard keeps the empty path from doing it before the
    // file is there.
    onLoadFailed: if (root.directoryReady) root.load("{}")
  }

  Component.onCompleted: root.initState.running = true
}
