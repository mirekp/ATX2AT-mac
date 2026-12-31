// SPDX-License-Identifier: MIT

import ATX2ATCore
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// Hides the Edit menu. Removing it would also remove Cmd-C, Cmd-V and the other shortcuts
    /// that the limit fields and the log need. SwiftUI can rebuild the menu, so check on every update.
    func applicationDidUpdate(_ notification: Notification) {
        let edit = NSApp.mainMenu?.items.first {
            ($0.submenu?.indexOfItem(withTarget: nil, andAction: #selector(NSText.copy(_:))) ?? -1) >= 0
        }
        if let edit, !edit.isHidden { edit.isHidden = true }
    }
}

@main
struct ATX2ATApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var viewModel = ConverterViewModel(
        service: Converter(),
        firmwareFile: Bundle.main.url(forResource: "ucafw121", withExtension: "hex"))

    var body: some Scene {
        Window("ATX2AT Smart Converter", id: "main") {
            MainView(viewModel: viewModel).task { await viewModel.poll() }
        }
        .windowResizability(.contentSize)
    }
}
