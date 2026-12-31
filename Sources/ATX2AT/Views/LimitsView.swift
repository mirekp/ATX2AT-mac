// SPDX-License-Identifier: MIT

import SwiftUI

struct LimitsView: View {
    @ObservedObject var viewModel: ConverterViewModel

    var body: some View {
        GroupBox("Current Limits") {
            HStack(spacing: 16) {
                Grid(alignment: .leading, verticalSpacing: 8) {
                    GridRow { Text("+5V"); field("+5V limit", $viewModel.limit5V); Text("A") }
                    GridRow { Text("+12V"); field("+12V limit", $viewModel.limit12V); Text("A") }
                    Button("Save") { Task { await viewModel.saveLimits() } }
                }
                Spacer()
                DIPSwitchView(on: viewModel.dipSwitches ?? Array(repeating: false, count: 6))
                    .opacity(viewModel.dipSwitches == nil ? 0.4 : 1)
            }
            .padding(8)
        }
        .disabled(!viewModel.canEditLimits)
    }

    private func field(_ label: String, _ text: Binding<String>) -> some View {
        TextField(label, text: text).labelsHidden().frame(width: 60).multilineTextAlignment(.trailing)
    }
}
