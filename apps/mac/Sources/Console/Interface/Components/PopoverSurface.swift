import SwiftUI

/// A card's surface on the panel's, out to the popover's edges and its arrow, so what it shows still stands out from it.
struct PopoverSurface: View {
    @Environment(\.look) private var look

    var body: some View {
        Rectangle().fill(look.panel.fill).overlay(look.glass.fill).ignoresSafeArea()
    }
}
