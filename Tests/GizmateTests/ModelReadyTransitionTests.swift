import XCTest
@testable import Gizmate

final class ModelReadyTransitionTests: XCTestCase {
    /// Every `refresh()` cycles installed models `.ok → .checking → .ok`; the
    /// `.checking` blip must not erase what is known about a model.
    func testCheckingBlipKeepsThePriorAnswer() {
        let observed = ModelReadyTransition.merge(into: ["gpt-oss:20b": .ok], current: ["gpt-oss:20b": .checking])
        XCTAssertEqual(observed["gpt-oss:20b"], .ok)
    }

}
