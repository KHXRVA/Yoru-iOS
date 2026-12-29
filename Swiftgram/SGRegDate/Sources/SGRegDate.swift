import Foundation
import SwiftSignalKit
import TelegramPresentationData

import SGLogging
import SGStrings
import SGRegDateScheme
import AccountContext
import SGSimpleSettings
import SGAPI
import SGAPIToken
import SGDeviceToken

private let yoruRegistrationPoints: [(id: Int64, timestamp: Int64)] = [
    (1_000_000, 1380326400),
    (7_679_610, 1388448000),
    (15_835_244, 1392940000),
    (38_015_510, 1393632000),
    (54_845_238, 1411257000),
    (63_263_518, 1414454000),
    (101_260_938, 1425600000),
    (116_812_045, 1437696000),
    (130_029_930, 1441324000),
    (143_445_125, 1448928000),
    (152_079_341, 1453420000),
    (171_295_414, 1457481000),
    (181_783_990, 1460246000),
    (222_021_233, 1465344000),
    (278_941_742, 1473465600),
    (297_621_225, 1481846400),
    (337_808_429, 1487707200),
    (369_669_043, 1490918400),
    (400_169_472, 1501459200),
    (805_158_066, 1563208000),
    (1_974_255_900, 1634000000),
    (2_147_483_647, 1640995200),
    (5_000_000_000, 1643673600),
    (5_500_000_000, 1661990400),
    (6_000_000_000, 1677628800),
    (6_500_000_000, 1696118400),
    (7_000_000_000, 1709251200),
    (7_500_000_000, 1725148800),
    (8_000_000_000, 1740787200),
]

private func yoruEstimatedRegistrationDate(userId: Int64) -> Int64? {
    let points = yoruRegistrationPoints
    guard let first = points.first, let last = points.last, userId > 0 else {
        return nil
    }
    if userId <= first.id {
        return first.timestamp
    }
    let now = Int64(Date().timeIntervalSince1970)
    var lower = points[points.count - 2]
    var upper = last
    for index in 1 ..< points.count where userId <= points[index].id {
        lower = points[index - 1]
        upper = points[index]
        break
    }
    let fraction = Double(userId - lower.id) / Double(upper.id - lower.id)
    return min(now, lower.timestamp + Int64(fraction * Double(upper.timestamp - lower.timestamp)))
}

public enum RegDateError {
    case generic
}

public func getRegDate(context: AccountContext, peerId: Int64) -> Signal<RegDate?, NoError> {
    return Signal { subscriber in
        if let regDateData = SGSimpleSettings.shared.regDateCache[String(peerId)], let regDate = try? JSONDecoder().decode(RegDate.self, from: regDateData), regDate.validUntil == 0 || regDate.validUntil > Int64(Date().timeIntervalSince1970) {
            subscriber.putNext(regDate)
            subscriber.putCompletion()
        } else if SGSimpleSettings.shared.showRegDate, let date = yoruEstimatedRegistrationDate(userId: peerId) {
            subscriber.putNext(RegDate(from: date, to: date, validUntil: 0))
            subscriber.putCompletion()
        } else {
            subscriber.putNext(nil)
            subscriber.putCompletion()
        }

        return EmptyDisposable
    }
}
