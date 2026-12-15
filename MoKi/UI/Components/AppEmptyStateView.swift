import UIKit
import SnapKit

enum AppEmptyStateKind: Equatable {
    case discoverPlans
    case filteredDiscoverPlans
    case myPlans
    case chats
    case filteredChats

    fileprivate var title: String {
        switch self {
        case .discoverPlans:
            return "Tu próxima velada empieza aquí."
        case .filteredDiscoverPlans:
            return "Aún no hay mesas que coincidan."
        case .myPlans:
            return "Aún no hay cenas."
        case .chats:
            return "Empieza con un hola."
        case .filteredChats:
            return "No se encontraron conversaciones."
        }
    }

    fileprivate var content: String {
        switch self {
        case .discoverPlans:
            return "Explora una mesa y conoce a alguien nuevo."
        case .filteredDiscoverPlans:
            return "Prueba quitar un filtro para ver más mesas."
        case .myPlans:
            return "Los planes a los que te unas u organices aparecerán aquí."
        case .chats:
            return "Elige una amistad para iniciar tu primera\nconversación."
        case .filteredChats:
            return "Prueba con otro nombre."
        }
    }

    fileprivate var icon: UIImage? {
        switch self {
        case .discoverPlans:
            return UIImage(named: "profile_calendar")?.withRenderingMode(.alwaysOriginal)
        case .filteredDiscoverPlans:
            return UIImage(named: "discover_filter_active")?.withRenderingMode(.alwaysOriginal)
        case .myPlans:
            return UIImage(named: "discover_calendar")?.withRenderingMode(.alwaysOriginal)
        case .chats, .filteredChats:
            return UIImage(named: "chat_empty")?.withRenderingMode(.alwaysOriginal)
        }
    }

    fileprivate var actionTitle: String? {
        switch self {
        case .discoverPlans:
            return "Crear una cena"
        case .filteredDiscoverPlans:
            return "Borrar filtros"
        case .myPlans:
            return nil
        case .chats:
            return "Nuevo mensaje"
        case .filteredChats:
            return nil
        }
    }

    fileprivate var usesSecondaryAction: Bool {
        self == .filteredDiscoverPlans
    }

    fileprivate var iconSize: CGFloat {
        switch self {
        case .filteredDiscoverPlans, .chats, .filteredChats:
            return 44
        default:
            return 52
        }
    }
}

final class AppEmptyStateView: UIView {
    private let onAction: (() -> Void)?

    init(kind: AppEmptyStateKind, onAction: (() -> Void)? = nil) {
        self.onAction = onAction
        super.init(frame: .zero)

        let iconView = UIImageView(image: kind.icon)
        iconView.contentMode = .scaleAspectFit

        let titleLabel = UILabel()
        titleLabel.text = kind.title
        titleLabel.textColor = AppTheme.primaryText
        titleLabel.font = AppTheme.roundedFont(size: 28, weight: .bold)
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0

        let contentLabel = UILabel()
        contentLabel.text = kind.content
        contentLabel.textColor = AppTheme.secondaryText
        contentLabel.font = AppTheme.roundedFont(size: 17, weight: .regular)
        contentLabel.textAlignment = .center
        contentLabel.numberOfLines = 0

        let actionButton: UIButton
        if kind.usesSecondaryAction {
            let button = UIButton(type: .custom)
            button.setTitle(kind.actionTitle, for: .normal)
            button.setTitleColor(AppTheme.primaryText, for: .normal)
            button.titleLabel?.font = AppTheme.roundedFont(size: 18, weight: .medium)
            button.backgroundColor = AppTheme.fieldBackground
            button.layer.cornerRadius = 28
            button.layer.borderWidth = 1
            button.layer.borderColor = AppTheme.fieldBorder.cgColor
            actionButton = button
        } else {
            actionButton = GradientButton(
                title: kind.actionTitle ?? "",
                icon: UIImage(named: "right_arrow_icon")?.withRenderingMode(.alwaysOriginal),
                iconPlacement: .trailing
            )
        }
        actionButton.isHidden = kind.actionTitle == nil
        actionButton.isEnabled = kind.actionTitle != nil && onAction != nil
        actionButton.addTarget(self, action: #selector(didTapAction), for: .touchUpInside)

        let stack = UIStackView(
            arrangedSubviews: [iconView, titleLabel, contentLabel, actionButton]
        )
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 18
        stack.setCustomSpacing(32, after: iconView)
        stack.setCustomSpacing(30, after: contentLabel)
        addSubview(stack)

        stack.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        iconView.snp.makeConstraints { make in
            make.width.height.equalTo(kind.iconSize)
        }
        titleLabel.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
        }
        contentLabel.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
        }
        actionButton.snp.makeConstraints { make in
            if kind.usesSecondaryAction {
                make.width.greaterThanOrEqualTo(180)
                make.height.equalTo(56)
            } else {
                make.leading.trailing.equalToSuperview()
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    @objc private func didTapAction() {
        onAction?()
    }
}
