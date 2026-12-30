// SPDX-License-Identifier: MIT
import Foundation

// Lightweight self-test runner (the Command Line Tools toolchain has no xctest host).
// Run with: swift run --build-system native DeepSeekBarSelfTest

await runDecodingTests()
runUsageTimeTests()
runAggregatorTests()
runFormattingTests()
runSnapshotCacheTests()

print("")
print("\(SelfTest.checks) checks, \(SelfTest.failures) failure(s)")
exit(SelfTest.failures == 0 ? 0 : 1)
