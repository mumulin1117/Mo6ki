import UIKit
import SnapKit

final class NoticeCardView: UIView {
    private let iconView: UIImageView = {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        return view
    }()
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.font = AppTheme.roundedFont(size: 15, weight: .semibold)
        label.textColor = AppTheme.primaryText
        label.numberOfLines = 0
        return label
    }()
    private let bodyLabel: UILabel = {
        let label = UILabel()
        label.font = AppTheme.roundedFont(size: 14, weight: .regular)
        label.textColor = AppTheme.secondaryText
        label.numberOfLines = 0
        return label
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = AppTheme.fieldBackground
        layer.cornerRadius = 18
        let textStack = UIStackView(arrangedSubviews: [titleLabel, bodyLabel])
        textStack.axis = .vertical
        textStack.spacing = 8
        let stack = UIStackView(arrangedSubviews: [iconView, textStack])
        stack.axis = .horizontal
        stack.alignment = .top
        stack.spacing = 14
        addSubview(stack)
        stack.snp.makeConstraints { $0.edges.equalToSuperview().inset(18) }
        iconView.snp.makeConstraints { $0.width.height.equalTo(24) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    func update(image: UIImage?, title: String, body: String) {
        iconView.image = image?.withRenderingMode(.alwaysOriginal)
        titleLabel.text = title
        bodyLabel.text = body
    }
}
