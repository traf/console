import Foundation

/// The one way to reach calls macOS keeps to itself. They can go away in any update, so every one is optional, and what
/// uses it has to do without.
public enum PrivateCall {
    case skyLight, displayServices, applicationServices, accessibility
    /// Already loaded in every app.
    case system

    private var path: String? {
        switch self {
        case .skyLight: "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"
        case .displayServices: "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"
        case .applicationServices: "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices"
        case .accessibility: "/usr/lib/libAccessibility.dylib"
        case .system: nil
        }
    }

    /// `type` has to be a `@convention(c)` function that matches macOS's own.
    public func callAsFunction<Function>(_ name: String, as type: Function.Type) -> Function? {
        guard let library = dlopen(path, RTLD_LAZY), let symbol = dlsym(library, name) else { return nil }
        return unsafeBitCast(symbol, to: type)
    }
}
