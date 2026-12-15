import UIKit

final class FormTextField: UITextField {
    private enum Layout {
        static let horizontalInset: CGFloat = 16
        static let verticalInset: CGFloat = 17
    }

    init(
        placeholder: String,
        keyboardType: UIKeyboardType = .default
    ) {
        super.init(frame: .zero)
        self.keyboardType = keyboardType
        textColor = AppTheme.primaryText
        tintColor = AppTheme.accent
        font = AppTheme.roundedFont(size: 18, weight: .medium)
        backgroundColor = AppTheme.fieldBackground
        layer.borderColor = AppTheme.fieldBorder.cgColor
        layer.borderWidth = 1
        layer.cornerRadius = 14
        autocorrectionType = .no
        autocapitalizationType = .none
        clearButtonMode = .whileEditing
        attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [
                .foregroundColor: AppTheme.secondaryText.withAlphaComponent(0.72),
                .font: AppTheme.roundedFont(size: 18, weight: .regular)
            ]
        )
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: CGSize {
        let baseSize = super.intrinsicContentSize
        let contentHeight = ceil((font?.lineHeight ?? baseSize.height) + Layout.verticalInset * 2)
        let contentWidth = baseSize.width == UIView.noIntrinsicMetric
            ? UIView.noIntrinsicMetric
            : baseSize.width + Layout.horizontalInset * 2
        return CGSize(width: contentWidth, height: contentHeight)
    }

    override func textRect(forBounds bounds: CGRect) -> CGRect {
        bounds.insetBy(dx: Layout.horizontalInset, dy: Layout.verticalInset)
    }

    override func editingRect(forBounds bounds: CGRect) -> CGRect {
        bounds.insetBy(dx: Layout.horizontalInset, dy: Layout.verticalInset)
    }

    override func placeholderRect(forBounds bounds: CGRect) -> CGRect {
        bounds.insetBy(dx: Layout.horizontalInset, dy: Layout.verticalInset)
    }
}
