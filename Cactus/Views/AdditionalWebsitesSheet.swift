import SwiftUI

/// Full-screen modal opened from the apps/websites picker's `plus.app` button:
/// string-domain blocking the FamilyActivityPicker can't express — free-form
/// custom domains first, then the provided list (curated common sites, with
/// Apple's 18+ content filter as its top row).
///
/// Edits a working copy; the checkmark (shown only once something changed)
/// commits back to the form's bindings, and the rule itself is saved by the
/// form like every other field. On an active rule (`addOnly`) rows that were
/// already blocked lock, mirroring the picker's removal lock.
struct AdditionalWebsitesSheet: View {
    @Binding var webDomains: [String]
    @Binding var blocksAdultWebsites: Bool
    var addOnly: Bool = false

    @Environment(\.dismiss) private var dismiss
    @State private var draft: Set<String>
    @State private var draftAdult: Bool
    @State private var newSite = ""

    private let originalDomains: Set<String>
    private let originalAdult: Bool

    init(webDomains: Binding<[String]>, blocksAdultWebsites: Binding<Bool>, addOnly: Bool = false) {
        self._webDomains = webDomains
        self._blocksAdultWebsites = blocksAdultWebsites
        self.addOnly = addOnly
        self._draft = State(initialValue: Set(webDomains.wrappedValue))
        self._draftAdult = State(initialValue: blocksAdultWebsites.wrappedValue)
        self.originalDomains = Set(webDomains.wrappedValue)
        self.originalAdult = blocksAdultWebsites.wrappedValue
    }

    /// One row per curated site; a row can cover several domains (X ⇒ x.com +
    /// twitter.com) and reads as selected only when all of them are in the draft.
    private static let providedSites: [(label: String, domains: [String])] = [
        ("amazon.com",    ["amazon.com"]),
        ("X (Twitter)",   ["x.com", "twitter.com"]),
        ("linkedin.com",  ["linkedin.com"]),
        ("quora.com",     ["quora.com"]),
        ("facebook.com",  ["facebook.com"]),
        ("reddit.com",    ["reddit.com"]),
        ("youtube.com",   ["youtube.com"]),
        ("instagram.com", ["instagram.com"]),
        ("google.com",    ["google.com"]),
        ("pinterest.com", ["pinterest.com"]),
        ("tiktok.com",    ["tiktok.com"]),
    ]

    private static let allProvidedDomains: Set<String> =
        Set(providedSites.flatMap(\.domains))

    /// Free-form domains: whatever the draft holds beyond the curated rows.
    private var customSites: [String] {
        draft.subtracting(Self.allProvidedDomains).sorted()
    }

    private var isModified: Bool {
        draft != originalDomains || draftAdult != originalAdult
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.c000.ignoresSafeArea()
                ScrollView {
                    // Custom first — the user's own domains are the reason
                    // they opened this screen; the curated list (with the 18+
                    // row folded in at its top) follows.
                    VStack(alignment: .leading, spacing: 32) {
                        section(Copy.AdditionalWebsites.customSection) { customCard }
                        section(Copy.AdditionalWebsites.providedSection) { providedCard }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 36)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle(Copy.AdditionalWebsites.title(draft.count))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .foregroundStyle(Color.c100)
                    }
                }
                if isModified {
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            webDomains = draft.sorted()
                            blocksAdultWebsites = draftAdult
                            dismiss()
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
        // Nothing on this page carries an accent color — selection state is
        // white; this keeps tint-derived details (text caret) white too.
        .tint(Color.c100)
    }

    // MARK: - Sections

    // Same grouped-section header as the home screen's "Rules": bold title2,
    // inset by the card's content padding so it aligns with card text.
    private func section(_ header: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(header)
                .font(.sectionHeader)
                .foregroundStyle(Color.c100)
                .padding(.leading, Spacing.cardPad)
            content()
        }
    }

    private var providedCard: some View {
        VStack(spacing: 0) {
            // The 18+ filter rides at the top of the provided list — it's a
            // provided block like the curated rows, just backed by Apple's
            // filter (`blocksAdultWebsites`) rather than a domain set.
            siteRow(
                label: Copy.AdditionalWebsites.adultTitle,
                subtitle: Copy.AdditionalWebsites.adultSubtitle,
                isOn: draftAdult,
                locked: addOnly && originalAdult
            ) {
                draftAdult.toggle()
            }
            Divider().padding(.leading, 56)
            ForEach(Self.providedSites, id: \.label) { site in
                let isOn = site.domains.allSatisfy(draft.contains)
                siteRow(
                    label: site.label,
                    subtitle: site.domains.count > 1
                        ? Copy.AdditionalWebsites.websitesCount(site.domains.count)
                        : nil,
                    isOn: isOn,
                    // Only de-selection locks: a row that would drop an
                    // already-committed domain can't be turned off.
                    locked: addOnly && isOn && site.domains.contains(where: originalDomains.contains)
                ) {
                    if isOn {
                        site.domains.forEach { draft.remove($0) }
                    } else {
                        draft.formUnion(site.domains)
                    }
                }
                if site.label != Self.providedSites.last?.label {
                    Divider().padding(.leading, 56)
                }
            }
        }
        .cardSurface()
    }

    private var customCard: some View {
        VStack(spacing: 0) {
            ForEach(customSites, id: \.self) { domain in
                siteRow(
                    label: domain,
                    isOn: true,
                    locked: addOnly && originalDomains.contains(domain)
                ) {
                    draft.remove(domain)
                }
                Divider().padding(.leading, 56)
            }
            addRow
        }
        .cardSurface()
    }

    private var addRow: some View {
        HStack(spacing: Spacing.cardInner) {
            Image(systemName: "plus.circle.fill")
                .font(.title3)
                .foregroundStyle(Color.c075)
            TextField(Copy.AdditionalWebsites.addNewWebsite, text: $newSite)
                .font(.value)
                .foregroundStyle(Color.c100)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit(addCustomSite)
        }
        .padding(.horizontal, Spacing.cardPad)
        .padding(.vertical, 14)
    }

    private func siteRow(
        label: String,
        subtitle: String? = nil,
        isOn: Bool,
        locked: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            HStack(spacing: Spacing.cardInner) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isOn ? Color.c100 : Color.c025)
                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .font(.value)
                        .foregroundStyle(Color.c100)
                    if let subtitle {
                        Text(subtitle)
                            .font(.hint)
                            .foregroundStyle(Color.c075)
                    }
                }
                Spacer(minLength: 0)
                if locked {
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
        .disabled(locked)
    }

    // MARK: - Custom-site entry

    /// Reduces free-form input ("https://www.News.ycombinator.com/item?id=1")
    /// to a bare domain ("news.ycombinator.com"); nil when nothing usable is left.
    private func normalized(_ raw: String) -> String? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let scheme = s.range(of: "://") { s = String(s[scheme.upperBound...]) }
        if let slash = s.firstIndex(of: "/") { s = String(s[..<slash]) }
        if s.hasPrefix("www.") { s = String(s.dropFirst(4)) }
        guard s.contains("."), !s.hasPrefix("."), !s.hasSuffix("."), !s.contains(" ") else { return nil }
        return s
    }

    private func addCustomSite() {
        guard let domain = normalized(newSite) else {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            return
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        draft.insert(domain)
        newSite = ""
    }
}
