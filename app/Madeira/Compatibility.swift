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

struct AmbientKneeCompat: ViewModifier {
    let enabled: Bool
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content.colorEffect(ShaderLibrary.ambientKnee(.float(0.3)), isEnabled: enabled)
        } else {
            content
        }
    }
}

struct LiquidMetalCompat: ViewModifier {
    let size: CGSize
    let time: Float
    let displayScale: Float
    let light: Bool
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content.colorEffect(ShaderLibrary.liquidMetal(.float2(size), .float(time), .float(displayScale), .float(light ? 1 : 0)))
        } else {
            content
        }
    }
}

extension View {
    /// Two-value `onChange` (the old and new value) on iOS 16.4: the
    /// two-parameter SwiftUI overload is only available from iOS 17.
    func onChangeCompat<V: Equatable>(of value: V, _ action: @escaping (V, V) -> Void) -> some View {
        modifier(OnChangeCompatModifier(value: value, action: action))
    }
}

struct OnChangeCompatModifier<V: Equatable>: ViewModifier {
    let value: V
    let action: (V, V) -> Void
    @State private var previous: V

    init(value: V, action: @escaping (V, V) -> Void) {
        self.value = value
        self.action = action
        _previous = State(initialValue: value)
    }

    func body(content: Content) -> some View {
        content.onChange(of: value) { new in
            let old = previous
            previous = new
            action(old, new)
        }
    }
}

extension View {
    /// `navigationDestination(item:destination:)` is iOS 17. On iOS 16 the destination
    /// is pushed with `navigationDestination(isPresented:)` driven by the optional item,
    /// and popping clears the item.
    func compatNavigationDestination<Item: Hashable, Destination: View>(item: Binding<Item?>, @ViewBuilder destination: @escaping (Item) -> Destination) -> some View {
        modifier(NavigationDestinationItemCompat(item: item, destination: destination))
    }
}

struct NavigationDestinationItemCompat<Item: Hashable, Destination: View>: ViewModifier {
    @Binding var item: Item?
    let destination: (Item) -> Destination

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content.navigationDestination(item: $item) { value in destination(value) }
        } else {
            content.navigationDestination(isPresented: Binding(
                get: { item != nil },
                set: { presented in if !presented { item = nil } }
            )) {
                if let item { destination(item) } else { EmptyView() }
            }
        }
    }
}

extension View {
    /// `ScrollView.contentMargins(.top, …)` is iOS 17. On iOS 16 the default top
    /// margin stays as it is.
    @ViewBuilder
    func compatScrollContentTopMargin(_ length: CGFloat) -> some View {
        if #available(iOS 17.0, *) {
            contentMargins(.top, length, for: .scrollContent)
        } else {
            self
        }
    }

    /// `ScrollView.contentMargins(.bottom, …)` is iOS 17. On iOS 16 a clear
    /// safe-area inset reserves the same room for the floating controls.
    @ViewBuilder
    func compatScrollContentBottomMargin(_ length: CGFloat) -> some View {
        if #available(iOS 17.0, *) {
            contentMargins(.bottom, length, for: .scrollContent)
        } else if length > 0 {
            safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: length) }
        } else {
            self
        }
    }

    /// `onGeometryChange(for:…)` is iOS 18. On iOS 16 a background
    /// GeometryReader reports the same transformed value when it changes.
    func onGeometryChangeCompat<Value: Equatable>(for type: Value.Type, _ transform: @escaping (GeometryProxy) -> Value, action: @escaping (Value) -> Void) -> some View {
        modifier(GeometryChangeCompatModifier(transform: transform, action: action))
    }
}

struct GeometryChangeCompatModifier<Value: Equatable>: ViewModifier {
    let transform: (GeometryProxy) -> Value
    let action: (Value) -> Void

    func body(content: Content) -> some View {
        content.background(
            GeometryReader { proxy in
                let value = transform(proxy)
                Color.clear
                    .onAppear { action(value) }
                    .onChange(of: value) { new in action(new) }
            }
        )
    }
}
