import SceneKit
import XCTest
import simd

@testable import interactive_3d

final class SequenceValidatorTests: XCTestCase {

  private func validator(_ configs: [[String: Any]]) -> SequenceValidator {
    let validator = SequenceValidator()
    validator.configure(from: configs)
    return validator
  }

  private func group(
    _ name: String, _ order: [String], bidirectional: Bool = false, tied: String? = nil
  ) -> [String: Any] {
    var config: [String: Any] = ["group": name, "order": order, "bidirectional": bidirectional]
    if let tied { config["tiedGroup"] = tied }
    return config
  }

  private func nodes(_ names: String...) -> Set<SCNNode> {
    Set(names.map { name -> SCNNode in
      let node = SCNNode()
      node.name = name
      return node
    })
  }

  func testAllowsEveryTapWithoutAConfig() {
    XCTAssertTrue(SequenceValidator().isTapAllowed("A", selectedNodes: []))
  }

  func testAllowsOnlyTheNextNeighbourOnceStarted() {
    let v = validator([group("T", ["A", "B", "C"])])

    XCTAssertTrue(v.isTapAllowed("C", selectedNodes: []))
    XCTAssertTrue(v.isTapAllowed("B", selectedNodes: nodes("A")))
    XCTAssertFalse(v.isTapAllowed("C", selectedNodes: nodes("A")))
  }

  func testRejectsStepsBackwardUnlessBidirectional() {
    let oneWay = validator([group("T", ["A", "B", "C"])])
    let twoWay = validator([group("T", ["A", "B", "C"], bidirectional: true)])

    XCTAssertFalse(oneWay.isTapAllowed("A", selectedNodes: nodes("B")))
    XCTAssertTrue(twoWay.isTapAllowed("A", selectedNodes: nodes("B")))
  }

  func testAlwaysAllowsDeselectingAndPartsOutsideGroups() {
    let v = validator([group("T", ["A", "B", "C"])])

    XCTAssertTrue(v.isTapAllowed("C", selectedNodes: nodes("A", "C")))
    XCTAssertTrue(v.isTapAllowed("Gum", selectedNodes: nodes("A")))
  }

  func testStartsATiedGroupOnlyAtTheMatchingPosition() {
    let v = validator([
      group("Lower", ["L1", "L2", "L3"]),
      group("Upper", ["U1", "U2", "U3"], tied: "Lower"),
    ])

    XCTAssertTrue(v.isTapAllowed("U2", selectedNodes: nodes("L2")))
    XCTAssertFalse(v.isTapAllowed("U3", selectedNodes: nodes("L2")))
  }

  func testSkipsConfigsWithMissingFieldsAndResets() {
    let v = validator([["group": "T", "order": ["A", "B", "C"]]])
    XCTAssertTrue(v.isTapAllowed("C", selectedNodes: nodes("A")))

    let strict = validator([group("T", ["A", "B", "C"])])
    strict.reset()
    XCTAssertTrue(strict.isTapAllowed("C", selectedNodes: nodes("A")))
  }
}

final class ClipMoveTests: XCTestCase {

  private let lower = simd_float3(-1, -1, -1)
  private let upper = simd_float3(1, 1, 1)

  func testKeepsAMoveInsideTheBoxUnchanged() {
    let move = SceneManager.clipMove(
      simd_float3(0.5, 0.2, 0), from: .zero, lower: lower, upper: upper)

    XCTAssertEqual(move, simd_float3(0.5, 0.2, 0))
  }

  func testShortensAMoveAlongItsOwnDirection() {
    let move = SceneManager.clipMove(
      simd_float3(2, 1, 0), from: .zero, lower: lower, upper: upper)

    XCTAssertEqual(move, simd_float3(1, 0.5, 0))
  }

  func testOnlyLetsATargetOutsideTheBoxMoveBackIn() {
    let start = simd_float3(2, 0, 0)

    XCTAssertEqual(
      SceneManager.clipMove(simd_float3(1, 0, 0), from: start, lower: lower, upper: upper),
      .zero)
    XCTAssertEqual(
      SceneManager.clipMove(simd_float3(-1, 0, 0), from: start, lower: lower, upper: upper),
      simd_float3(-1, 0, 0))
  }
}
