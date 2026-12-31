// SPDX-License-Identifier: MIT

import SwiftUI

struct FooterView: View {
    @ObservedObject var viewModel: ConverterViewModel
    @State private var confirmUpdate = false

    var body: some View {
        HStack {
            Circle().fill(viewModel.isConnected ? .green : .secondary).frame(width: 8, height: 8)
            Text(viewModel.message).foregroundStyle(.secondary).lineLimit(2)
            Spacer()
            if viewModel.isBusy { ProgressView().controlSize(.small) }
            Button("Update Firmware…") { confirmUpdate = true }
                .disabled(!viewModel.canUpdateFirmware)
                .help(viewModel.updateHelp)
        }
        .confirmationDialog("Update the firmware to \(viewModel.newFirmwareText)?", isPresented: $confirmUpdate) {
            Button("Update") { Task { await viewModel.updateFirmware() } }
        } message: {
            Text("Disconnect the motherboard and the ATX power supply first. Settings go back to factory defaults. Calibration is kept.")
        }
    }
}
