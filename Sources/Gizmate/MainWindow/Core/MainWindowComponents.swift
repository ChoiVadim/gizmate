import AppKit
import SwiftUI

// MARK: - Reusable building blocks

/// The content side of the window. No scroll of its own; sections decide what scrolls.
/// `DetailCard` is generic, so a constant on it can't be named without a type
/// argument. This holds the one measurement another view has to know.
enum DetailCardMetrics {
    /// The gap between the sidebar's frame and the card's edge. Shared,
    /// because the sidebar subtracts it: a row's right margin is read against
    /// this card's edge, not against the sidebar's invisible frame.
    static let leadingInset: CGFloat = 0
}

/// Every page sits on an inset, rounded panel over the window's glass
/// (Vadim, 2026-12-09, Home first): 10pt from every edge, 16pt corners, a
/// shade darker than the sidebar (`FlowTheme.pane`) and a hairline.
struct DetailCard<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        content()
            // The minimums hold the panel to its place: with a maximum alone, a page wider than it pushed it out.
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
            .clipShape(shape)
            .background(shape.fill(FlowTheme.pane))
            .overlay(shape.strokeBorder(Color.primary.opacity(0.08)))
            .padding(10)
    }
}

/// A page's title, its one line, and at most a button or two: the same on every page.
struct PageHeader<Accessory: View>: View {
    /// Every page's margin: a title, a card and a grid start on the same line.
    static var margin: CGFloat { 20 }
    let title: String
    let subtitle: String
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(FlowTheme.title(22))
                    .foregroundStyle(FlowTheme.ink)
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(FlowTheme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            HStack(spacing: 8) { accessory() }
        }
        .padding(.horizontal, Self.margin)
        .padding(.top, 24)
        .padding(.bottom, 8)
    }
}

extension PageHeader where Accessory == EmptyView {
    init(title: String, subtitle: String) { self.init(title: title, subtitle: subtitle) { EmptyView() } }
}

/// A settings page: the header, and macOS's own grouped form under it, the one System Settings is made of.
/// Rows, separators, switches, pop-ups and section titles are the system's; a page only says what is in them.
/// A row's label is a `Text`, then a second `Text` for its explanation.
struct SettingsForm<Accessory: View, Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var accessory: () -> Accessory
    @ViewBuilder var content: () -> Content

    var body: some View {
        DetailCard {
            VStack(alignment: .leading, spacing: 0) {
                // The title stands over the cards' leading edge: a grouped form keeps them in a centred column.
                PageHeader(title: title, subtitle: subtitle, accessory: accessory)
                    .padding(.horizontal, -PageHeader<Accessory>.margin)
                    .frame(maxWidth: 704)
                    .frame(maxWidth: .infinity)
                Form { content() }
                    .formStyle(.grouped)
                    .scrollContentBackground(.hidden)
                    // The form leaves a toolbar's room above its first section; the title is already there.
                    .padding(.top, -10)
                    .tint(FlowTheme.accent)
                    .background(ScrollerConfigurator())
            }
        }
    }
}

extension SettingsForm where Accessory == EmptyView {
    init(title: String, subtitle: String, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, subtitle: subtitle, accessory: { EmptyView() }, content: content)
    }
}

/// A page that is not a form (a grid): the header stays, what is under it scrolls.
struct ScrollingPage<Accessory: View, Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var accessory: () -> Accessory
    @ViewBuilder var content: () -> Content

    var body: some View {
        DetailCard {
            VStack(alignment: .leading, spacing: 0) {
                PageHeader(title: title, subtitle: subtitle, accessory: accessory)
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) { content() }
                        .padding(.horizontal, PageHeader<Accessory>.margin)
                        .padding(.top, 4)
                        .padding(.bottom, 20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(ScrollerConfigurator())
                }
            }
        }
    }
}

/// A section's title with one line under it, for a section whose name does not say enough.
struct SectionTitle: View {
    let title: String
    let subtitle: String
    init(_ title: String, _ subtitle: String) { (self.title, self.subtitle) = (title, subtitle) }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 13, weight: .bold)).foregroundStyle(FlowTheme.ink)
            Text(subtitle).font(.system(size: 11)).foregroundStyle(FlowTheme.inkSecondary)
        }
    }
}

/// A choice of a few: macOS's own segmented control.
struct PillPicker<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let label: (Option) -> String

    var body: some View {
        Picker("", selection: $selection) {
            ForEach(options, id: \.self) { Text(label($0)).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
    }
}

/// A panel over a page (the model picker, a ring slot, a folder): a sheet's title, body and buttons. It is drawn
/// in the window and not as a sheet of its own because ⌘C and ⌘V in a field reach it through `MainWindow.sendEvent`.
struct PanelOverlay<Content: View, Footer: View>: View {
    let title: String
    let subtitle: String
    let width: CGFloat
    let onClose: () -> Void
    @ViewBuilder let content: () -> Content
    @ViewBuilder let footer: () -> Footer

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        ZStack {
            Color.black.opacity(0.3)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(FlowTheme.ink)
                    Text(subtitle).font(.system(size: 11)).foregroundStyle(FlowTheme.inkSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding([.horizontal, .top], 20)
                .padding(.bottom, 12)
                content()
                Divider()
                HStack(spacing: 8) { footer() }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)
            }
            .frame(width: width)
            .background(.regularMaterial, in: shape)
            .clipShape(shape)
            .overlay(shape.strokeBorder(FlowTheme.hairline))
            .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
            .tint(FlowTheme.accent)
        }
        // Esc as a key equivalent: `onExitCommand` never hears it while the panel's field is being typed in.
        .background { Button("", action: onClose).keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true) }
    }
}
