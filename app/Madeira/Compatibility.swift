import SwiftUI

@ViewBuilder
func madeiraUnavailableView(_ title: String, systemImage: String, description: Text? = nil) -> some View {
    if #available(iOS 17.0, *) {
        if let description {
            ContentUnavailableView(title, systemImage: systemImage, description: description)
        } else {
            ContentUnavailableView(title, systemImage: systemImage)
        }
    } else {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 44))
                .foregroundColor(.secondary)
            Text(title).font(.headline)
            if let description { description.font(.subheadline).foregroundColor(.secondary).multilineTextAlignment(.center) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}

extension View {
    @ViewBuilder
    func madeiraContentTransitionReplace() -> some View {
        if #available(iOS 17.0, *) {
            self.contentTransition(.symbolEffect(.replace))
        } else {
            self
        }
    }
}

struct DefaultScrollAnchorBottomCompat: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content.defaultScrollAnchor(.bottom)
        } else {
            content
        }
    }
}

extension View {
    @ViewBuilder
    func compatForegroundColor(_ color: Color) -> some View {
        self.foregroundColor(color)
    }
}
