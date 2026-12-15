import UIKit
import SnapKit

final class FriendsEmptyStateView: UIView {
    private let messageLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 16, weight: .regular)
        label.numberOfLines = 0
        label.textAlignment = .center
        return label
    }()
    private let borderLayer = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        borderLayer.fillColor = UIColor.clear.cgColor
        borderLayer.strokeColor = AppTheme.secondaryText.withAlphaComponent(0.42).cgColor
        borderLayer.lineWidth = 1
        borderLayer.lineDashPattern = [4, 3]
        layer.addSublayer(borderLayer)

        addSubview(messageLabel)
        messageLabel.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(20)
        }
        snp.makeConstraints { make in
            make.height.greaterThanOrEqualTo(78)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        borderLayer.path = UIBezierPath(roundedRect: bounds, cornerRadius: 22).cgPath
    }

    func update(message: String?) {
        messageLabel.text = message
        isHidden = message == nil
    }
}
