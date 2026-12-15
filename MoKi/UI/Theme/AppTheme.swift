import UIKit

enum AppTheme {
    static let background = UIColor(red: 0.125, green: 0.125, blue: 0.125, alpha: 1)
    static let fieldBackground = UIColor(red: 0.18, green: 0.18, blue: 0.19, alpha: 1)
    static let fieldBorder = UIColor(red: 0.34, green: 0.34, blue: 0.37, alpha: 1)
    static let primaryText = UIColor.white
    static let secondaryText = UIColor(red: 0.73, green: 0.71, blue: 0.75, alpha: 1)
    static let accent = UIColor(red: 1, green: 0.52, blue: 0.70, alpha: 1)
    static let gradientStart = UIColor(red: 1, green: 0.08, blue: 0.47, alpha: 1)
    static let gradientEnd = UIColor(red: 1, green: 0.48, blue: 0.12, alpha: 1)

    static func roundedFont(size: CGFloat, weight: UIFont.Weight) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(.rounded) else { return base }
        return UIFont(descriptor: descriptor, size: size)
    }
}
