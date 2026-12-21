import SwiftUI
import WidgetKit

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
    @State private var preferCloud = false
    @State private var verified: CloudRoute?

    private func resetCheck() {
        verified = nil
        result = nil
        errorText = ""
    }

    private func check(_ base: URL) async {
        busy = true
        resetCheck()
        defer { busy = false }
        do {
            if preferCloud, CloudRoute.account(base) != nil {
                if let cached = CloudKeychain.read(base) {
                    do {
                        result = try await BotConfig.check(base, route: cached)
                        verified = cached
                        return
                    } catch BotTransport.Failure.unauthorized {
                        // A rotated key requires a fresh pairing through Tailscale.
                    }
                }
                let route = try await BotTransport.pair(base)
                result = try await BotConfig.check(base, route: route)
                verified = route
            } else {
                result = try await BotConfig.check(base)
            }
        } catch BotTransport.Failure.pairing {
            errorText = l("Tailscaleを接続し、BotのCloudflare設定を確認してください。", "Connect Tailscale and check the bot’s Cloudflare setup.")
        } catch BotTransport.Failure.unauthorized {
            errorText = l("接続が拒否されました。Botの認証設定を確認してください。", "Access denied. Check the bot’s authentication settings.")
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
                        .onChange(of: address) { _, _ in
                            resetCheck()
                            preferCloud = BotConfig.base(address).flatMap { CloudKeychain.read($0) } != nil
                        }
                    Text(l("自分のBotのHTTPSアドレスだけを入力します。トークンは入力しないでください。",
                           "Enter your bot’s HTTPS address only. Never enter a token."))
                    if let base = BotConfig.base(address), CloudRoute.account(base) != nil {
                        Toggle(l("Cloudflareを優先", "Prefer Cloudflare"), isOn: $preferCloud)
                            .disabled(busy)
                            .onChange(of: preferCloud) { _, _ in resetCheck() }
                        Text(l("初回はTailscaleを接続して確認します。保存後はVPNなしで取得でき、通信障害時はTailscaleで再試行します。",
                               "Use Tailscale for initial pairing. Once saved, Cloudflare works without a VPN. Network failures retry over Tailscale."))
                            .cordFont(.footnote).foregroundStyle(.secondary)
                    }
                    Button {
                        if let base = BotConfig.base(address) { Task { await check(base) } }
                    } label: {
                        if busy { ProgressView() } else { Label(l("接続を確認", "Test Connection"), systemImage: "network") }
                    }.disabled(busy || BotConfig.base(address) == nil)
                    if !errorText.isEmpty { Text(errorText).foregroundStyle(.red) }
                }
                if let result, let base = BotConfig.base(address) {
                    Section(result.name) {
                        if let verified {
                            Label(verified.origin, systemImage: "lock.shield.fill")
                                .cordFont(.footnote)
                        }
                        if result.reconnecting(base, serverSource: existing, source: source, first: first) {
                            Text(l("このiPhoneのお気に入りを保持して再接続します。", "Reconnect and keep this iPhone’s favorites."))
                        } else {
                            Text(l("1件目のサーバーとお気に入りを置き換えます。サーバーのメンバー一覧で☆をタップして選べます。",
                                   "Replaces the first server and favorites. Tap a star in the member list to choose favorites."))
                            ForEach(result.user_ids, id: \.self) { id in Label(id, systemImage: "person.fill") }
                        }
                        Button(l("読み込んで保存", "Import and Save")) {
                            guard CloudKeychain.save(verified, for: base) else {
                                errorText = l("共有キーチェーンに保存できません。再署名時のApp Groupsを確認してください。",
                                              "Check the App Group used when re-signing. The shared keychain is unavailable.")
                                return
                            }
                            save(base, result)
                            WidgetCenter.shared.reloadAllTimelines()
                            dismiss()
                        }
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
