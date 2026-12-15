import UIKit
import SnapKit

final class AppToastView: UIView {
    private let messageLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 16, weight: .regular)
        label.numberOfLines = 0
        label.setContentCompressionResistancePriority(.required, for: .vertical)
        return label
    }()

    init(message: String) {
        super.init(frame: .zero)

        backgroundColor = UIColor(red: 0.27, green: 0.27, blue: 0.30, alpha: 0.98)
        layer.cornerRadius = 22
        layer.borderWidth = 1
        layer.borderColor = UIColor.white.withAlphaComponent(0.16).cgColor
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.42
        layer.shadowRadius = 18
        layer.shadowOffset = CGSize(width: 0, height: 10)

        messageLabel.text = message
        addSubview(messageLabel)
        messageLabel.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(
                UIEdgeInsets(top: 18, left: 20, bottom: 18, right: 20)
            )
        }

        isAccessibilityElement = true
        accessibilityLabel = message
        accessibilityTraits = .staticText
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }
}
