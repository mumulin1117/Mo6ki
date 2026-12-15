import RxCocoa
import RxSwift
import SnapKit
import UIKit

final class SavedRequestsViewController: BaseViewController<SavedRequestsViewModel> {
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let cardsStack = UIStackView()
    private let emptyView = SavedRequestsEmptyView()
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_MX")
        formatter.dateFormat = "dd/MM/yyyy HH:mm:ss"
        return formatter
    }()

    override func configureAppearance() {
        view.backgroundColor = AppTheme.background
        navigationItem.title = "Notas guardadas"
    }

    override func buildViewHierarchy() {
        contentStack.axis = .vertical
        contentStack.spacing = 0
        cardsStack.axis = .vertical
        cardsStack.spacing = 16
        view.addSubview(scrollView)
        scrollView.addSubview(contentStack)
        let title = makeLabel("Tus notas\nguardadas.", size: 38, weight: .bold, color: .white)
        let subtitle = makeLabel(
            "Estas notas privadas permanecen en este dispositivo y no se envían a soporte ni a moderación.",
            size: 16, weight: .regular, color: AppTheme.secondaryText
        )
        subtitle.setLineSpacing(7)
        contentStack.addArrangedSubview(title)
        contentStack.setCustomSpacing(22, after: title)
        contentStack.addArrangedSubview(subtitle)
        contentStack.setCustomSpacing(24, after: subtitle)
        contentStack.addArrangedSubview(cardsStack)
        contentStack.addArrangedSubview(emptyView)
    }

    override func makeConstraints() {
        scrollView.snp.makeConstraints { $0.edges.equalTo(view.safeAreaLayoutGuide) }
        contentStack.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide).inset(
                UIEdgeInsets(top: 34, left: 24, bottom: 30, right: 24)
            )
            make.width.equalTo(scrollView.frameLayoutGuide).inset(24)
        }
    }

    override func bindViewModel() {
        viewModel.transform(input: .init()).requests
            .drive(with: self) { owner, requests in owner.render(requests) }
            .disposed(by: disposeBag)
    }

    private func render(_ requests: [SavedRequest]) {
        cardsStack.arrangedSubviews.forEach { view in
            cardsStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        requests.forEach { cardsStack.addArrangedSubview(SavedRequestCard(request: $0)) }
        cardsStack.isHidden = requests.isEmpty
        emptyView.isHidden = !requests.isEmpty
    }

    private func makeLabel(
        _ text: String, size: CGFloat, weight: UIFont.Weight, color: UIColor
    ) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = color
        label.font = AppTheme.roundedFont(size: size, weight: weight)
        label.numberOfLines = 0
        return label
    }

    private final class SavedRequestCard: UIView {
        init(request: SavedRequest) {
            super.init(frame: .zero)
            backgroundColor = AppTheme.fieldBackground
            layer.cornerRadius = 26
            let badge = UILabel()
            badge.text = "En este dispositivo"
            badge.textColor = AppTheme.accent
            badge.font = AppTheme.roundedFont(size: 14, weight: .regular)
            badge.layer.borderWidth = 1
            badge.layer.borderColor = AppTheme.accent.withAlphaComponent(0.42).cgColor
            badge.layer.cornerRadius = 18
            badge.textAlignment = .center
            let title = SavedRequestsViewController.makeStaticLabel(
                request.kind.displayTitle, size: 19, weight: .bold, color: .white
            )
            let date = SavedRequestsViewController.makeStaticLabel(
                SavedRequestsViewController.dateFormatter.string(from: request.createdAt),
                size: 15, weight: .regular, color: AppTheme.secondaryText
            )
            let message = SavedRequestsViewController.makeStaticLabel(
                request.message, size: 16, weight: .regular, color: AppTheme.secondaryText
            )
            let stack = UIStackView(arrangedSubviews: [badge, title, date, message])
            stack.axis = .vertical
            stack.alignment = .leading
            stack.spacing = 14
            stack.setCustomSpacing(28, after: badge)
            addSubview(stack)
            stack.snp.makeConstraints { $0.edges.equalToSuperview().inset(26) }
            badge.snp.makeConstraints { make in
                make.height.equalTo(36)
                make.width.greaterThanOrEqualTo(126)
            }
        }
        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }
    }

    private static func makeStaticLabel(
        _ text: String, size: CGFloat, weight: UIFont.Weight, color: UIColor
    ) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = color
        label.font = AppTheme.roundedFont(size: size, weight: weight)
        label.numberOfLines = 0
        return label
    }
}

private final class SavedRequestsEmptyView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        let icon = UIImageView(image: UIImage(named: "email_icon")?.withRenderingMode(.alwaysTemplate))
        icon.tintColor = AppTheme.accent
        icon.contentMode = .scaleAspectFit
        let title = UILabel()
        title.text = "No hay solicitudes guardadas."
        title.textColor = .white
        title.font = AppTheme.roundedFont(size: 24, weight: .bold)
        let body = UILabel()
        body.text = "Las denuncias, solicitudes de ayuda y comentarios\nque guardes aparecerán aquí."
        body.textColor = AppTheme.secondaryText.withAlphaComponent(0.35)
        body.font = AppTheme.roundedFont(size: 17, weight: .regular)
        body.textAlignment = .center
        body.numberOfLines = 0
        let stack = UIStackView(arrangedSubviews: [icon, title, body])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 18
        addSubview(stack)
        stack.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(76)
            make.leading.trailing.bottom.equalToSuperview()
        }
        icon.snp.makeConstraints { $0.width.height.equalTo(46) }
    }
    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }
}
