import Foundation

#if !canImport(Combine)
/// Minimal Linux/WSL testing shim so ViewModels using iOS 16+ Combine
/// (`ObservableObject` / `@Published`) compile and run under `swift test` on Linux.
/// Compiled out completely on Apple platforms where Combine is available.
public protocol ObservableObject: AnyObject {}

@propertyWrapper
public struct Published<Value> {
    public var wrappedValue: Value

    public init(wrappedValue: Value) {
        self.wrappedValue = wrappedValue
    }
}
#endif
