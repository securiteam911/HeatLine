//
//  ManualConditionsSheet.swift
//  Heat Line
//
//  Manual entry is a first-class path, not a degraded one — with no location
//  the app still runs the whole model, it just uses the shade equation and says
//  so everywhere the result appears.
//
//  G4: each field holds a local @State String, the grouping separator is off,
//  parsing happens on commit, the keyboard has a Done toolbar, and temperature
//  accepts a minus sign because this app is used where it can be below zero.
//

import SwiftUI

struct ManualConditionsSheet: View {
    var onSubmit: (Double, Double, Double) -> Void

    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Field?

    @State private var temperature = ""
    @State private var humidity = ""
    @State private var wind = "2"

    private enum Field { case temperature, humidity, wind }

    private var parsed: (t: Double, rh: Double, v: Double)? {
        guard let t = Double(temperature.replacingOccurrences(of: ",", with: ".")),
              let rh = Double(humidity.replacingOccurrences(of: ",", with: ".")),
              let v = Double(wind.replacingOccurrences(of: ",", with: "."))
        else { return nil }
        guard rh >= 0, rh <= 100, v >= 0 else { return nil }
        return (t, rh, v)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HLSpace.lg) {
                    Text("Without a location the app cannot include sun load, so this "
                         + "will be a shade estimate. It is still a complete answer — "
                         + "the model runs on what you type.")
                        .hlFont(.body)
                        .foregroundColor(AppColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    field(label: "Air temperature",
                          detail: "Degrees Celsius. Negative values are allowed.",
                          text: $temperature, field: .temperature,
                          keyboard: .numbersAndPunctuation)

                    field(label: "Relative humidity",
                          detail: "Per cent, 0 to 100.",
                          text: $humidity, field: .humidity, keyboard: .decimalPad)

                    field(label: "Wind speed",
                          detail: "Metres per second. Leave at 2 if you are unsure.",
                          text: $wind, field: .wind, keyboard: .decimalPad)

                    PrimaryControl(title: "USE THESE CONDITIONS", enabled: parsed != nil) {
                        guard let parsed else { return }
                        onSubmit(parsed.t, parsed.rh, parsed.v)
                        dismiss()
                    }

                    if parsed == nil && !(temperature.isEmpty && humidity.isEmpty) {
                        Text("Enter a temperature, and a humidity between 0 and 100.")
                            .hlLabel()
                    }
                }
                .padding(HLSpace.lg)
            }
            .scrollIndicators(.hidden)
            .background(AppColor.surface.ignoresSafeArea())
            // Background tap dismisses the keyboard (G4).
            .contentShape(Rectangle())
            .onTapGesture { focused = nil }
            .navigationTitle("Conditions by hand")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focused = nil }
                }
            }
        }
    }

    private func field(label: String, detail: String, text: Binding<String>,
                       field: Field, keyboard: UIKeyboardType) -> some View {
        VStack(alignment: .leading, spacing: HLSpace.xxs) {
            Text(label).hlFont(.body).foregroundColor(AppColor.textPrimary)
            Text(detail).hlLabel()
            TextField("", text: text)
                .keyboardType(keyboard)
                .focused($focused, equals: field)
                .hlFont(.metric)
                .foregroundColor(AppColor.textPrimary)
                .padding(.vertical, HLSpace.sm)
                .overlay(alignment: .bottom) { BrokenRule(seed: label.count) }
                .frame(minHeight: HLShape.minHitTarget)
        }
    }
}
