// Optional iOS Live Activity & Dynamic Island widget for Caskade.
//
// Xcode setup (when signing a Widget Extension target):
// 1. Add a Widget Extension target named `CaskadeLiveActivity` (iOS 16.2+)
//    with `NSSupportsLiveActivities = YES` in its Info.plist.
// 2. Include `CaskadeSessionAttributes.swift` and this file in the
//    `CaskadeLiveActivity` target.
// 3. Ensure the main `Runner` target embeds `CaskadeLiveActivity.appex` and
//    declares `NSSupportsLiveActivities = YES` in `ios/Runner/Info.plist`
//    (removed for 1.0 until this target ships, #31), and switch
//    `createDefaultActiveSessionBridge` back to the method channel on iOS.

#if canImport(ActivityKit) && canImport(WidgetKit) && canImport(SwiftUI)
import ActivityKit
import SwiftUI
import WidgetKit

@available(iOS 16.2, *)
private enum CaskadeSessionLinks {
  static let openRemote = URL(string: "caskade://session/remote")!
  static let stopGame = URL(string: "caskade://session/stop")!
}

@available(iOS 16.2, *)
struct CaskadeLiveActivityWidget: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: CaskadeSessionAttributes.self) { context in
      CaskadeLockScreenSessionView(state: context.state)
        .widgetURL(CaskadeSessionLinks.openRemote)
        .activityBackgroundTint(Color.black.opacity(0.85))
        .activitySystemActionForegroundColor(Color.white)
    } dynamicIsland: { context in
      DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          VStack(alignment: .leading, spacing: 2) {
            Label(context.state.gameTitle, systemImage: "gamecontroller.fill")
              .font(.headline)
              .lineLimit(1)
            Text("Playing on \(context.state.instanceName)")
              .font(.caption)
              .foregroundStyle(.secondary)
              .lineLimit(1)
          }
        }
        DynamicIslandExpandedRegion(.trailing) {
          Text(
            timerInterval: context.state.startedAt...Date.distantFuture,
            countsDown: false
          )
          .font(.caption.monospacedDigit())
          .foregroundStyle(.secondary)
          .frame(maxWidth: 64, alignment: .trailing)
        }
        DynamicIslandExpandedRegion(.bottom) {
          HStack(spacing: 12) {
            Link(destination: CaskadeSessionLinks.openRemote) {
              Label("Open remote", systemImage: "dpad.fill")
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(.white.opacity(0.14), in: Capsule())
            }
            Link(destination: CaskadeSessionLinks.stopGame) {
              Label("Stop", systemImage: "stop.fill")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
                .background(.red.opacity(0.18), in: Capsule())
            }
          }
          .padding(.top, 4)
        }
      } compactLeading: {
        Image(systemName: "gamecontroller.fill")
          .foregroundStyle(.cyan)
      } compactTrailing: {
        Text(
          timerInterval: context.state.startedAt...Date.distantFuture,
          countsDown: false
        )
        .font(.caption2.monospacedDigit())
        .frame(maxWidth: 48, alignment: .trailing)
      } minimal: {
        Image(systemName: "gamecontroller.fill")
          .foregroundStyle(.cyan)
      }
      .widgetURL(CaskadeSessionLinks.openRemote)
    }
  }
}

@available(iOS 16.2, *)
private struct CaskadeLockScreenSessionView: View {
  let state: CaskadeSessionAttributes.ContentState

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(alignment: .firstTextBaseline) {
        Label(state.gameTitle, systemImage: "gamecontroller.fill")
          .font(.headline)
          .foregroundStyle(.white)
          .lineLimit(1)
        Spacer(minLength: 8)
        Text(
          timerInterval: state.startedAt...Date.distantFuture,
          countsDown: false
        )
        .font(.subheadline.monospacedDigit())
        .foregroundStyle(.secondary)
      }

      Text("Playing on \(state.instanceName)")
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(1)

      HStack(spacing: 10) {
        Link(destination: CaskadeSessionLinks.openRemote) {
          Label("Open remote", systemImage: "dpad.fill")
            .font(.caption.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
        }
        Link(destination: CaskadeSessionLinks.stopGame) {
          Label("Stop", systemImage: "stop.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.red)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(.red.opacity(0.18), in: RoundedRectangle(cornerRadius: 8))
        }
      }
    }
    .padding(14)
  }
}

@available(iOS 16.2, *)
@main
struct CaskadeLiveActivityBundle: WidgetBundle {
  var body: some Widget {
    CaskadeLiveActivityWidget()
  }
}
#endif
