import UIKit
import SnapKit

final class FormTextView: UITextView {
    private let placeholderLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.secondaryText.withAlphaComponent(0.72)
        label.font = AppTheme.roundedFont(size: 16, weight: .regular)
        label.numberOfLines = 0
        return label
    }()

    init(placeholder: String) {
        super.init(frame: .zero, textContainer: nil)
        placeholderLabel.text = placeholder
        backgroundColor = AppTheme.fieldBackground
        textColor = AppTheme.primaryText
        tintColor = AppTheme.accent
        font = AppTheme.roundedFont(size: 16, weight: .regular)
        layer.borderWidth = 1
        layer.borderColor = AppTheme.fieldBorder.cgColor
        layer.cornerRadius = 14
        textContainerInset = UIEdgeInsets(top: 14, left: 12, bottom: 14, right: 12)
        textContainer.lineFragmentPadding = 0
        addSubview(placeholderLabel)
        placeholderLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(14)
            make.leading.trailing.equalToSuperview().inset(12)
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(textDidChange),
            name: UITextView.textDidChangeNotification,
            object: self
        )
        textDidChange()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    func updateText(_ text: String) {
        self.text = text
        textDidChange()
    }

    @objc private func textDidChange() {
        placeholderLabel.isHidden = !text.isEmpty
    }
}
