import SwiftUI

struct ContactSettingsView: View {
    @State private var name = EmergencyContact.current?.name ?? ""
    @State private var number = EmergencyContact.current?.number ?? ""
    @State private var status = ""

    private var validNumber: Bool { number.filter { $0.isNumber }.count >= 3 }

    var body: some View {
        Form {
            Section {
                TextField("Name (e.g. Anna)", text: $name).textContentType(.name)
                TextField("Phone number", text: $number)
                    .keyboardType(.phonePad)
                    .textContentType(.telephoneNumber)
            } footer: {
                Text("This person appears as a one-tap call on the watch's fall alert.")
            }

            Section {
                Button("Save and send to watch") { save() }
                    .disabled(!validNumber)
                if EmergencyContact.current != nil {
                    Button("Remove contact", role: .destructive) { remove() }
                }
            } footer: {
                if !status.isEmpty { Text(status) }
            }
        }
        .navigationTitle("Emergency contact")
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let c = EmergencyContact(name: trimmed.isEmpty ? "my contact" : trimmed, number: number)
        EmergencyContact.current = c
        SyncManager.shared.sendContact(c)
        status = "Saved. It will reach your watch shortly."
    }

    private func remove() {
        EmergencyContact.current = nil
        SyncManager.shared.sendContact(nil)
        name = ""; number = ""
        status = "Removed."
    }
}
