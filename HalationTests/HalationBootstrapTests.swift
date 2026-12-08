import Testing
@testable import Halation

@Suite("Halation Bootstrap")
struct HalationBootstrapTests {
    @Test("RootShellView initializes without error")
    @MainActor
    func rootShellInitialization() {
        let view = RootShellView()
        _ = view.body
    }
}
