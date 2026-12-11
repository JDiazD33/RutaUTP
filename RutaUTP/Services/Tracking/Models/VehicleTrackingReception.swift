import Foundation

private struct WireKey: CodingKey {
    let stringValue: String
    let intValue: Int? = nil
    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { return nil }
}

enum VehicleTrackingWire {
    static let maximumBytes = 4096

    static func identifier(_ text: String) -> Bool {
        let bytes = Array(text.utf8)
        func alphanumeric(_ b: UInt8) -> Bool {
            (48...57).contains(b) || (65...90).contains(b) || (97...122).contains(b)
        }
        return !bytes.isEmpty && bytes.count <= 128 && alphanumeric(bytes[0])
            && bytes.allSatisfy { alphanumeric($0) || [58, 46, 95, 45].contains($0) }
    }

    static func invalid(_ decoder: Decoder) -> DecodingError {
        .dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Contrato MQTT inválido"))
    }

    static func position(data: Data, topic: String, retained: Bool = false) -> VehiclePosition? {
        guard data.count <= maximumBytes, !retained,
              let decoded = try? JSONDecoder().decode(VehiclePositionWire.self, from: data) else { return nil }
        let parts = topic.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 4, parts[0] == "rutautp", parts[1] == "vehiculos",
              parts[2] == decoded.position.id, parts[3] == "posicion" else { return nil }
        return decoded.position
    }
}

private struct VehiclePositionWire: Decodable {
    let position: VehiclePosition
    private enum Keys: String, CodingKey {
        case vehicleId, routeId, linea, lat, lon, speed, heading, timestamp
        case schemaVersion, dataOrigin
    }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: WireKey.self)
        let keys = Set(fields.allKeys.map(\.stringValue))
        let legacyKeys: Set<String> = ["vehicleId", "routeId", "linea", "lat", "lon", "speed", "heading", "timestamp"]
        let values = try decoder.container(keyedBy: Keys.self)
        let isLegacy = !keys.contains("schemaVersion")
        if isLegacy {
            guard keys == legacyKeys else { throw VehicleTrackingWire.invalid(decoder) }
        } else {
            let required = legacyKeys.union(["schemaVersion", "dataOrigin"])
            guard try values.decode(Int.self, forKey: .schemaVersion) == 2,
                  required.isSubset(of: keys) else { throw VehicleTrackingWire.invalid(decoder) }
            // Algunos servidores v2 incluyen campos opcionales sin valor.
            // Un dato desconocido con contenido sigue fuera del contrato.
            for key in fields.allKeys where !required.contains(key.stringValue) {
                guard try fields.decodeNil(forKey: key) else { throw VehicleTrackingWire.invalid(decoder) }
            }
        }
        let id = try values.decode(String.self, forKey: .vehicleId)
        let route = try values.decode(String.self, forKey: .routeId)
        let line = try values.decode(String.self, forKey: .linea)
        let lat = try values.decode(Double.self, forKey: .lat)
        let lon = try values.decode(Double.self, forKey: .lon)
        let speed = try values.decode(Double.self, forKey: .speed)
        let heading = try values.decode(Double.self, forKey: .heading)
        let timestamp = try values.decode(Double.self, forKey: .timestamp)
        guard VehicleTrackingWire.identifier(id), VehicleTrackingWire.identifier(route),
              !line.isEmpty, line.count <= 128, line == line.trimmingCharacters(in: .whitespacesAndNewlines),
              line.rangeOfCharacter(from: .controlCharacters) == nil,
              lat.isFinite, abs(lat) <= 90, lon.isFinite, abs(lon) <= 180,
              speed.isFinite, heading.isFinite, timestamp.isFinite, timestamp >= 0
        else { throw VehicleTrackingWire.invalid(decoder) }
        guard !id.lowercased().hasPrefix("sim:") else { throw VehicleTrackingWire.invalid(decoder) }
        let origin: VehicleDataOrigin
        if isLegacy {
            origin = .legacyUnknown
        } else {
            origin = try values.decode(VehicleDataOrigin.self, forKey: .dataOrigin)
            guard origin == .observed, speed == -1 || (0...30).contains(speed),
                  heading == -1 || (0..<360).contains(heading)
            else { throw VehicleTrackingWire.invalid(decoder) }
        }
        position = VehiclePosition(id: id, linea: line, routeId: route, lat: lat, lon: lon,
            heading: heading, speed: speed, timestamp: timestamp, dataOrigin: origin)
    }
}
