// SPDX-License-Identifier: MIT

import SwiftUI

struct StatusView: View {
    @ObservedObject var viewModel: ConverterViewModel
    @Binding var showLog: Bool

    var body: some View {
        GroupBox("Status") {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                        info("Firmware", viewModel.firmwareText)
                        info("Power", viewModel.powerText)
                        info("ATX Power Good", viewModel.powerGoodText)
                        info("eFuse Type", viewModel.fuseText)
                    }
                    Spacer()
                    powerButton
                }
                Divider()
                readings
                Spacer(minLength: 0)
                HStack {
                    Button("Reset Max") { viewModel.resetPeak() }
                    Button(viewModel.connectButtonTitle) { Task { await viewModel.toggleConnection() } }
                        .disabled(viewModel.isBusy)
                    Spacer()
                    Toggle("Show Log", isOn: $showLog)
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private var powerButton: some View {
        VStack(spacing: 6) {
            Text("Power Switch").bold()
            Button { Task { await viewModel.togglePower() } } label: {
                Text(viewModel.powerButtonTitle).font(.title3).frame(width: 84, height: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(viewModel.isPowerOn ? .red : .green)
            .disabled(!viewModel.canSwitchPower)
            .help(viewModel.powerButtonHelp)
        }
    }

    private var readings: some View {
        Grid(alignment: .trailing, horizontalSpacing: 24, verticalSpacing: 6) {
            GridRow {
                Text("").gridColumnAlignment(.leading)
                Text("+5V").bold()
                Text("+12V").bold()
            }
            ForEach(viewModel.readings) { reading in
                GridRow {
                    Text(reading.id)
                    Group {
                        Text(reading.value5V)
                        Text(reading.value12V)
                    }
                    .monospacedDigit()
                    .foregroundStyle(reading.isPeak ? Color.secondary : .blue)
                    .frame(width: 70, alignment: .trailing)
                }
            }
        }
    }

    private func info(_ name: String, _ value: String) -> some View {
        GridRow {
            Text(name)
            Text(value).foregroundStyle(.blue)
        }
    }
}
