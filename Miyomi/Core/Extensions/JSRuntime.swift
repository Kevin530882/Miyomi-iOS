import Foundation
import JavaScriptCore

enum JSRuntimeError: Error, LocalizedError {
    case contextUnavailable
    case evaluationFailed(String)

    var errorDescription: String? {
        switch self {
        case .contextUnavailable:
            return "Unable to create JavaScriptCore context."
        case .evaluationFailed(let message):
            return message
        }
    }
}

/// Minimal JavaScriptCore wrapper that will host iOS-compatible JS extensions.
final class JSRuntime {
    private let context: JSContext
    private var lastError: String?

    init() throws {
        guard let context = JSContext() else {
            throw JSRuntimeError.contextUnavailable
        }
        self.context = context
        self.context.exceptionHandler = { [weak self] _, exception in
            self?.lastError = exception?.toString() ?? "Unknown JavaScript error"
        }
    }

    @discardableResult
    func evaluate(_ script: String) throws -> JSValue? {
        lastError = nil
        let result = context.evaluateScript(script)
        if let lastError {
            throw JSRuntimeError.evaluationFailed(lastError)
        }
        return result
    }
}
