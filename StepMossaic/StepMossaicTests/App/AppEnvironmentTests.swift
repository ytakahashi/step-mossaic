import Foundation
import StepMossaicDomain
import Testing

@testable import StepMossaic

@MainActor
@Test(
  "Returning to the foreground syncs only once Health access is resolved",
  arguments: [
    (HealthAuthorizationStatus.notDetermined, 0), (.unavailable, 0), (.requested, 1),
  ])
func foregroundReturnSyncsWhenAuthorized(
  status: HealthAuthorizationStatus, expectedSyncs: Int
) async throws {
  // Arrange
  let environment = AppEnvironment(
    modelContainer: try AppModelContainer.make(inMemory: true),
    source: FakeStepSource(status: status))

  // Act
  await environment.syncAfterForegroundReturn()

  // Assert
  #expect(environment.syncModel.completedSyncCount == expectedSyncs)
}
