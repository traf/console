import SwiftUI

/// One page of the panel, in a scroller of its own: another page can slide in from its top while this one leaves from
/// wherever it was, and it's still there on the way back.
///
/// The header floats over it with nothing behind, like a native sheet's title bar. Content starts below the header
/// and, once scrolled, fades out as it passes under it: a mask with a gradient across the header band (and across the
/// bottom, taller while there's more to scroll to) instead of the system edge effect, which draws a visible band.
struct PageScroll<Content: View>: View {
    @Binding var position: ScrollPosition
    let isShowing: Bool
    /// Where it waits while another page shows.
    let away: CGFloat
    /// Its content's height changed, which the panel fits itself to.
    let resize: (CGFloat) -> Void
    var didScroll: (Sections.Reading) -> Void = { _ in }
    @ViewBuilder var content: Content
    @State private var page = PageState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            content
                .padding([.horizontal, .bottom], Theme.Space.edge)
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: {
                    resize($0)
                }
                .environment(\.page, page)
        }
        .contentMargins(.top, Theme.Size.header, for: .scrollContent)
        .scrollPosition($position)
        .onScrollGeometryChange(for: Sections.Reading.self) {
            Sections.Reading(
                offset: $0.contentOffset.y + $0.contentInsets.top,
                // The container is already without the header's inset.
                end: $0.contentSize.height - $0.containerSize.height,
                height: $0.containerSize.height)
        } action: { _, reading in
            didScroll(reading)
            let fade = BottomFade.height(left: reading.end - reading.offset)
            if page.bottomFade != fade { page.bottomFade = fade }
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.never)
        .scrollEdgeEffectHidden(true, for: .vertical)
        .mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, Theme.Palette.mask], startPoint: .top, endPoint: .bottom)
                    .frame(height: Theme.Size.header)
                Theme.Palette.mask
                BottomFade.gradient.frame(height: page.bottomFade)
            }
        }
        .offset(x: isShowing ? 0 : away)
        .allowsHitTesting(isShowing)
        // For people who prefer less motion it's in place at once, and fades in.
        .animation(reduceMotion ? nil : Theme.Motion.page, value: isShowing)
        .opacity(reduceMotion && !isShowing ? 0 : 1)
        .animation(Theme.Motion.page, value: isShowing)
        .onChange(of: isShowing, initial: true) { page.isShowing = isShowing }
    }
}
