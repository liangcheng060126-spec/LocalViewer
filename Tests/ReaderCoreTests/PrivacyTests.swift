import XCTest
@testable import ReaderCore

final class PrivacyTests: XCTestCase {
    func testExactWhitelistAndNoArbitraryStrings() throws {
        let report = DiagnosticReport(channel: .local, device: .iphone, systemMajor: 18, systemMinor: 5, physical: true, statuses: [.turnRules: .pass])
        let json = try report.json()
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        XCTAssertEqual(Set(object.keys), Set(DiagnosticReport.CodingKeys.allCases.map(\.rawValue)))
        let probes = try XCTUnwrap(object["probes"] as? [String: String])
        XCTAssertEqual(Set(probes.keys), Set(Probe.allCases.map(\.rawValue)))
        for value in probes.values { XCTAssertNotNil(ProbeStatus(rawValue: value)) }
        for forbidden in ["secret.pdf", "/private/", "https://", "192.168.0.1", "Token", "UDID", "550e8400-e29b-41d4-a716-446655440000", "stack", "password"] {
            XCTAssertFalse(json.contains(forbidden))
        }
        XCTAssertTrue(try report.markdown().contains(json))
    }
}
