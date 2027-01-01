//
//  DeveloperParameterSlider.swift
//  RunProcess
//
//  开发与调试页的统一整数滑块行：标题、滑块和当前值。
//

import SwiftUI

struct DeveloperParameterSlider: View {
    let titleKey: String
    @Binding var value: Int
    let formatKey: String?
    let range: ClosedRange<Int>
    let step: Int
    let onValueChange: (Int) -> Void

    init(titleKey: String,
         value: Binding<Int>,
         formatKey: String? = nil,
         range: ClosedRange<Int>,
         step: Int,
         onValueChange: @escaping (Int) -> Void = { _ in }) {
        self.titleKey = titleKey
        self._value = value
        self.formatKey = formatKey
        self.range = range
        self.step = step
        self.onValueChange = onValueChange
    }

    var body: some View {
        LabeledContent(NSLocalizedString(titleKey, comment: "")) {
            HStack(spacing: 8) {
                Slider(
                    value: sliderValue,
                    in: Double(range.lowerBound)...Double(range.upperBound),
                    step: Double(step)
                )
                .frame(minWidth: 120, idealWidth: 180, maxWidth: 220)
                .accessibilityLabel(Text(NSLocalizedString(titleKey, comment: "")))
                .accessibilityValue(Text(displayValue))

                Text(displayValue)
                    .font(.system(size: 12, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    private var sliderValue: Binding<Double> {
        Binding(
            get: { Double(value) },
            set: { newValue in
                let nextValue = Int(newValue.rounded())
                guard nextValue != value else { return }
                value = nextValue
                onValueChange(nextValue)
            }
        )
    }

    private var displayValue: String {
        let format = formatKey.map { NSLocalizedString($0, comment: "") } ?? "%ld"
        return String(format: format, value)
    }
}
