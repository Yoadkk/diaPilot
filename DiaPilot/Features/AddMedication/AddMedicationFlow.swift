import SwiftUI

struct AddMedicationFlow: View {
    @Environment(\.dismiss) private var dismiss
    let store: MedicationStore
    @State private var model = AddMedicationFormModel()

    var body: some View {
        NavigationStack {
            if model.selectedProduct == nil {
                CatalogSearchStep(model: model, store: store)
                    .navigationTitle("Add Medication")
                    .toolbar { cancelToolbar }
            } else {
                MedicationSetupStep(model: model, store: store)
                    .navigationTitle("Set Up Medication")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { setupToolbar }
            }
        }
        .tint(DiaPilotStyle.appPrimary)
        .interactiveDismissDisabled(model.isSaving)
        .alert("Medication wasn’t added", isPresented: errorIsPresented) {
            Button("OK", role: .cancel) { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "Please review the details and try again.")
        }
    }

    @ToolbarContentBuilder
    private var cancelToolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") { dismiss() }
        }
    }

    @ToolbarContentBuilder
    private var setupToolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Back", systemImage: "chevron.left") { model.returnToSearch() }
                .disabled(model.isSaving)
        }
        ToolbarItem(placement: .confirmationAction) {
            Button("Add") { Task { await save() } }
                .fontWeight(.semibold)
                .disabled(model.isSaving)
                .accessibilityIdentifier("setup-add")
        }
    }

    private var errorIsPresented: Binding<Bool> {
        Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )
    }

    private func save() async {
        model.isSaving = true
        defer { model.isSaving = false }
        do {
            var input = try model.makeInput()
            if input.reminderEnabled {
                if !(await store.requestReminderAuthorization()) {
                    model.reminderEnabled = false
                    input = try model.makeInput()
                }
            } else if input.printedExpirationDate != nil || input.afterOpeningLifetimeDays != nil {
                // Asking while the user saves expiration details keeps the system prompt contextual.
                _ = await store.requestReminderAuthorization()
            }
            if input.alarm?.isEnabled == true {
                let authorization = await store.requestAlarmAuthorization()
                if !authorization.isAuthorized {
                    model.alarmEnabled = false
                    model.alarmPermissionMessage = authorization.permissionDeniedMessage
                    input = try model.makeInput()
                }
            }
            try await store.addMedication(input)
            dismiss()
        } catch {
            model.errorMessage = (error as? LocalizedError)?.errorDescription
                ?? "Medication could not be saved."
        }
    }
}

private struct CatalogSearchStep: View {
    @Bindable var model: AddMedicationFormModel
    let store: MedicationStore

    private var results: [CatalogMedicationPresentation] {
        store.catalogResults(matching: model.query)
    }

