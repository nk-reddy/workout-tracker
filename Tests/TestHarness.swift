import Foundation

struct AssertionFailure: Error, CustomStringConvertible {
    let message: String
    let file: String
    let line: Int

    var description: String {
        let filename = (file as NSString).lastPathComponent
        return "\(filename):\(line): \(message)"
    }
}

final class TestRunner {
    struct TestCase {
        let suite: String
        let name: String
        let body: () throws -> Void
    }

    private var tests: [TestCase] = []
    private(set) var passedCount = 0
    private(set) var failedCount = 0
    private var failures: [(suite: String, name: String, error: String)] = []

    func register(suite: String, _ name: String, _ body: @escaping () throws -> Void) {
        tests.append(TestCase(suite: suite, name: name, body: body))
    }

    @discardableResult
    func runAll() -> Bool {
        passedCount = 0
        failedCount = 0
        failures.removeAll()

        var currentSuite = ""
        for test in tests {
            if test.suite != currentSuite {
                currentSuite = test.suite
                print("\n[\(currentSuite)]")
            }
            do {
                try test.body()
                passedCount += 1
                print("  PASS  \(test.name)")
            } catch let failure as AssertionFailure {
                failedCount += 1
                let msg = failure.description
                failures.append((test.suite, test.name, msg))
                print("  FAIL  \(test.name) -> \(msg)")
            } catch {
                failedCount += 1
                let msg = "Unexpected error: \(error)"
                failures.append((test.suite, test.name, msg))
                print("  FAIL  \(test.name) -> \(msg)")
            }
        }

        let total = passedCount + failedCount
        print("\n========================================")
        print("Total: \(total) | Passed: \(passedCount) | Failed: \(failedCount)")
        if !failures.isEmpty {
            print("\nFailures:")
            for f in failures {
                print("  - [\(f.suite)] \(f.name): \(f.error)")
            }
        }
        print("========================================")
        return failedCount == 0
    }
}

func assertEqual<T: Equatable>(
    _ actual: T,
    _ expected: T,
    _ message: String = "",
    file: String = #file,
    line: Int = #line
) throws {
    guard actual == expected else {
        let extra = message.isEmpty ? "" : " (\(message))"
        throw AssertionFailure(
            message: "Expected \(String(describing: expected)), got \(String(describing: actual))\(extra)",
            file: file,
            line: line
        )
    }
}

func assertNotEqual<T: Equatable>(
    _ actual: T,
    _ unexpected: T,
    _ message: String = "",
    file: String = #file,
    line: Int = #line
) throws {
    guard actual != unexpected else {
        let extra = message.isEmpty ? "" : " (\(message))"
        throw AssertionFailure(
            message: "Expected value different from \(String(describing: unexpected))\(extra)",
            file: file,
            line: line
        )
    }
}

func assertApprox(
    _ actual: Double,
    _ expected: Double,
    tolerance: Double = 1e-6,
    _ message: String = "",
    file: String = #file,
    line: Int = #line
) throws {
    guard actual.isFinite && expected.isFinite else {
        let extra = message.isEmpty ? "" : " (\(message))"
        throw AssertionFailure(
            message: "Non-finite value in assertApprox: actual=\(actual), expected=\(expected)\(extra)",
            file: file,
            line: line
        )
    }
    let diff = abs(actual - expected)
    guard diff <= tolerance else {
        let extra = message.isEmpty ? "" : " (\(message))"
        throw AssertionFailure(
            message: "Expected \(expected) ± \(tolerance), got \(actual) (diff=\(diff))\(extra)",
            file: file,
            line: line
        )
    }
}

func assertTrue(
    _ condition: Bool,
    _ message: String = "Expected true, got false",
    file: String = #file,
    line: Int = #line
) throws {
    guard condition else {
        throw AssertionFailure(message: message, file: file, line: line)
    }
}

func assertFalse(
    _ condition: Bool,
    _ message: String = "Expected false, got true",
    file: String = #file,
    line: Int = #line
) throws {
    guard !condition else {
        throw AssertionFailure(message: message, file: file, line: line
        )
    }
}

func assertNil<T>(
    _ value: T?,
    _ message: String = "",
    file: String = #file,
    line: Int = #line
) throws {
    if let value {
        let extra = message.isEmpty ? "" : " (\(message))"
        throw AssertionFailure(
            message: "Expected nil, got \(String(describing: value))\(extra)",
            file: file,
            line: line
        )
    }
}

@discardableResult
func assertNotNil<T>(
    _ value: T?,
    _ message: String = "",
    file: String = #file,
    line: Int = #line
) throws -> T {
    guard let value else {
        let extra = message.isEmpty ? "" : " (\(message))"
        throw AssertionFailure(message: "Expected non-nil value\(extra)", file: file, line: line)
    }
    return value
}

func assertThrows(
    _ message: String = "Expected error to be thrown",
    file: String = #file,
    line: Int = #line,
    _ body: () throws -> Void
) throws {
    do {
        try body()
    } catch {
        return
    }
    throw AssertionFailure(message: message, file: file, line: line)
}

func assertThrowsMatching<E: Error>(
    _ errorType: E.Type,
    _ message: String = "",
    file: String = #file,
    line: Int = #line,
    _ body: () throws -> Void
) throws {
    do {
        try body()
    } catch is E {
        return
    } catch {
        let extra = message.isEmpty ? "" : " (\(message))"
        throw AssertionFailure(
            message: "Expected error of type \(E.self), got \(type(of: error)): \(error)\(extra)",
            file: file,
            line: line
        )
    }
    let extra = message.isEmpty ? "" : " (\(message))"
    throw AssertionFailure(
        message: "Expected error of type \(E.self), but nothing was thrown\(extra)",
        file: file,
        line: line
    )
}
