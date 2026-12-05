// Indstillinger som i iOS: få rækker på forsiden, detaljer et niveau nede.
import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var confirmReset = false

    var body: some View {
        @Bindable var app = app
        NavigationStack {
            List {
                Section {
                    Toggle(isOn: $app.s.practice) {
                        Label { Text("Øve-tilstand") } icon: { SettingsIcon(symbol: "graduationcap.fill", color: .orange) }
                    }
                } footer: {
                    Text("Skriver ikke til Instagram. Alt andet kører som ved et show.")
                }

                Section {
                    link("Instagram", "person.crop.circle.fill", .pink) { InstagramSettings() }
                    link("TikTok", "music.note", .black) { TikTokSettings() }
                    link("Skabeloner", "text.quote", .purple) { TemplatesView() }
                    link("Låseskærm", "lock.iphone", .indigo) { LockSettings() }
                    link("Noter", "note.text", .yellow) { NoteSettings() }
                    link("Google", "magnifyingglass", .blue) { GoogleSettings() }
                    link("Afsløring", "sparkles", .orange) { RevealSettings() }
                    link("Relæ", "antenna.radiowaves.left.and.right", .green) { RelaySettings() }
                }

                Section {
                    link("Log", "list.bullet.rectangle", .gray) { LogView() }
                }

                Section {
                    Button(role: .destructive) { confirmReset = true } label: {
                        Label { Text("Tilbage til standard") } icon: { SettingsIcon(symbol: "arrow.counterclockwise", color: .red) }
                    }
                } footer: {
                    Text("Alle indstillinger som fra start, også øve-tilstand. Skabeloner, standard-bioer, login, rum-kode og urskrift bevares.\n\nBio \(version)")
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .confirmationDialog("Sæt alle indstillinger tilbage til standard?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Tilbage til standard", role: .destructive) {
                    app.s = app.s.restoredToDefaults()
                    app.add(.info, "Indstillinger sat tilbage til standard")
                }
                Button("Annuller", role: .cancel) { }
            }
            .navigationTitle("Indstillinger")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Færdig") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
        .tint(Theme.accent)
    }

    private func link<D: View>(_ title: String, _ symbol: String, _ color: Color, @ViewBuilder _ dest: () -> D) -> some View {
        NavigationLink {
            dest()
        } label: {
            Label { Text(title) } icon: { SettingsIcon(symbol: symbol, color: color) }
        }
    }

    private var version: String {
        let i = Bundle.main.infoDictionary
        return "\(i?["CFBundleShortVersionString"] as? String ?? "?") (\(i?["CFBundleVersion"] as? String ?? "?"))"
    }
}

// MARK: Instagram

struct InstagramSettings: View {
    @Environment(AppState.self) private var app

    var body: some View {
        @Bindable var app = app
        Form {
            Section {
                Toggle("Skriv i Instagram-bioen", isOn: $app.s.useInstagram)
            }
            Section {
                if app.loggedIn {
                    LabeledContent("Konto", value: app.username.isEmpty ? "Logget ind" : "@\(app.username)")
                    TextField("Brugernavn, fx danieltryller", text: $app.s.igUser)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Test forbindelse") { Task { await app.refreshProfile() } }
                    Button("Åbn profil i Instagram") { app.openProfile() }
                    Button("Log ud", role: .destructive) { Task { await app.logout() } }
                } else {
                    Button("Log ind på Instagram") {
                        app.settingsOpen = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { app.loginOpen = true }
                    }
                }
            }

            Section {
                Text(app.currentBio.isEmpty ? "–" : app.currentBio).foregroundStyle(.secondary)
            } header: { Text("Bio på Instagram nu") }

            Section {
                TextEditor(text: $app.s.defaultBio).frame(minHeight: 80)
                Button("Brug bioen fra Instagram nu") { app.s.defaultBio = app.currentBio }
                    .disabled(app.currentBio.isEmpty)
            } header: { Text("Standard-bio") } footer: {
                Text("Den sættes tilbage ved Nulstil. Gemmes automatisk første gang, du logger ind.")
            }

            Section("Avanceret") {
                Picker("Metode", selection: $app.s.method) {
                    Text("Auto (anbefalet)").tag("auto")
                    Text("Profil-formular").tag("web")
                    Text("Kun bio (app-kald)").tag("bio")
                }
                Stepper("Mindst \(Int(app.s.minGap)) sek. mellem ændringer", value: $app.s.minGap, in: 5...120, step: 5)
            }
        }
        .navigationTitle("Instagram")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: Noter

struct NoteSettings: View {
    @Environment(AppState.self) private var app

    var body: some View {
        @Bindable var app = app
        Form {
            Section {
                Button {
                    app.settingsOpen = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { app.notesOpen = true }
                } label: {
                    Label("Åbn Noter", systemImage: "play.fill").bold()
                }
            } footer: {
                Text("Tilskueren skriver i noten og trykker ✓ (Færdig) eller tilbage. Så tager Bio teksten. Tilbage til Bio: 5 hurtige tryk øverst til højre, eller hold øverst til venstre i 1 sek.")
            }

            Section {
                Picker("Åbner i", selection: $app.s.noteOpen) {
                    Text("Tom note").tag("ny")
                    Text("Notelisten").tag("liste")
                }
                Button("Nulstil noterne til eksempler", role: .destructive) { app.resetNotes() }
            } header: { Text("Noter-appen") } footer: {
                Text("Kun noter, der oprettes, mens Noter er åben, bliver brugt. Ret gerne listens noter i Noter, så de ligner dine egne (\(app.fakeNotes.count) noter).")
            }

            Section {
                Picker("Tag", selection: $app.s.noteMode) {
                    ForEach(NoteInput.modes, id: \.id) { m in Text(m.label).tag(m.id) }
                }
                Picker("Skriv i feltet", selection: $app.s.noteField) {
                    ForEach(fieldChoices, id: \.self) { f in Text("{\(f)}").tag(f) }
                }
                TextField("Noten starter med (fx Indkøb)", text: $app.s.noteStart)
            } header: { Text("Input") } footer: {
                Text(NoteInput.modes.first { $0.id == app.s.noteMode }?.help ?? "")
            }

            Section {
                Picker("Send når de stopper med at skrive", selection: $app.s.noteIdleSec) {
                    Text("Fra").tag(0.0)
                    Text("Efter 2 sek.").tag(2.0)
                    Text("Efter 3 sek.").tag(3.0)
                    Text("Efter 5 sek.").tag(5.0)
                    Text("Efter 10 sek.").tag(10.0)
                }
                Toggle("Send når telefonen låses", isOn: $app.s.noteOnLock)
                Toggle("Afslør ved Færdig", isOn: $app.s.noteAutoReveal)
                if app.s.noteAutoReveal {
                    Picker("Vent først", selection: $app.s.noteDelay) {
                        Text("0 sek.").tag(0.0)
                        Text("2 sek.").tag(2.0)
                        Text("5 sek.").tag(5.0)
                        Text("10 sek.").tag(10.0)
                        Text("30 sek.").tag(30.0)
                    }
                }
                Toggle("Tøm noten bagefter", isOn: $app.s.noteClear)
            } header: { Text("Afsløring") } footer: {
                Text("Ingen ✓ nødvendig: Bio sender, når tilskueren holder pause, og igen med det samme, hvis de låser telefonen. Skriver de videre, sendes den nyeste tekst (højst hvert 15. sek.). Tøm noten: teksten forsvinder efter Færdig.")
            }
        }
        .navigationTitle("Noter")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var fieldChoices: [String] {
        var f = app.s.allFields
        if !f.contains(app.s.noteField) { f.append(app.s.noteField) }
        return f
    }
}

// MARK: TikTok

struct TikTokSettings: View {
    @Environment(AppState.self) private var app

    var body: some View {
        @Bindable var app = app
        Form {
            Section {
                Toggle("Skriv i TikTok-bioen", isOn: $app.s.useTikTok)
            } footer: {
                Text("Bio ændrer bioen på samme måde som dig på tiktok.com (Rediger profil → Gem) i en usynlig browser. TikTok-bioen må højst være 80 tegn. Bio skal være åben, mens den sender: brug \"send når de stopper med at skrive\" frem for låsning.")
            }
            Section {
                if app.ttLoggedIn {
                    LabeledContent("Konto", value: app.s.tiktokUser.isEmpty ? "Logget ind" : "@\(app.s.tiktokUser)")
                    Button("Test forbindelse") { Task { await app.ttRefresh(quiet: false) } }
                    Button("Log ud", role: .destructive) { Task { await app.ttLogout() } }
                } else {
                    Button("Log ind på TikTok") {
                        app.settingsOpen = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { app.ttLoginOpen = true }
                    }
                }
                TextField("Brugernavn (findes selv)", text: $app.s.tiktokUser)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
            } header: { Text("Konto") }
            Section {
                Text(app.ttCurrentBio.isEmpty ? "–" : app.ttCurrentBio).foregroundStyle(.secondary)
            } header: { Text("Bio på TikTok nu") }
            Section {
                TextEditor(text: $app.s.tiktokDefaultBio).frame(minHeight: 70)
                Button("Brug bioen fra TikTok nu") { app.s.tiktokDefaultBio = app.ttCurrentBio }
                    .disabled(app.ttCurrentBio.isEmpty)
            } header: { Text("Standard-bio (TikTok)") } footer: {
                Text("Sættes tilbage ved Nulstil.")
            }
        }
        .navigationTitle("TikTok")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: Google

struct GoogleSettings: View {
    @Environment(AppState.self) private var app

    var body: some View {
        @Bindable var app = app
        Form {
            Section {
                Button {
                    app.settingsOpen = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { app.googleOpen = true }
                } label: {
                    Label("Åbn Google", systemImage: "play.fill").bold()
                }
            } footer: {
                Text("Den ægte google.com i en falsk Safari. Tilskueren søger, Bio afslører. Tilbage til Bio: 5 hurtige tryk øverst til højre, eller hold øverst til venstre i 1 sek.")
            }
            Section {
                Toggle("Banner \"Åbn i appen Google\"", isOn: $app.s.googleBanner)
                Button("Ryd Google-data (historik og login)", role: .destructive) {
                    Task { await GoogleBrowser.clear(); app.add(.info, "Google-data ryddet") }
                }
            } header: { Text("Safari") } footer: {
                Text("Banneret viser Safari selv, når Google-appen er installeret. Log gerne ind på Google i Bios browser én gang (Log ind øverst til højre), så avatar, historik og mørkt tema er dine. Ryd data efter et show, så tilskuerens søgning ikke står i historikken.")
            }
            Section {
                Picker("Skriv i feltet", selection: $app.s.googleField) {
                    ForEach(fieldChoices, id: \.self) { f in Text("{\(f)}").tag(f) }
                }
                Toggle("Send også når de stopper med at skrive", isOn: $app.s.googleIdle)
                Toggle("Send når telefonen låses", isOn: $app.s.noteOnLock)
            } header: { Text("Input") } footer: {
                Text("Pausen er den samme som i Noter (\(Int(app.s.noteIdleSec)) sek.). Søg sender altid med det samme.")
            }
        }
        .navigationTitle("Google")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var fieldChoices: [String] {
        var f = app.s.allFields
        if !f.contains(app.s.googleField) { f.append(app.s.googleField) }
        return f
    }
}

// MARK: Afsløring

struct RevealSettings: View {
    @Environment(AppState.self) private var app

    var body: some View {
        @Bindable var app = app
        Form {
            Section {
                Toggle("Afslør selv, når alle felter er udfyldt", isOn: $app.s.autoReveal)
            } footer: {
                Text("Gælder input fra relæet. Låseskærmen har sin egen indstilling.")
            }
            Section {
                Picker("Nulstil bio bagefter", selection: $app.s.autoResetMin) {
                    Text("Aldrig").tag(0)
                    Text("Efter 1 min").tag(1)
                    Text("Efter 2 min").tag(2)
                    Text("Efter 5 min").tag(5)
                    Text("Efter 10 min").tag(10)
                    Text("Efter 30 min").tag(30)
                }
                Toggle("Notifikationer (også på uret)", isOn: $app.s.notify)
            }
        }
        .navigationTitle("Afsløring")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: Relæ

struct RelaySettings: View {
    @Environment(AppState.self) private var app

    var body: some View {
        @Bindable var app = app
        Form {
            Section {
                Toggle("Brug relæet", isOn: $app.s.useRelay)
                if app.s.useRelay {
                    TextField("Rum-kode", text: $app.s.room)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Toggle("Lyt efter kommandoer", isOn: $app.s.listenCommands)
                    Toggle("Hold kørende i baggrunden", isOn: $app.s.keepAlive)
                }
            } footer: {
                Text("Samme rum-kode som i Fake Google, Noter+ og Calc+.")
            }
            if app.s.useRelay {
                Section {
                    ForEach(app.s.allFields, id: \.self) { key in
                        HStack {
                            Text("{\(key)}").font(.body.monospaced())
                            TextField("relæ-sti", text: Binding(
                                get: { app.s.sources[key] ?? "" },
                                set: { app.s.sources[key] = $0 }
                            ))
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .foregroundStyle(.secondary)
                        }
                    }
                } header: { Text("Kilder") } footer: {
                    Text(RelayPath.known.map { "\($0.path): \($0.label)" }.joined(separator: "\n"))
                }
            }
        }
        .navigationTitle("Relæ")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: Log

struct LogView: View {
    @Environment(AppState.self) private var app

    var body: some View {
        List {
            if !app.lastError.isEmpty {
                Section("Seneste fejl") {
                    Text(app.lastError).font(.footnote).foregroundStyle(.red).textSelection(.enabled)
                }
            }
            Section {
                if app.log.isEmpty { Text("Intet endnu").foregroundStyle(.secondary) }
                ForEach(app.log) { line in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(line.time, format: .dateTime.hour().minute().second())
                            .font(.caption2.monospacedDigit()).foregroundStyle(.tertiary)
                        Text(line.text).font(.footnote)
                    }
                }
            }
        }
        .navigationTitle("Log")
        .navigationBarTitleDisplayMode(.inline)
    }
}
