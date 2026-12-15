import UIKit
import SnapKit

final class AppSearchTextField: UITextField {
    private enum Layout {
        static let textLeadingInset: CGFloat = 60
        static let textTrailingInset: CGFloat = 20
        static let editingTrailingInset: CGFloat = 44
    }

    private let searchIconView: UIImageView = {
        let view = UIImageView(
            image: UIImage(named: "app_search")?.withRenderingMode(.alwaysOriginal)
        )
        view.contentMode = .scaleAspectFit
        view.isUserInteractionEnabled = false
        return view
    }()
    private let clearTextButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(
            UIImage(named: "close_circle_icon")?.withRenderingMode(.alwaysOriginal),
            for: .normal
        )
        button.accessibilityLabel = "Borrar búsqueda"
        button.isHidden = true
        return button
    }()

    init(placeholder: String, accessibilityLabel: String) {
        super.init(frame: .zero)

        backgroundColor = AppTheme.fieldBackground
        textColor = AppTheme.primaryText
        tintColor = AppTheme.accent
        font = AppTheme.roundedFont(size: 17, weight: .regular)
        attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [
                .foregroundColor: AppTheme.primaryText.withAlphaComponent(0.72),
                .font: AppTheme.roundedFont(size: 17, weight: .regular)
            ]
        )
        clearButtonMode = .never
        returnKeyType = .search
        self.accessibilityLabel = accessibilityLabel
        accessibilityHint = "Ingresa un nombre y revisa los resultados coincidentes"
        layer.cornerRadius = 28
        clipsToBounds = true

        addSubview(searchIconView)
        searchIconView.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(20)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(24)
        }
        addSubview(clearTextButton)
        clearTextButton.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview()
            make.trailing.equalToSuperview().inset(4)
            make.width.equalTo(44)
        }
        clearTextButton.addTarget(
            self,
            action: #selector(clearSearchText),
            for: .touchUpInside
        )
        addTarget(self, action: #selector(updateClearButton), for: .editingChanged)
        addTarget(self, action: #selector(updateClearButton), for: .editingDidBegin)
        addTarget(self, action: #selector(updateClearButton), for: .editingDidEnd)

        snp.makeConstraints { make in
            make.height.equalTo(56)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func textRect(forBounds bounds: CGRect) -> CGRect {
        bounds.inset(
            by: UIEdgeInsets(
                top: 0,
                left: Layout.textLeadingInset,
                bottom: 0,
                right: Layout.textTrailingInset
            )
        )
    }

    override func editingRect(forBounds bounds: CGRect) -> CGRect {
        bounds.inset(
            by: UIEdgeInsets(
                top: 0,
                left: Layout.textLeadingInset,
                bottom: 0,
                right: Layout.editingTrailingInset
            )
        )
    }

    override func placeholderRect(forBounds bounds: CGRect) -> CGRect {
        textRect(forBounds: bounds)
    }

    @objc private func clearSearchText() {
        text = ""
        sendActions(for: .editingChanged)
        updateClearButton()
    }

    @objc private func updateClearButton() {
        clearTextButton.isHidden = !isEditing || (text ?? "").isEmpty
    }
}
