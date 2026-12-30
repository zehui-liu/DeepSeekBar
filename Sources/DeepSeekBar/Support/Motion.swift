// SPDX-License-Identifier: MIT
import SwiftUI

/// Shared motion vocabulary.
///
/// Apple's defaults: critically damped springs (damping 1.0, response 0.3–0.4) for
/// UI state changes; bounce is reserved for momentum-driven gestures (this app has
/// none). Views pass the system Reduce Motion value from `@Environment`; when it is
/// enabled, springs and moves degrade to short cross-fades and rotation/spinning stops.
enum Motion {
    /// Default layout / state-change spring.
    static var spring: Animation { .spring(response: 0.32, dampingFraction: 1.0) }

    /// Snappier spring for small controls (segmented thumb, bars).
    static var springSnappy: Animation { .spring(response: 0.26, dampingFraction: 1.0) }

    /// Short cross-fade for content swaps.
    static var crossFade: Animation { .easeInOut(duration: 0.18) }

    /// Press feedback must feel immediate (100ms ease-out).
    static var press: Animation { .easeOut(duration: 0.1) }

    /// Hover highlights ease in gently.
    static var hover: Animation { .easeOut(duration: 0.15) }

    static func spring(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeInOut(duration: 0.16) : spring
    }

    static func springSnappy(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeInOut(duration: 0.14) : springSnappy
    }

    static func crossFade(reduceMotion: Bool) -> Animation {
        .easeInOut(duration: reduceMotion ? 0.2 : 0.18)
    }
}
