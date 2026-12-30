// SPDX-License-Identifier: MIT
import Foundation

struct SelfTestFailure: Error, Equatable {
    let message: String
}

enum SelfTest {
    nonisolated(unsafe) static var checks = 0
    nonisolated(unsafe) static var failures = 0
    nonisolated(unsafe) static var currentSuite = ""

    static func suite(_ name: String) {
        currentSuite = name
        print("— \(name)")
    }

    static func check(_ condition: Bool, _ message: @autoclosure () -> String = "", file: StaticString = #fileID, line: UInt = #line) {
        checks += 1
        if !condition {
            failures += 1
            let detail = message()
            print("  ✘ \(file):\(line)\(detail.isEmpty ? "" : " — \(detail)")")
        }
    }

    static func equal<T: Equatable>(_ lhs: T, _ rhs: T, _ message: @autoclosure () -> String = "", file: StaticString = #fileID, line: UInt = #line) {
        check(lhs == rhs, message().isEmpty ? "\(lhs) != \(rhs)" : message(), file: file, line: line)
    }

    static func expectThrows<E: Error & Equatable>(_ expected: E, file: StaticString = #fileID, line: UInt = #line, _ body: () throws -> Void) {
        checks += 1
        do {
            try body()
            failures += 1
            print("  ✘ \(file):\(line) — expected error \(expected), but nothing was thrown")
        } catch let error as E {
            if error != expected {
                failures += 1
                print("  ✘ \(file):\(line) — expected \(expected), got \(error)")
            }
        } catch {
            failures += 1
            print("  ✘ \(file):\(line) — expected \(expected), got \(error)")
        }
    }
}
