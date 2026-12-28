import Foundation

#if targetEnvironment(simulator)

extension PackStore {
    func installTestPack() async {
        let arguments = ProcessInfo.processInfo.arguments
        guard packVersion == nil, let index = arguments.firstIndex(of: "-shootPack"), index + 1 < arguments.count else { return }
        try? await install(from: URL(fileURLWithPath: arguments[index + 1], isDirectory: true)) { _ in }
    }
}
#endif
