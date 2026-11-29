import Foundation

struct DoseLog: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    let ownerID: UUID
    let medicationID: UUID
    let medicationName: String
    var penID: UUID?
    var timestamp: Date
    var amount: Double
    var unit: DoseUnit
    var notes: String?
    let createdAt: Date
    var updatedAt: Date
}
