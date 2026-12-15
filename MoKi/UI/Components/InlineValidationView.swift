import UIKit
import SnapKit

final class InlineValidationView: UIView {
    private let messageLabel: UILabel = {
        let label = UILabel()
        label.textColor = UIColor(red: 1, green: 0.68, blue: 0.78, alpha: 1)
        label.font = AppTheme.roundedFont(size: 15, weight: .regular)
        label.numberOfLines = 0
        return label
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(red: 0.28, green: 0.18, blue: 0.23, alpha: 1)
        layer.borderColor = AppTheme.accent.withAlphaComponent(0.55).cgColor
        layer.borderWidth = 1
        layer.cornerRadius = 16
        isHidden = true

        addSubview(messageLabel)
        messageLabel.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(
                UIEdgeInsets(top: 14, left: 16, bottom: 14, right: 16)
            )
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    func update(message: String?) {
        messageLabel.text = message
        isHidden = message == nil
        accessibilityLabel = message
    }
}
