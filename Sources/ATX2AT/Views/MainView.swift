// SPDX-License-Identifier: MIT

import SwiftUI

struct MainView: View {
    @ObservedObject var viewModel: ConverterViewModel
    @AppStorage("showLog") private var showLog = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                StatusView(viewModel: viewModel, showLog: $showLog).frame(width: 330)
                VStack(spacing: 12) {
                    SettingsView(viewModel: viewModel)
                    LimitsView(viewModel: viewModel)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            FooterView(viewModel: viewModel)
            if showLog { LogView(text: viewModel.logText) }
        }
        .padding(16)
        .frame(width: 780)
    }
}
