//
//  SetupView.swift
//  Heat Line
//
//  The profile that changes the maths, and the method behind it.
//
//  There is no ACCOUNT section: this app has no accounts. Everything is local,
//  and Erase All Data is the one destructive control.
//
//  METHOD names all five source models in the app itself, not only in a store
//  listing — the disclaimer belongs where the advice is given.
//

import SwiftUI

struct SetupView: View {
    @EnvironmentObject private var app: AppState
    @State private var confirmingErase = false
    @State private var erasing = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: HLSpace.md) {
                    if let days = app.revertPromptDays {
                        revertPrompt(days: days)
                    }
                    youSection
                    conditionsSection
                    appearanceSection
                    methodSection
                    dataSection
                }
                .padding(.horizontal, HLSpace.lg)
                .padding(.bottom, HLSpace.xl)
            }
            .scrollIndicators(.hidden)
            .background(AppColor.surface.ignoresSafeArea())
            .navigationTitle("Setup")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // MARK: - The seven-day prompt

    private func revertPrompt(days: Int) -> some View {
        VStack(alignment: .leading, spacing: HLSpace.sm) {
            Rectangle().fill(AppColor.accent).frame(height: 3)
            Text(Acclimatisation.revertPrompt(days: days))
                .hlFont(.body)
                .foregroundColor(AppColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: HLSpace.sm) {
                // Pre-selected, but confirmable. Never switched silently.
                PrimaryControl(title: "SWITCH BACK") { app.resolveRevertPrompt(revert: true) }
                SecondaryControl(title: "KEEP") { app.resolveRevertPrompt(revert: false) }
            }
        }
        .padding(.top, HLSpace.sm)
    }

    // MARK: - YOU

    private var youSection: some View {
        RuledSection(title: "You", seed: 71) {
            VStack(alignment: .leading, spacing: 0) {
                RuledRow(label: "Acclimatisation",
                         detail: acclimatisationDetail, seed: 72) {
                    EmptyView()
                }

                HStack(spacing: 0) {
                    ForEach(AcclimatisationState.allCases, id: \.rawValue) { state in
                        Button {
                            guard canSelect(state) else { return }
                            var profile = app.profile
                            profile.acclimatisation = state
                            app.profile = profile
                            // It changes every number in the app, so it should
                            // feel deliberate.
                            Haptics.impact(.rigid)
                        } label: {
                            Text(state.name)
                                .hlFont(.body)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, HLSpace.sm)
                                .background(app.profile.acclimatisation == state
                                            ? AppColor.accent : Color.clear)
                                .foregroundColor(app.profile.acclimatisation == state
                                                 ? AppColor.surface
                                                 : (canSelect(state) ? AppColor.textPrimary
                                                                     : AppColor.textSecondary))
                        }
                        .buttonStyle(.plain)
                        .disabled(!canSelect(state))
                    }
                }
                .overlay(Rectangle().stroke(AppColor.textSecondary, lineWidth: 1))
                .frame(minHeight: HLShape.minHitTarget)
                .padding(.vertical, HLSpace.xs)

                if !app.isAcclimatisedSelectable {
                    Text("Acclimatised becomes available once you have logged seven days "
                         + "of exposure in the last fourteen. Right now you have "
                         + "\(exposureCount).")
                        .hlLabel()
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, HLSpace.sm)
                }

                BrokenRule(seed: 73)

                ringRow(title: "Default workload",
                        options: WorkloadClass.allCases.map(\.name),
                        glyphs: WorkloadClass.allCases.map(\.glyph),
                        index: Binding(
                            get: { WorkloadClass.allCases.firstIndex(
                                of: app.profile.defaultWorkload) ?? 1 },
                            set: { var p = app.profile
                                   p.defaultWorkload = WorkloadClass.allCases[$0]
                                   app.profile = p }))

                ringRow(title: "Default clothing",
                        options: ClothingKind.allCases.map(\.name),
                        glyphs: ClothingKind.allCases.map(\.glyph),
                        index: Binding(
                            get: { ClothingKind.allCases.firstIndex(
                                of: app.profile.defaultClothing) ?? 0 },
                            set: { var p = app.profile
                                   p.defaultClothing = ClothingKind.allCases[$0]
                                   app.profile = p }))
            }
        }
    }

    private func ringRow(title: String, options: [String],
                         glyphs: [DialGlyph.Kind], index: Binding<Int>) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            DialRing(title: title, options: options, glyphs: glyphs, index: index)
                .padding(.vertical, HLSpace.sm)
            BrokenRule(seed: title.count)
        }
    }

    private func canSelect(_ state: AcclimatisationState) -> Bool {
        state == .unacclimatised || app.isAcclimatisedSelectable
    }

    private var exposureCount: String {
        let n = Acclimatisation.exposureDayCount(app.document.exposureDays, asOf: Date())
        return n == 1 ? "1 day" : "\(n) days"
    }

    private var acclimatisationDetail: String {
        var text = "Acclimatisation takes 7–14 days of progressive exposure and is "
            + "largely lost after about a week away from heat. It selects which half "
            + "of the published work/rest table this app reads — worth up to 3 °C of "
            + "heat load."
        if let last = app.document.lastExposure {
            text += "\n\nLast logged exposure: " + HLFormat.dayMonth.string(from: last) + "."
        }
        return text
    }

    // MARK: - CONDITIONS

    private var conditionsSection: some View {
        RuledSection(title: "Conditions", seed: 74) {
            VStack(alignment: .leading, spacing: 0) {
                RuledRow(label: "Location",
                         detail: locationDetail, seed: 75)

                RuledRow(label: "Temperature", seed: 76) {
                    unitPicker(options: TemperatureUnit.allCases.map(\.name),
                               selected: app.settings.temperatureUnit == .celsius ? 0 : 1) { i in
                        var s = app.settings
                        s.temperatureUnit = i == 0 ? .celsius : .fahrenheit
                        app.settings = s
                    }
                }

                RuledRow(label: "Volume", seed: 77) {
                    unitPicker(options: VolumeUnit.allCases.map(\.name),
                               selected: app.settings.volumeUnit == .millilitres ? 0 : 1) { i in
                        var s = app.settings
                        s.volumeUnit = i == 0 ? .millilitres : .ounces
                        app.settings = s
                    }
                }

                Text("Units are for display only. The heat-stress tables are published "
                     + "in Celsius, so the maths stays in Celsius and conversion happens "
                     + "at the edge — the thresholds are never re-tabulated.")
                    .hlLabel()
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, HLSpace.xs)
            }
        }
    }

    private var locationDetail: String {
        if app.location.isDenied {
            return "Location is off. Working from what you enter — without a location "
                + "the app can't include sun load, so results are shade estimates. "
                + "Turn it on in iOS Settings if you want measured readings."
        }
        if let name = app.document.lastKnownPlaceName {
            return "Last reading from \(name)."
        }
        return "Requested on the Dial the first time you ask for a reading."
    }

    private func unitPicker(options: [String], selected: Int,
                            onSelect: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.offset) { index, name in
                Button {
                    onSelect(index)
                    Haptics.selection()
                } label: {
                    Text(name)
                        .hlFont(.body)
                        .frame(minWidth: 52)
                        .padding(.vertical, HLSpace.xs)
                        .background(selected == index ? AppColor.accent : Color.clear)
                        .foregroundColor(selected == index
                                         ? AppColor.surface : AppColor.textPrimary)
                }
                .buttonStyle(.plain)
            }
        }
        .overlay(Rectangle().stroke(AppColor.textSecondary, lineWidth: 1))
        .frame(minHeight: 44)
    }

    // MARK: - Appearance

    private var appearanceSection: some View {
        RuledSection(title: "Appearance", seed: 78) {
            VStack(alignment: .leading, spacing: 0) {
                RuledRow(label: "Theme", seed: 79) {
                    unitPicker(options: ThemePreference.allCases.map(\.name),
                               selected: ThemePreference.allCases.firstIndex(
                                of: app.settings.theme) ?? 0) { i in
                        var s = app.settings
                        s.theme = ThemePreference.allCases[i]
                        app.settings = s
                    }
                }
                RuledRow(label: "Replay onboarding",
                         detail: "The six pages that teach the model.", seed: 80) {
                    Button("Replay") {
                        app.hasOnboarded = false
                    }
                    .hlFont(.body)
                    .foregroundColor(AppColor.accent)
                    .frame(minHeight: 44)
                }
            }
        }
    }

    // MARK: - METHOD

    private var methodSection: some View {
        RuledSection(title: "Method", seed: 81) {
            VStack(alignment: .leading, spacing: HLSpace.md) {
                DisclaimerBlock()
                BrokenRule(seed: 82)

                MethodRow(name: "Stull (2011) wet-bulb approximation",
                          what: "Turns air temperature and humidity into a natural "
                              + "wet-bulb temperature. Valid roughly 5–50 °C and "
                              + "5–99 % humidity; outside that the app marks the "
                              + "result as an estimate.")
                MethodRow(name: "Haurwitz clear-sky irradiance",
                          what: "Estimates how much sun would reach you on a clear "
                              + "day, from solar elevation and day of year.")
                MethodRow(name: "Kasten–Czeplak cloud attenuation",
                          what: "Reduces that figure for the cloud cover actually "
                              + "reported.")
                MethodRow(name: "Globe-temperature parameterisation",
                          what: "Tg = T + (0.0189·S) / (v^0.58 + 0.05), with wind "
                              + "corrected from the 10 m measurement height to "
                              + "working height by a factor of 0.62 and floored at "
                              + "0.5 m/s. This is the least certain link in the chain "
                              + "and the app says so rather than hiding it.")
                MethodRow(name: "ISO 7243 WBGT weighting",
                          what: "0.7·Tw + 0.2·Tg + 0.1·T in sun; 0.7·Tw + 0.3·T in "
                              + "shade or at night. The sun/shade ring switches the "
                              + "equation, not a coefficient.")
                MethodRow(name: "ACGIH TLV-style work/rest allocation",
                          what: "The published thresholds per workload class and "
                              + "acclimatisation state, interpolated between band "
                              + "midpoints rather than snapped. Because the published "
                              + "rows for light work sit less than a degree apart, the "
                              + "ratio can step by a full band across half a degree — "
                              + "the band edges are drawn on the ladder so you can see "
                              + "it coming.")
                MethodRow(name: "NIOSH/OSHA fluid guidance",
                          what: "Rate by workload, increased in higher heat, with hard "
                              + "ceilings of 1.5 litres in an hour and 12 litres in a "
                              + "day. Over-drinking in heat carries its own risk.")

                BrokenRule(seed: 83)
                Text("Weather data by Open-Meteo.com, licensed CC BY 4.0. Sun load is "
                     + "modelled from cloud cover, solar elevation and day of year — it "
                     + "is not measured, because no consumer weather service reports "
                     + "shortwave radiation reliably.")
                    .hlLabel()
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Data

    private var dataSection: some View {
        RuledSection(title: "Data", seed: 84) {
            VStack(alignment: .leading, spacing: HLSpace.sm) {
                Text("Everything this app records stays on this device. There is no "
                     + "account, nothing is uploaded, and nothing is shared.")
                    .hlFont(.body)
                    .foregroundColor(AppColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                SecondaryControl(title: erasing ? "ERASING…" : "ERASE ALL DATA",
                                 enabled: !erasing) {
                    confirmingErase = true
                }
            }
            .alert("Erase everything?", isPresented: $confirmingErase) {
                Button("Cancel", role: .cancel) { }
                Button("Erase", role: .destructive) {
                    erasing = true
                    Haptics.notify(.warning)
                    Task {
                        await app.eraseAllData()
                        erasing = false
                    }
                }
            } message: {
                Text("This deletes every logged shift, your acclimatisation record and "
                     + "your cached conditions. It can't be undone.")
            }
        }
    }
}

struct MethodRow: View {
    let name: String
    let what: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name)
                .hlFont(.body)
                .foregroundColor(AppColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(what)
                .hlLabel()
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
