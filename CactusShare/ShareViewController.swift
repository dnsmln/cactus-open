import FamilyControls
import ManagedSettings
import SwiftUI
import UniformTypeIdentifiers

/// Principal class of the share extension (see CactusShare/Info.plist).
/// The system presents it as a sheet over Safari; all it does is host the
/// SwiftUI rule picker.
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let host = UIHostingController(rootView: ShareView(context: extensionContext))
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }
}

/// One screen: the shared page's domain as a header, the rules underneath.
/// Tapping rules only marks which ones should block the domain (working copy,
/// same idiom as the app's pickers); the toolbar checkmark — shown once the
/// selection differs from what's saved — commits everything, and ✕ discards.
/// A rule that's running and already blocks the domain locks, mirroring the
/// app's "addition only" behavior on active rules.
struct ShareView: View {
    let context: NSExtensionContext?

    @State private var domain: String?
    @State private var rules: [CactusRule] = []
    @State private var loaded = false
    /// Rule ids that should block the domain once confirmed.
    @State private var draft: Set<UUID> = []
    @State private var original: Set<UUID> = []

    private var isModified: Bool { draft != original }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.c000.ignoresSafeArea()
                content
            }
            .navigationTitle(Copy.ShareExtension.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { finish() } label: {
                        Image(systemName: "xmark")
                            .foregroundStyle(Color.c100)
                    }
                }
                if isModified {
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            commit()
                        } label: {
                            Image(systemName: "checkmark")
                                .foregroundStyle(.black)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.c100)
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .task {
            domain = await Self.sharedDomain(from: context)
            rules = AppGroupStore.shared.loadRules()
            if let domain {
                original = Set(rules.filter { $0.webDomains.contains(domain) }.map(\.id))
                draft = original
            }
            loaded = true
        }
    }

    @ViewBuilder
    private var content: some View {
        if !loaded {
            ProgressView()
                .tint(Color.c075)
        } else if let domain {
            if rules.isEmpty {
                message(Copy.ShareExtension.noRules)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        Text(domain)
                            .font(.label)
                            .foregroundStyle(Color.c075)
                            .padding(.horizontal, 4)
                        VStack(spacing: 0) {
                            ForEach(rules) { rule in
                                row(rule, domain: domain)
                                if rule.id != rules.last?.id {
                                    Divider().padding(.leading, Spacing.cardPad)
                                }
                            }
                        }
                        .cardSurface()
                        if rules.contains(where: { $0.webDomains.contains(domain) }) {
                            Text(Copy.ShareExtension.removalFooter)
                                .font(.hint)
                                .foregroundStyle(Color.c075)
                                .padding(.horizontal, 4)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 36)
                }
            }
        } else {
            message(Copy.ShareExtension.noURL)
        }
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(.prose)
            .foregroundStyle(Color.c075)
            .multilineTextAlignment(.center)
            .padding(32)
    }

    private func row(_ rule: CactusRule, domain: String) -> some View {
        let isOn = draft.contains(rule.id)
        // A running rule that already blocks the domain can't lose it —
        // removal would weaken a live commitment.
        let isLocked = original.contains(rule.id) && rule.isCurrentlyActive
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            if isOn {
                draft.remove(rule.id)
            } else {
                draft.insert(rule.id)
            }
        } label: {
            HStack(spacing: Spacing.cardInner) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isOn ? Color.c100 : Color.c025)
                if rule.name.isEmpty {
                    // Same identity as the unnamed rule's home card — what it
                    // blocks — with the schedule underneath to tell apart
                    // rules that block similar sets.
                    VStack(alignment: .leading, spacing: 2) {
                        Text(rule.selectionSummary.isEmpty ? Copy.ShareExtension.unnamedRule : rule.selectionSummary)
                            .font(.value)
                            .foregroundStyle(Color.c100)
                        let schedule = rule.scheduleSummary
                        if !schedule.isEmpty {
                            Text(schedule)
                                .font(.hint)
                                .foregroundStyle(Color.c075)
                        }
                    }
                } else {
                    Text(rule.name)
                        .font(.value)
                        .foregroundStyle(Color.c100)
                }
                Spacer(minLength: 0)
                if isLocked {
                    Image(systemName: "lock.fill")
                        .font(.hint)
                        .foregroundStyle(Color.c075)
                }
            }
            .padding(.horizontal, Spacing.cardPad)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isLocked)
    }

    /// Persists every rule whose membership changed, splices additions into
    /// the live filter where the rule is running, then closes the sheet.
    private func commit() {
        guard let domain else { return }
        for rule in rules {
            let shouldBlock = draft.contains(rule.id)
            guard shouldBlock != original.contains(rule.id) else { continue }
            var updated = rule
            if shouldBlock {
                updated.webDomains.append(domain)
                addToLiveFilter(domain, for: updated)
            } else {
                // Removal is only reachable while the rule is inactive
                // (active rows lock), so the live filter can't contain this
                // rule's domains — persisting is all there is to do.
                updated.webDomains.removeAll { $0 == domain }
            }
            AppGroupStore.shared.saveRule(updated)
        }
        finish()
    }

    /// If the rule is blocking right now, splice the new domain into the live
    /// web-content policy so it takes effect immediately — the monitor
    /// extension won't reapply until the next interval boundary. This reads
    /// the current policy rather than recomputing the union of active rules:
    /// this process can't see pause state, and a recompute would re-block a
    /// mid-break rule's domains.
    private func addToLiveFilter(_ domain: String, for rule: CactusRule) {
        guard rule.isCurrentlyActive else { return }
        let store = ManagedSettingsStore()
        let added = WebDomain(domain: domain)
        // Preserve the live policy's shape: whether the adult filter is on is
        // the union of the active rules' 18+ flags, which the monitor/app
        // computed — splicing must not flip it either way.
        switch store.webContent.blockedByFilter {
        case .auto(let existing, let exceptions):
            store.webContent.blockedByFilter = .auto(existing.union([added]), except: exceptions)
        case .specific(let existing):
            store.webContent.blockedByFilter = .specific(existing.union([added]))
        default:
            store.webContent.blockedByFilter = .specific([added])
        }
    }

    private func finish() {
        context?.completeRequest(returningItems: nil, completionHandler: nil)
    }

    /// Pulls the first web URL out of the share payload and reduces it to a
    /// bare domain: lowercased host, leading "www." stripped.
    static func sharedDomain(from context: NSExtensionContext?) async -> String? {
        let providers = ((context?.inputItems as? [NSExtensionItem]) ?? [])
            .flatMap { $0.attachments ?? [] }
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            guard let item = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier) else { continue }
            let url: URL? = (item as? URL)
                ?? (item as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) }
                ?? (item as? String).flatMap(URL.init(string:))
            guard var host = url?.host()?.lowercased() else { continue }
            if host.hasPrefix("www.") { host = String(host.dropFirst(4)) }
            if !host.isEmpty { return host }
        }
        return nil
    }
}
