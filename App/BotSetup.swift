import SwiftUI

struct BotSetup: View {
    let l: DisplayLanguage
    let existing: String
    let source, first: String
    let save: (URL, BotConfig) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var result: BotConfig?
    @State private var errorText = ""
    @State private var busy = false

    private func check(_ base: URL) async {
        busy = true
        errorText = ""
        result = nil
        defer { busy = false }
        do {
            result = try await BotConfig.check(base)
        } catch BotConfig.Failure.members {
            errorText = l("対象のユーザーIDとサーバーへの参加を確認してください。", "Check that each configured user belongs to this server.")
        } catch BotConfig.Failure.offline {
            errorText = l("BotがDiscordに接続できていません。招待とサーバーIDを確認してください。", "Check the bot’s connection, invitation and server ID.")
        } catch {
            errorText = l("接続できません。HTTPSのURL、VPN、Botの起動状態を確認してください。", "Check the HTTPS URL, VPN and bot service.")
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("CordPeek Bot") {
                    TextField("https://cordpeek.example.ts.net", text: $address)
                        .keyboardType(.URL).autocorrectionDisabled().textInputAutocapitalization(.never)
                        .disabled(busy)
                        .onChange(of: address) { _, _ in result = nil; errorText = "" }
                    Text(l("自分のBotのHTTPSアドレスだけを入力します。トークンは入力しないでください。",
                           "Enter your bot’s HTTPS address only. Never enter a token."))
                    Button {
                        if let base = BotConfig.base(address) { Task { await check(base) } }
                    } label: {
                        if busy { ProgressView() } else { Label(l("接続を確認", "Test Connection"), systemImage: "network") }
                    }.disabled(busy || BotConfig.base(address) == nil)
                    if !errorText.isEmpty { Text(errorText).foregroundStyle(.red) }
                }
                if let result, let base = BotConfig.base(address) {
                    Section(result.name) {
                        if result.reconnecting(base, serverSource: existing, source: source, first: first) {
                            Text(l("このiPhoneのお気に入りを保持して再接続します。", "Reconnect and keep this iPhone’s favorites."))
                        } else {
                            Text(l("1件目のサーバーとお気に入りを置き換えます。サーバーのメンバー一覧で☆をタップして選べます。",
                                   "Replaces the first server and favorites. Tap a star in the member list to choose favorites."))
                            ForEach(result.user_ids, id: \.self) { id in Label(id, systemImage: "person.fill") }
                        }
                        Button(l("読み込んで保存", "Import and Save")) { save(base, result); dismiss() }
                    }
                }
                Link(l("Botのセットアップ手順", "Bot setup guide"),
                     destination: URL(string: "https://github.com/Crazy-ontyan/CordPeek/tree/main/Bot")!)
            }
            .navigationTitle(l("Botに接続", "Connect Bot")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(l("閉じる", "Close")) { dismiss() } } }
            .onAppear {
                if let url = URL(string: existing), url.host != nil {
                    address = url.deletingLastPathComponent().deletingLastPathComponent().absoluteString
                }
            }
        }.cordFont(.body)
    }
}
