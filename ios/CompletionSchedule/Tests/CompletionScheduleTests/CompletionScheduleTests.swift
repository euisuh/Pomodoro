import XCTest
@testable import CompletionSchedule

final class CompletionScheduleTests: XCTestCase {
  func testRemainingSubtractsAuthorizationWait() {
    XCTAssertEqual(
      CompletionSchedule.remaining(delayMs: 10_000, started: 100, now: 102.5)!,
      7.5, accuracy: 0.0001)
  }

  func testRemainingNilWhenElapsed() {
    XCTAssertNil(CompletionSchedule.remaining(delayMs: 1_000, started: 0, now: 1))
    XCTAssertNil(CompletionSchedule.remaining(delayMs: 1_000, started: 0, now: 5))
  }

  func testNewerScheduleSupersedesStaleCallback() {
    var schedule = CompletionSchedule()
    let first = schedule.begin()
    let second = schedule.begin()
    XCTAssertFalse(schedule.isCurrent(first))
    XCTAssertTrue(schedule.isCurrent(second))
  }

  func testCancelBeforeAuthorizationReturnsAddsNoRequest() {
    var schedule = CompletionSchedule()
    let token = schedule.begin()
    schedule.invalidate()  // cancel arrives while requestAuthorization is pending
    XCTAssertFalse(schedule.isCurrent(token))
  }

  func testCancelPreservesDeliveredOnlyWhenTrue() {
    XCTAssertFalse(CompletionSchedule.removesDelivered(true))
    XCTAssertTrue(CompletionSchedule.removesDelivered(false))
    XCTAssertTrue(CompletionSchedule.removesDelivered(nil))
  }
}
