import UIKit

extension UILabel {
    func setLineSpacing(_ spacing: CGFloat) {
        guard let text else { return }
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = spacing
        attributedText = NSAttributedString(
            string: text,
            attributes: [.font: font as Any, .foregroundColor: textColor as Any, .paragraphStyle: paragraph]
        )
    }
}
