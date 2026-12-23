import SwiftUI
import WidgetKit
import AppIntents

#if CORDPEEK_APP
import UIKit
#endif

@MainActor
private func refreshAfterReading() {
    InboxSnapshot.didRead()
    WidgetCenter.shared.reloadTimelines(ofKind: LiveWidgetKind.inbox.rawValue)
}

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
        refreshAfterReading()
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
    @MainActor func perform() async throws -> some IntentResult {
        ReadPosts.mark(ids.components(separatedBy: ","))
        refreshAfterReading()
        return .result()
    }
}

struct MarkInboxRead: AppIntent {
    static let title: LocalizedStringResource = "Mark all read"
    static var isDiscoverable: Bool { false }
    static var openAppWhenRun: Bool { false }
    @Parameter(title: "Inbox") var through: String

    init() {}
    init(_ posts: [InboxPost]) { through = InboxPosition.batch(posts) }

    @MainActor func perform() async throws -> some IntentResult {
        InboxPosition.advanceAll(through)
        refreshAfterReading()
        return .result()
    }
}

struct InboxCard: View {
    let feed: InboxFeed
    let fetched: Date
    let l: DisplayLanguage
    var showText = true
    var limit = 3
    var reload: AnyView? = nil
    @Environment(\.widgetLook) private var look
    private func readButton(_ post: InboxPost) -> some View {
        Button(intent: MarkPostsRead([post])) {
            Image(systemName: "checkmark").font(.system(size: 13, weight: .semibold))
                .frame(width: 32, height: 32).background(.white.opacity(0.08), in: Circle())
        }.accessibilityLabel(l("この投稿を既読にする", "Mark this post read"))
    }

    @ViewBuilder private func compactPost(_ post: InboxPost) -> some View {
        if limit == 1 {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Button(intent: OpenInboxPost(post)) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(verbatim: "# " + post.channel).font(.cord(size: 13, weight: .bold))
                            Text(verbatim: post.author).foregroundStyle(.mint).font(.cord(size: 12, weight: .semibold))
                        }.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }
                    readButton(post)
                }
                Button(intent: OpenInboxPost(post)) {
                    VStack(alignment: .leading, spacing: 0) {
                        if showText {
                            Text(verbatim: post.body(l)).lineLimit(2).font(.cord(size: 12))
                        }
                        Spacer(minLength: 0)
                        HStack(spacing: 3) {
                            Text(verbatim: post.server).lineLimit(1)
                            Spacer(minLength: 0)
                            UpdateAge(fetched: fetched, l: l)
                        }.font(.cord(size: 11)).opacity(0.8)
                    }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .contentShape(Rectangle())
                }
            }.padding(.horizontal, 12).padding(.vertical, 7)
        } else {
            HStack(spacing: 5) {
                Button(intent: OpenInboxPost(post)) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 5) {
                            Text(verbatim: "# " + post.channel).font(.cord(size: 13, weight: .bold))
                            Text(verbatim: post.server).opacity(0.7)
                            Spacer(minLength: 0)
                            Text(post.date, style: .time).opacity(0.7).layoutPriority(1)
                        }.font(.cord(size: 11))
                        HStack(spacing: 6) {
                            Text(verbatim: post.author).foregroundStyle(.mint).font(.cord(size: 12, weight: .semibold))
                                .frame(maxWidth: showText ? 94 : nil, alignment: .leading)
                            if showText { Text(verbatim: post.body(l)).font(.cord(size: 12)) }
                        }
                    }.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }
                readButton(post)
            }.padding(.horizontal, 12).frame(maxHeight: 60)
        }
    }

    var body: some View {
        let posts = feed.unread(ReadPosts.ids())
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                if limit == 1 {
                    Image(systemName: "tray.fill").accessibilityLabel(l("受信箱", "Inbox"))
                } else {
                    Label(l("受信箱", "Inbox"), systemImage: "tray.fill").font(.cord(size: 15, weight: .bold))
                }
                if feed.failed > 0 && limit < 3 && !posts.isEmpty {
                    Image(systemName: "exclamationmark.triangle.fill").font(.caption2).foregroundStyle(.yellow)
                        .accessibilityLabel(feed.emptyText(l))
                }
                if !posts.isEmpty { Text("\(posts.count)").font(.caption.bold()).foregroundStyle(.mint).invalidatableContent() }
                Spacer(minLength: 0)
                if limit > 1 { UpdateAge(fetched: fetched, l: l) }
                if !posts.isEmpty {
                    Button(intent: MarkInboxRead(feed.posts)) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 20, weight: .medium)).foregroundStyle(.mint)
                            .frame(width: 32, height: 32).contentShape(Rectangle())
                    }.accessibilityLabel(l("すべて既読にする", "Mark all read"))
                }
                if let reload { reload }
            }.lineLimit(1).padding(.horizontal, limit == 1 ? 9 : 12).frame(height: limit == 3 ? 47 : 39).background(look.theme.header)
            if posts.isEmpty {
                Text(feed.emptyText(l)).cordFont(.subheadline).multilineTextAlignment(.center)
                    .padding().frame(maxHeight: .infinity)
            }
            if limit < 3 {
                ForEach(posts.prefix(limit)) { post in
                    compactPost(post)
                    if limit == 2 { Divider().overlay(.white.opacity(0.1)) }
                }
            }
            ForEach(posts.prefix(limit == 3 ? 3 : 0)) { post in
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
                    readButton(post)
                }.padding(.horizontal, 13).frame(maxHeight: 93)
                Divider().overlay(.white.opacity(0.1))
            }
            if posts.count < limit { Spacer(minLength: 0) }
            if feed.failed > 0 && limit == 3 && !posts.isEmpty {
                Text(feed.emptyText(l)).font(.caption2).foregroundStyle(.yellow)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .buttonStyle(.plain).foregroundStyle(.white).background(look.theme.bodyColor).privacySensitive()
    }
}
