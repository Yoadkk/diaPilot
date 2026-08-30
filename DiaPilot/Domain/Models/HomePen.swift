import Foundation

struct HomePen: Identifiable, Equatable, Sendable {
    var id: UUID { pen.id }
    let medicationName: String
    let doseUnit: DoseUnit
    let pen: Pen
    let expirationPresentation: ExpirationPresentation
    let presentationState: HomePenPresentationState
}
