import Foundation

#if canImport(ActivityKit)
import ActivityKit

/// Shared ActivityKit attributes for Caskade's active-session Live Activity.
///
/// Include this file in both the main `Runner` target and the optional
/// `CaskadeLiveActivity` Widget Extension target in Xcode.
@available(iOS 16.2, *)
public struct CaskadeSessionAttributes: ActivityAttributes {
  public struct ContentState: Codable, Hashable {
    public let gameId: String
    public let gameTitle: String
    public let instanceName: String
    public let startedAt: Date

    public init(
      gameId: String,
      gameTitle: String,
      instanceName: String,
      startedAt: Date
    ) {
      self.gameId = gameId
      self.gameTitle = gameTitle
      self.instanceName = instanceName
      self.startedAt = startedAt
    }
  }

  public let instanceId: String

  public init(instanceId: String) {
    self.instanceId = instanceId
  }
}
#endif
