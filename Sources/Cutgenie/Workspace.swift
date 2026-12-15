import Foundation
import CutgenieCore

/// Lets Claude and the person work at the same time.
/// The window shows one project (the window's editor). A command that names a project (project=<path>) goes to the
/// editor holding that project: the window's editor when the window shows it, otherwise a background editor that has
/// no window and saves after every change. The person sees those projects as tabs with a sparkle and can click
/// one to take it over; Claude's later commands for it then go to the window, so both see the same edits.
@MainActor final class Workspace: ObservableObject {
    static let shared = Workspace()
    var ui: Editor!
    /// background editors, by standardized project path
    @Published private(set) var background: [String: Editor] = [:]
    /// projects Claude has worked on in this run of Cutgenie (shown with a sparkle in the tab bar)
    @Published private(set) var claude: Set<String> = []

    static func norm(_ p: String) -> String { URL(fileURLWithPath: (p as NSString).expandingTildeInPath).standardizedFileURL.path }

    func attach(_ ed: Editor) {
        ui = ed
        Editor.willOpen = { [weak self] path in await self?.windowWillOpen(path) }
    }

    /// the window is about to open `path`: a background editor holding it saves and steps aside; the project the
    /// window is leaving is saved if Claude worked on it, so a background editor picks up the latest version
    func windowWillOpen(_ path: String) async {
        if let cur = ui.projectURL?.standardizedFileURL.path, cur != path, claude.contains(cur), ui.hasUnsavedChanges {
            _ = await ui.handle(["cmd": "save"])
        }
        if let bg = background[path] {
            if bg.hasUnsavedChanges { _ = await bg.handle(["cmd": "save"]) }
            bg.closeProject()
            background[path] = nil
        }
    }

    /// one command from the control port
    func route(_ cmd: [String: Any]) async -> [String: Any] {
        var c = cmd
        c["remote"] = true          // from Claude or a script: never wait on a question in the window
        let name = (c["cmd"] as? String) ?? ""
        guard let raw = c.removeValue(forKey: "project") as? String, !raw.isEmpty else { return await ui.handle(c) }
        let path = Self.norm(raw)
        claude.insert(path)
        let shown = ui.projectURL?.standardizedFileURL.path
        if name == "new_project" || name == "open" {
            // with nothing in the window, the project opens there; otherwise beside it, in the background
            c["path"] = path
            if shown == nil || shown == path { let r = await ui.handle(c); ProjectTabs.opened(path); return r }
            let ed = background[path] ?? { let e = Editor(); e.background = true; return e }()
            let r = await ed.handle(c)
            if r["error"] == nil { background[path] = ed; ProjectTabs.opened(path) } else if background[path] == nil { ed.closeProject() }
            return r
        }
        if shown == path { return await ui.handle(c) }
        if name == "close_project" {
            guard let bg = background.removeValue(forKey: path) else { return ["closed": ""] }
            bg.closeProject(); return ["closed": path]
        }
        var ed = background[path]
        if ed == nil {
            guard FileManager.default.fileExists(atPath: path) else { return ["ok": false, "error": "no project at \(path)"] }
            let e = Editor(); e.background = true
            let r = await e.handle(["cmd": "open", "path": path])
            if let err = r["error"] { e.closeProject(); return ["ok": false, "error": "could not open \(path): \(err)"] }
            background[path] = e; ProjectTabs.opened(path); ed = e
        }
        let r = await ed!.handle(c)
        // nobody is looking at this project: keep the file up to date after every change
        if ed!.hasUnsavedChanges, name != "save" { _ = await ed!.handle(["cmd": "save"]) }
        return r
    }
}
