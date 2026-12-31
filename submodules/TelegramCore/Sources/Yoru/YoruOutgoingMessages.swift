import Foundation
import Postbox
import YoruSettings

private let yoruScheduledTextDelay: Int32 = 12
private let yoruScheduledMediaDelay: Int32 = 30

func yoruTransformOutgoingMessages(accountPeerId: PeerId, peerId: PeerId, messages: [EnqueueMessage]) -> [EnqueueMessage] {
    let messages = YoruPluginHooks.shared.transform(peerId: peerId, messages: messages)
    let settings = YoruGhostSettings.current(accountId: accountPeerId.toInt64())
    let sendSilently: Bool
    switch settings.sendWithoutSound {
    case .never:
        sendSilently = false
    case .inGhostMode:
        sendSilently = settings.isGhostModeActive
    case .always:
        sendSilently = true
    }
    let schedule = settings.useScheduledMessages && peerId != accountPeerId && peerId.namespace != Namespaces.Peer.SecretChat && !YoruExclusions.shared.isGhostExcluded(peerId: peerId.toInt64())
    if !sendSilently && !schedule {
        return messages
    }
    let timestamp = Int32(CFAbsoluteTimeGetCurrent() + NSTimeIntervalSince1970)
    return messages.map { message in
        var hasMedia = false
        if case let .message(_, _, _, mediaReference, _, _, _, _, _, _) = message, mediaReference != nil {
            hasMedia = true
        }
        return message.withUpdatedAttributes { attributes in
            var attributes = attributes
            if sendSilently && !attributes.contains(where: { $0 is NotificationInfoMessageAttribute }) {
                attributes.append(NotificationInfoMessageAttribute(flags: .muted))
            }
            if schedule && !attributes.contains(where: { $0 is OutgoingScheduleInfoMessageAttribute || $0 is OutgoingQuickReplyMessageAttribute }) {
                let delay = hasMedia ? yoruScheduledMediaDelay : yoruScheduledTextDelay
                attributes.append(OutgoingScheduleInfoMessageAttribute(scheduleTime: timestamp + delay, repeatPeriod: nil))
            }
            return attributes
        }
    }
}
