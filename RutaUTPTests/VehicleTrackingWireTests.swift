import XCTest
@testable import RutaUTP

final class VehicleTrackingWireTests: XCTestCase {
    private func data(_ value: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: value, options: .sortedKeys)
    }

    private func positionBody(origin: String? = "observed", changes: [String: Any] = [:]) -> [String: Any] {
        var value: [String: Any] = ["vehicleId": "bus-1", "routeId": "route", "linea": "C-01",
            "lat": -12.0, "lon": -77.0, "speed": 5, "heading": 90, "timestamp": 1_000]
        if let origin {
            value["schemaVersion"] = 2
            value["dataOrigin"] = origin
        }
        return value.merging(changes) { _, new in new }
    }

    private func position(origin: String? = "observed", changes: [String: Any] = [:]) throws -> VehiclePosition {
        let body = positionBody(origin: origin, changes: changes)
        return try XCTUnwrap(VehicleTrackingWire.position(data: data(body),
            topic: "rutautp/vehiculos/\(body["vehicleId"]!)/posicion"))
    }

    func testV2ObservadaConservaProcedencia() throws {
        let value = try position(origin: "observed", changes: ["vehicleId": "observed-1"])
        XCTAssertEqual(value.dataOrigin, .observed)
    }

    func testV2AceptaMetadatosOpcionalesSoloSiEstanVacios() throws {
        let value = try position(changes: ["optional": NSNull()])
        XCTAssertEqual(value.dataOrigin, .observed)
        let topic = "rutautp/vehiculos/bus-1/posicion"
        let body = positionBody(changes: ["optional": 1])
        XCTAssertNil(try VehicleTrackingWire.position(data: data(body), topic: topic))
    }

    func testLegadoMarcadoDesconocido() throws {
        let value = try position(origin: nil, changes: ["vehicleId": "legacy-1"])
        XCTAssertEqual(value.dataOrigin, .legacyUnknown)
    }

    func testLegadoNoPuedeUsarIdentificadorReservado() throws {
        let body = positionBody(origin: nil, changes: ["vehicleId": "sim:bus-1"])
        XCTAssertNil(try VehicleTrackingWire.position(data: data(body), topic: "rutautp/vehiculos/\(body["vehicleId"]!)/posicion"))
    }

    func testVersionDesconocidaOIncompletaNuncaCaeALegado() throws {
        let topic = "rutautp/vehiculos/bus-1/posicion"
        for change: [String: Any] in [["schemaVersion": 99], ["schemaVersion": NSNull()], ["schemaVersion": true],
            ["dataOrigin": "unknown"], ["dataOrigin": "legacy_unknown"], ["dataOrigin": true]] {
            XCTAssertNil(try VehicleTrackingWire.position(data: data(positionBody(changes: change)), topic: topic))
        }
        var missing = positionBody(); missing.removeValue(forKey: "dataOrigin")
        XCTAssertNil(try VehicleTrackingWire.position(data: data(missing), topic: topic))
    }

    func testCamposPosicionFueraDeContratoSeRechazan() throws {
        let topic = "rutautp/vehiculos/bus-1/posicion"
        for change: [String: Any] in [["lat": 91], ["lon": -181], ["lat": true], ["timestamp": true],
            ["timestamp": -1], ["speed": 31], ["heading": 360], ["linea": " C-01"], ["routeId": "a/b"], ["extra": 1]] {
            XCTAssertNil(try VehicleTrackingWire.position(data: data(positionBody(changes: change)), topic: topic))
        }
    }

    func testTopicoIDRetainedYTamanio() throws {
        let body = try data(positionBody())
        XCTAssertNil(VehicleTrackingWire.position(data: body, topic: "rutautp/vehiculos/otro/posicion"))
        XCTAssertNil(VehicleTrackingWire.position(data: body, topic: "rutautp/vehiculos/bus-1/posicion", retained: true))
        XCTAssertNil(VehicleTrackingWire.position(data: Data(repeating: 32, count: 4097), topic: "x"))
    }
}