    var body: some View {
        List {
            Section {
                ForEach(results) { product in
                    Button { model.select(product) } label: {
                        CatalogProductRow(
                            product: product,
                            visual: store.visual(for: product)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(accessibilityIdentifier(for: product))
                }
            } footer: {
                Text("Catalog details help identify the product. Your own logging plan is configured next.")
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(DiaPilotStyle.appBackground)
        .searchable(text: $model.query, prompt: "Brand, ingredient, or presentation")
        .overlay {
            if results.isEmpty {
                ContentUnavailableView.search(text: model.query)
            }
        }
    }

    private func accessibilityIdentifier(for product: CatalogMedicationPresentation) -> String {
        if results.first(where: { $0.catalogID == product.catalogID })?.presentationID == product.presentationID {
            return "catalog-product-\(product.catalogID)"
        }
        return "catalog-presentation-\(product.presentationID)"
    }
}

private struct CatalogProductRow: View {
    let product: CatalogMedicationPresentation
    let visual: MedicationVisual

    var body: some View {
        HStack(spacing: 12) {
            MedicationDeviceImage(visual: visual)
                .frame(width: 74, height: 60)
            VStack(alignment: .leading, spacing: 5) {
                Text(product.name)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                Text(product.ingredient)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                Text([product.presentation, product.strength].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

private struct MedicationSetupStep: View {
    @Bindable var model: AddMedicationFormModel
    let store: MedicationStore
    @FocusState private var focusedField: Field?
    @State private var showsNotificationPermissionAlert = false

    private enum Field: Hashable { case amount, lifetime, quantity }

    var body: some View {
        Form {
            productSection
            loggingSection
            if model.deliveryMethod.supportsPhysicalInstances { instanceSection }
            intentionSection
            alarmSection
            notesSection
            safetySection
        }
        .scrollContentBackground(.hidden)
        .background(DiaPilotStyle.appBackground)
        .disabled(model.isSaving)
        .overlay {
            if model.isSaving { ProgressView("Adding medication") }
        }
    }

    private var productSection: some View {
        Section("Medication") {
            if let product = model.selectedProduct {
                MedicationDeviceImage(visual: store.visual(for: product))
                    .frame(height: 96)
                    .frame(maxWidth: .infinity)
                LabeledContent("Product", value: product.name)
                LabeledContent("Presentation", value: product.presentation)
                if !product.strength.isEmpty { LabeledContent("Strength", value: product.strength) }
                if product.availableDeliveryMethods.count > 1 {
                    Picker("Using as", selection: $model.deliveryMethod) {
                        ForEach(product.availableDeliveryMethods, id: \.rawValue) { method in
                            Text(method.displayName).tag(method)
                        }
                    }
                } else {
                    LabeledContent("Using as", value: model.deliveryMethod.displayName)
                }
                DatePicker("Started", selection: $model.startDate, in: ...Date.now, displayedComponents: .date)
            }
        }
    }

    private var loggingSection: some View {
        Section {
            HStack {
                TextField("Amount", text: $model.amountText)
                    .keyboardType(.decimalPad)
                    .focused($focusedField, equals: .amount)
                    .multilineTextAlignment(.trailing)
                    .accessibilityIdentifier("setup-default-amount")
                Text(model.selectedProduct?.logUnit.displayName ?? "")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Quick Log Default")
        } footer: {
            Text("This is only a logging shortcut you enter. diaPilot does not recommend a dose.")
        }
    }

    private var instanceSection: some View {
        Section {
            TextField("In-use lifetime in days (optional)", text: $model.afterOpeningDaysText)
                .keyboardType(.numberPad)
                .focused($focusedField, equals: .lifetime)
                .accessibilityIdentifier("setup-lifetime-days")
            Toggle("Add printed expiration", isOn: $model.hasPrintedExpiration)
            if model.hasPrintedExpiration {
                DatePicker("Printed expiration", selection: $model.printedExpirationDate, displayedComponents: .date)
            }
            HStack {
                TextField("Starting quantity (optional)", text: $model.initialQuantityText)
                    .keyboardType(.decimalPad)
                    .focused($focusedField, equals: .quantity)
                    .accessibilityIdentifier("setup-starting-quantity")
                Text(model.selectedProduct?.logUnit.displayName ?? "")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Current Device or Package")
        } footer: {
            Text("Use the package or pharmacy label. When two expiration dates apply, diaPilot uses the earlier one and can alert you one day before.")
        }
    }

    private var intentionSection: some View {
        Section {
            Picker("Tracking pattern", selection: $model.usageType) {
                Text("Flexible").tag(MedicationUsageType.other)
                Text("Planned").tag(MedicationUsageType.scheduled)
                Text("As needed").tag(MedicationUsageType.asNeeded)
            }
            if model.usageType != .asNeeded {
                Toggle("Add a regular time", isOn: $model.tracksIntention)
            }
            if model.tracksIntention {
                Picker("Frequency", selection: $model.scheduleFrequency) {
                    Text("Daily").tag(ScheduleFrequency.daily)
                    Text("Weekly").tag(ScheduleFrequency.weekly)
                }
                if model.scheduleFrequency == .weekly {
                    Picker("Day", selection: $model.scheduleWeekday) {
                        ForEach(WeekdayOption.all) { option in
                            Text(option.name).tag(option.id)
                        }
                    }
                }
                DatePicker("Time", selection: $model.scheduleTime, displayedComponents: .hourAndMinute)
                Toggle("Reminder", isOn: $model.reminderEnabled)
                    .accessibilityHint("Requests notification permission when enabled")
            }
        } header: {
            Text("Routine & Reminder")
        } footer: {
            Text(model.usageType == .asNeeded
                 ? "As-needed logs can vary each time and do not create a fixed schedule."
                 : "This is a plan you define for tracking. It is not inferred from catalog dosing information.")
        }
        .onChange(of: model.usageType) {
            if model.usageType == .asNeeded {
                model.tracksIntention = false
                model.reminderEnabled = false
            }
        }
        .onChange(of: model.tracksIntention) {
            if !model.tracksIntention { model.reminderEnabled = false }
        }
        .onChange(of: model.reminderEnabled) { _, enabled in
            guard enabled else { return }
            Task { await requestNotificationAuthorization() }
        }
        .alert("Notifications are turned off", isPresented: $showsNotificationPermissionAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Allow notifications in Settings to receive diaPilot medication reminders.")
        }
    }

    private var alarmSection: some View {
        Section {
            Toggle("Medication alarm", isOn: $model.alarmEnabled)
                .accessibilityHint("Uses a system alarm on iOS 26 or a notification fallback on earlier iOS versions")
            if model.alarmEnabled {
                Picker("Repeats", selection: $model.alarmFrequency) {
                    Text("Daily").tag(ScheduleFrequency.daily)
                    Text("Weekly").tag(ScheduleFrequency.weekly)
                }
                if model.alarmFrequency == .weekly {
                    Picker("Day", selection: $model.alarmWeekday) {
                        ForEach(WeekdayOption.all) { option in
                            Text(option.name).tag(option.id)
                        }
                    }
                }
                DatePicker("Time", selection: $model.alarmTime, displayedComponents: .hourAndMinute)
            }
        } header: {
            Text("Alarm")
        } footer: {
            Text(MedicationAlarmDelivery.current == .systemAlarm
                 ? "Uses an Apple-supported diaPilot system alarm. It does not add an alarm to the Clock app."
                 : "This iOS version uses a time-sensitive notification fallback. Regular medication notifications remain separate.")
        }
        .disabled(model.usageType == .asNeeded)
        .onChange(of: model.usageType) {
            if model.usageType == .asNeeded { model.alarmEnabled = false }
        }
        .onChange(of: model.alarmEnabled) { _, enabled in
            guard enabled else { return }
            Task { await requestAlarmAuthorization() }
        }
        .alert("Medication alarms are turned off", isPresented: alarmPermissionIsPresented) {
            Button("Open Settings") { openSettings() }
            Button("Not Now", role: .cancel) {}
        } message: {
            Text(model.alarmPermissionMessage ?? MedicationAlarmDelivery.current.permissionDeniedMessage)
        }
    }

    private var notesSection: some View {
        Section("Notes") {
            TextField("Optional notes", text: $model.notes, axis: .vertical)
                .lineLimit(2...5)
                .accessibilityIdentifier("setup-notes")
        }
    }

    private var safetySection: some View {
        Section {
            Label("diaPilot records what you report and does not provide dosing advice.", systemImage: "info.circle")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func requestNotificationAuthorization() async {
        guard await store.requestReminderAuthorization() else {
            model.reminderEnabled = false
            showsNotificationPermissionAlert = true
            return
        }
    }

    private var alarmPermissionIsPresented: Binding<Bool> {
        Binding(
            get: { model.alarmPermissionMessage != nil },
            set: { if !$0 { model.alarmPermissionMessage = nil } }
        )
    }

    private func requestAlarmAuthorization() async {
        let result = await store.requestAlarmAuthorization()
        guard result.isAuthorized else {
            model.alarmEnabled = false
            model.alarmPermissionMessage = result.permissionDeniedMessage
            return
        }
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

private struct WeekdayOption: Identifiable {
    let id: Int
    let name: String

    static let all: [WeekdayOption] = {
        let symbols = Calendar.current.weekdaySymbols
        return symbols.enumerated().map { WeekdayOption(id: $0.offset + 1, name: $0.element) }
    }()
}
