import SwiftUI

/// 参考范围：只做提示，不做诊断。
/// 阈值取自《中国高血压防治指南》诊室血压分类（收缩压/舒张压任一档取较高者）。
enum ReferenceRange: String {
    case low = "偏低"
    case normal = "正常"
    case highNormal = "正常高值"
    case high = "偏高"

    init(systolic: Int, diastolic: Int) {
        if systolic >= 140 || diastolic >= 90 {
            self = .high
        } else if systolic >= 120 || diastolic >= 80 {
            self = .highNormal
        } else if systolic < 90 || diastolic < 60 {
            self = .low
        } else {
            self = .normal
        }
    }

    var color: Color {
        switch self {
        case .normal: return .teal
        case .highNormal: return .orange
        case .high: return .red
        case .low: return .blue
        }
    }

    /// 界面上固定跟在提示后面，避免被当成诊断结论。
    static let disclaimer = "仅供参考，不作诊断"
}
