// SPDX-License-Identifier: MIT

import SwiftUI

/// Shows the switches on the converter. They can only be moved by hand.
struct DIPSwitchView: View {
    let on: [Bool]

    var body: some View {
        VStack(spacing: 4) {
            HStack { Text("ON"); Spacer(); Text("KXK") }
            HStack(spacing: 8) {
                ForEach(on.indices, id: \.self) { i in
                    VStack(spacing: 3) {
                        ZStack(alignment: on[i] ? .top : .bottom) {
                            Rectangle().fill(.black.opacity(0.45)).frame(width: 12, height: 32)
                            Rectangle().fill(.white).frame(width: 12, height: 13)
                        }
                        Text("\(i + 1)")
                    }
                }
            }
        }
        .font(.system(size: 11, weight: .bold))
        .foregroundStyle(.white)
        .padding(8)
        .background(Color(red: 0.85, green: 0.29, blue: 0.36))
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("DIP switches")
        .accessibilityValue(on.indices.map { "\($0 + 1) \(on[$0] ? "on" : "off")" }.joined(separator: ", "))
    }
}
