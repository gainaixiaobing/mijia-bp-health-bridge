import Foundation

/// 本地人员。人数不设上限；机主（isOwner）全局唯一，只有机主的记录写 Apple 健康。
struct Person: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var name: String
    var colorHex: String
    var isOwner: Bool
    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        colorHex: String = Person.palette.randomElement() ?? "#2BB6B0",
        isOwner: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.isOwner = isOwner
        self.createdAt = createdAt
    }

    var initial: String {
        String(name.prefix(1))
    }

    static let palette = ["#2BB6B0", "#E08B4D", "#6C7BE0", "#D4639B", "#4D9BE0", "#7BA84D"]
}

/// 一次测量。personID 是归属；广播里没有身份，归属只来自界面选择。
struct Reading: Identifiable, Codable, Equatable {
    var id: UUID
    var personID: UUID
    var measuredAt: Date
    var systolic: Int
    var diastolic: Int
    var pulse: Int
    var flags: UInt8
    var healthSaved: Bool
    var externalID: String

    init(
        id: UUID = UUID(),
        personID: UUID,
        measuredAt: Date,
        systolic: Int,
        diastolic: Int,
        pulse: Int,
        flags: UInt8,
        healthSaved: Bool = false,
        externalID: String
    ) {
        self.id = id
        self.personID = personID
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
