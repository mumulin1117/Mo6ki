import UIKit
import SnapKit

final class GradientButton: UIButton {
    enum IconPlacement {
        case leading
        case trailing
    }

    private let gradientLayer = CAGradientLayer()
    private let contentStack = UIStackView()
    private let iconView = UIImageView()
    private let buttonLabel = UILabel()

    init(
        title: String,
        icon: UIImage? = nil,
        iconPlacement: IconPlacement = .leading
    ) {
        super.init(frame: .zero)
        gradientLayer.colors = [AppTheme.gradientStart.cgColor, AppTheme.gradientEnd.cgColor]
        gradientLayer.startPoint = CGPoint(x: 0, y: 0.5)
        gradientLayer.endPoint = CGPoint(x: 1, y: 0.5)
        layer.insertSublayer(gradientLayer, at: 0)
        clipsToBounds = true

        buttonLabel.text = title
        buttonLabel.textColor = .white
        buttonLabel.font = AppTheme.roundedFont(size: 18, weight: .bold)
        iconView.image = icon
        iconView.contentMode = .scaleAspectFit
        iconView.tintColor = .white
        iconView.isHidden = icon == nil

        contentStack.axis = .horizontal
        contentStack.alignment = .center
        contentStack.spacing = 14
        contentStack.isUserInteractionEnabled = false
        switch iconPlacement {
        case .leading:
            contentStack.addArrangedSubview(iconView)
            contentStack.addArrangedSubview(buttonLabel)
        case .trailing:
            contentStack.addArrangedSubview(buttonLabel)
            contentStack.addArrangedSubview(iconView)
        }
        addSubview(contentStack)
        contentStack.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.top.bottom.equalToSuperview().inset(13)
            make.leading.greaterThanOrEqualToSuperview().inset(20)
            make.trailing.lessThanOrEqualToSuperview().inset(20)
        }
        iconView.snp.makeConstraints { $0.width.height.equalTo(24) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradientLayer.frame = bounds
        layer.cornerRadius = bounds.height / 2
    }

    override var isEnabled: Bool {
        didSet { alpha = isEnabled ? 1 : 0.48 }
    }

    func updateAvailableAppearance(_ isAvailable: Bool) {
        alpha = isAvailable ? 1 : 0.48
        accessibilityValue = isAvailable ? nil : "Falta información obligatoria"
    }

    func update(title: String, icon: UIImage? = nil) {
        buttonLabel.text = title
        iconView.image = icon
        iconView.isHidden = icon == nil
        accessibilityLabel = title
    }
}
