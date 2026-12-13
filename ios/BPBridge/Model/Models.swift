import Foundation

/// 一次测量。App 现在只服务一个人，所以记录里不再有归属字段。
struct Reading: Identifiable, Codable, Equatable {
    var id: UUID
    var measuredAt: Date
    var systolic: Int
    var diastolic: Int
    var pulse: Int
    var flags: UInt8
    var healthSaved: Bool
    var externalID: String

    init(
        id: UUID = UUID(),
        measuredAt: Date,
        systolic: Int,
        diastolic: Int,
        pulse: Int,
        flags: UInt8,
        healthSaved: Bool = false,
        externalID: String
    ) {
        self.id = id
        self.measuredAt = measuredAt
        self.systolic = systolic
        self.diastolic = diastolic
        self.pulse = pulse
        self.flags = flags
        self.healthSaved = healthSaved
        self.externalID = externalID
    }

    var irregularHeartbeat: Bool { flags & 0x01 == 0x01 }
}
