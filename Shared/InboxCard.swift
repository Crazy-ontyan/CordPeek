import SwiftUI
import WidgetKit
import AppIntents

#if CORDPEEK_APP
import UIKit
#endif

struct OpenInboxPost: AppIntent {
    static let title: LocalizedStringResource = "Open post in Discord"
    static var isDiscoverable: Bool { false }
    static var openAppWhenRun: Bool { true }
    @Parameter(title: "Inbox") var destination: String

    init() {}
    init(_ post: InboxPost) { destination = post.link.absoluteString }

    @MainActor func perform() async throws -> some IntentResult {
        guard let url = URL(string: destination), let position = InboxPosition(url) else { return .result() }
        position.advance()
        WidgetCenter.shared.reloadTimelines(ofKind: LiveWidgetKind.inbox.rawValue)
        #if CORDPEEK_APP
        _ = await UIApplication.shared.open(url)
        #endif
        return .result()
    }
}

struct MarkPostsRead: AppIntent {
    static let title: LocalizedStringResource = "Mark as read"
    static var isDiscoverable: Bool { false }
    @Parameter(title: "Inbox") var ids: String

    init() {}
    init(_ posts: [InboxPost]) { ids = posts.map(\.id).joined(separator: ",") }
    func perform() async throws -> some IntentResult {
        ReadPosts.mark(ids.components(separatedBy: ","))
        WidgetCenter.shared.reloadTimelines(ofKind: LiveWidgetKind.inbox.rawValue)
        return .result()
    }
}

struct InboxCard: View {
    let feed: InboxFeed
    let fetched: Date
    let l: DisplayLanguage
    var showText = true
    var reload: AnyView? = nil
    @Environment(\.widgetLook) private var look
    var body: some View {
        let posts = feed.unread(ReadPosts.ids())
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Label(l("受信箱", "Inbox"), systemImage: "tray.fill").font(.cord(size: 15, weight: .bold))
                if !posts.isEmpty { Text("\(posts.count)").font(.caption.bold()).foregroundStyle(.mint) }
                Spacer(minLength: 0)
                UpdateAge(fetched: fetched, l: l)
                if !posts.isEmpty {
                    Button(intent: MarkPostsRead(posts)) {
                        Image(systemName: "checkmark.circle").frame(width: 30, height: 30)
                    }.accessibilityLabel(l("すべて既読", "Mark all read"))
                }
                if let reload { reload }
            }.lineLimit(1).padding(.horizontal, 12).frame(height: 47).background(look.theme.header)
            if posts.isEmpty {
                Text(feed.emptyText(l)).cordFont(.subheadline).multilineTextAlignment(.center)
                    .padding().frame(maxHeight: .infinity)
            }
            ForEach(posts.prefix(3)) { post in
                HStack(spacing: 5) {
                    Button(intent: OpenInboxPost(post)) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 5) {
                                Text(verbatim: "# " + post.channel).font(.cord(size: 13, weight: .bold))
                                Text(verbatim: post.server).opacity(0.7)
                                Spacer(minLength: 0)
                                Text(post.date, style: .time).opacity(0.7)
                            }.font(.cord(size: 11)).lineLimit(1)
                            Text(verbatim: post.author).font(.cord(size: 12, weight: .semibold))
                                .foregroundStyle(.mint).lineLimit(1)
                            if showText {
                                Text(verbatim: post.body(l)).font(.cord(size: 12)).lineLimit(2)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Button(intent: MarkPostsRead([post])) {
                        Image(systemName: "checkmark").frame(width: 32, height: 32)
                            .background(.white.opacity(0.08), in: Circle())
                    }.accessibilityLabel(l("既読にする", "Mark as read"))
                }.padding(.horizontal, 13).frame(maxHeight: 93)
                Divider().overlay(.white.opacity(0.1))
            }
            if posts.count < 3 { Spacer(minLength: 0) }
            if feed.failed > 0 && !posts.isEmpty {
                Text(feed.emptyText(l)).font(.caption2).foregroundStyle(.yellow)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .buttonStyle(.plain).foregroundStyle(.white).background(look.theme.bodyColor).privacySensitive()
    }
}
