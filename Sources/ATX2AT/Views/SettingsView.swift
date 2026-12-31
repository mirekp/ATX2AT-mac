// SPDX-License-Identifier: MIT

import SwiftUI

struct SettingsView: View {
    @ObservedObject var viewModel: ConverterViewModel
    @State private var confirmReset = false

    var body: some View {
        GroupBox("Settings") {
            Grid(alignment: .leading, verticalSpacing: 8) {
                GridRow {
                    Text("Screensaver")
                    Picker("Screensaver", selection: $viewModel.screensaver) {
                        ForEach(viewModel.screensaverOptions) { Text($0.name).tag($0.id) }
                    }
                    Button("Save") { Task { await viewModel.saveScreensaver() } }
                }
                GridRow {
                    Text("Slow-Blow Delay")
                    Picker("Slow-Blow Delay", selection: $viewModel.slowBlow) {
                        ForEach(viewModel.slowBlowOptions) { Text($0.name).tag($0.id) }
                    }
                    Button("Save") { Task { await viewModel.saveSlowBlow() } }
                }
                GridRow {
                    Text("Power Button")
                    Picker("Power Button", selection: $viewModel.isATSwitch) {
                        Text("ATX (Momentary)").tag(false)
                        Text("AT (Latching)").tag(true)
                    }
                    Button("Save") { Task { await viewModel.saveSwitchType() } }
                }
                .disabled(!viewModel.canEditSwitchType)
                Button("Factory Reset…") { confirmReset = true }
            }
            .labelsHidden()
            .padding(8)
            .frame(maxWidth: .infinity)
        }
        .disabled(!viewModel.canEditSettings)
        .confirmationDialog("Reset all settings to factory defaults?", isPresented: $confirmReset) {
            Button("Factory Reset", role: .destructive) { Task { await viewModel.factoryReset() } }
        } message: {
            Text("This resets the current limits for every switch position, the timers and the button type. Calibration is kept.")
        }
    }
}
