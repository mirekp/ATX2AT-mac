// SPDX-License-Identifier: MIT

import ATX2ATCore
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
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
