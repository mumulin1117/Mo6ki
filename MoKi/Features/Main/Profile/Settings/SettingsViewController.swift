import RxCocoa
import RxSwift
import SnapKit
import UIKit

protocol SettingsCoordinating: AnyObject {
    func handleSettingsRoute(_ route: SettingsRoute)
}

final class SettingsViewController: BaseViewController<SettingsViewModel> {
    private let actionRelay = PublishRelay<SettingsViewModel.Action>()
    private weak var coordinator: SettingsCoordinating?
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let titleLabel = SettingsViewController.makeLabel(
        "Ponte\ncómodo.", size: 38, weight: .bold, color: .white
    )
    private let blockedRow = SettingsMenuRow(
        assetName: "user_action_block", placeholderColor: nil,
        title: "Personas bloqueadas", subtitle: "0 bloqueadas"
    )
    private let privacyRow = SettingsMenuRow(
        assetName: "plan_help", placeholderColor: nil, title: "Privacidad"
    )
    private let termsRow = SettingsMenuRow(
        assetName: "plan_help", placeholderColor: nil, title: "Términos"
    )
    private let communityRow = SettingsMenuRow(
        assetName: "plan_help", placeholderColor: nil,
        title: "Normas de la comunidad"
    )
    private let supportRow = SettingsMenuRow(
        assetName: "email_icon", placeholderColor: nil, title: "Notas de ayuda"
    )
    private let signOutRow = SettingsMenuRow(
        assetName: "settings_sign_out", placeholderColor: nil, title: "Cerrar sesión"
    )
    private let deleteRow = SettingsMenuRow(
        assetName: "settings_delete_account", placeholderColor: nil,
        title: "Eliminar cuenta", titleColor: AppTheme.accent
    )

    init(viewModel: SettingsViewModel, coordinator: SettingsCoordinating) {
        self.coordinator = coordinator
        super.init(viewModel: viewModel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }

    override func configureAppearance() {
        view.backgroundColor = AppTheme.background
        navigationItem.title = "Configuración"
        navigationItem.largeTitleDisplayMode = .never
    }

    override func buildViewHierarchy() {
        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 0
        view.addSubview(scrollView)
        scrollView.addSubview(contentStack)

        let history = makeInformationSection(
            title: "Historial privado de cenas", subtitle: "Solo tú ves tu historial completo"
        )
        contentStack.addArrangedSubview(titleLabel)
        contentStack.setCustomSpacing(36, after: titleLabel)
        contentStack.addArrangedSubview(history)
        contentStack.addArrangedSubview(Self.makeDivider())
        [blockedRow, privacyRow, termsRow, communityRow, supportRow, signOutRow, deleteRow]
            .enumerated().forEach { index, row in
                contentStack.addArrangedSubview(row)
                if index < 6 { contentStack.addArrangedSubview(Self.makeDivider()) }
            }
        contentStack.addArrangedSubview(Self.makeDivider())
        contentStack.addArrangedSubview(makeFooter())

        bind(blockedRow, action: .blockedPeople)
        bind(privacyRow, action: .privacy)
        bind(termsRow, action: .terms)
        bind(communityRow, action: .communityGuidelines)
        bind(supportRow, action: .contactSupport)
        bind(signOutRow, action: .signOut)
        bind(deleteRow, action: .deleteAccount)
    }

    override func makeConstraints() {
        scrollView.snp.makeConstraints { $0.edges.equalTo(view.safeAreaLayoutGuide) }
        contentStack.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide).inset(
                UIEdgeInsets(top: 34, left: 24, bottom: 28, right: 24)
            )
            make.width.equalTo(scrollView.frameLayoutGuide).inset(24)
        }
    }

    override func bindViewModel() {
        let output = viewModel.transform(input: .init(actionTapped: actionRelay.asObservable()))
        output.blockedCountText
            .drive(with: self) { owner, value in owner.blockedRow.updateSubtitle(value) }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in owner.coordinator?.handleSettingsRoute(route) }
            .disposed(by: disposeBag)
    }

    private func bind(_ row: UIControl, action: SettingsViewModel.Action) {
        row.rx.controlEvent(.touchUpInside).map { action }.bind(to: actionRelay).disposed(by: disposeBag)
    }

    private func makeInformationSection(title: String, subtitle: String) -> UIView {
        let stack = UIStackView(arrangedSubviews: [
            Self.makeLabel(title, size: 17, weight: .bold, color: .white),
            Self.makeLabel(subtitle, size: 15, weight: .regular, color: AppTheme.secondaryText)
        ])
        stack.axis = .vertical
        stack.spacing = 8
        stack.isLayoutMarginsRelativeArrangement = true
        stack.layoutMargins = UIEdgeInsets(top: 20, left: 0, bottom: 20, right: 0)
        return stack
    }

    private func makeFooter() -> UIView {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let label = Self.makeLabel(
            "Mo6ki v\(version)\nTu cuenta y actividad están conectadas a los servicios de Mo6ki.",
            size: 14, weight: .regular, color: AppTheme.secondaryText
        )
        label.setLineSpacing(6)
        let container = UIView()
        container.addSubview(label)
        label.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(14)
            make.leading.trailing.equalToSuperview()
            make.bottom.equalToSuperview()
        }
        return container
    }

    private static func makeLabel(
        _ text: String, size: CGFloat, weight: UIFont.Weight, color: UIColor
    ) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = color
        label.font = AppTheme.roundedFont(size: size, weight: weight)
        label.numberOfLines = 0
        return label
    }

    static func makeDivider() -> UIView {
        let view = UIView()
        view.backgroundColor = UIColor.white.withAlphaComponent(0.13)
        view.snp.makeConstraints { $0.height.equalTo(1 / UIScreen.main.scale) }
        return view
    }
}

final class SettingsMenuRow: UIControl {
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let disclosureView = UIImageView(
        image: UIImage(named: "profile_disclosure")?.withRenderingMode(.alwaysOriginal)
    )

    init(
        assetName: String?,
        placeholderColor: UIColor?,
        title: String,
        subtitle: String? = nil,
        titleColor: UIColor = .white
    ) {
        super.init(frame: .zero)
        titleLabel.text = title
        titleLabel.textColor = titleColor
        titleLabel.font = AppTheme.roundedFont(size: 18, weight: .regular)
        titleLabel.numberOfLines = 0
        subtitleLabel.textColor = AppTheme.secondaryText
        subtitleLabel.font = AppTheme.roundedFont(size: 14, weight: .regular)
        subtitleLabel.numberOfLines = 0
        disclosureView.contentMode = .scaleAspectFit
        iconView.contentMode = .scaleAspectFit
        if let assetName, let image = UIImage(named: assetName) {
            iconView.image = image.withRenderingMode(.alwaysOriginal)
        } else {
            iconView.backgroundColor = placeholderColor ?? AppTheme.fieldBackground
            iconView.layer.cornerRadius = 6
        }
        updateSubtitle(subtitle)
        buildHierarchy()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }

    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.55 : 1 } }

    func updateSubtitle(_ text: String?) {
        subtitleLabel.text = text
        subtitleLabel.isHidden = text?.isEmpty != false
    }

    private func buildHierarchy() {
        let labels = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        labels.axis = .vertical
        labels.spacing = 4
        [iconView, labels, disclosureView].forEach {
            $0.isUserInteractionEnabled = false
            addSubview($0)
        }
        iconView.snp.makeConstraints { make in
            make.leading.equalToSuperview().offset(2)
            make.centerY.equalToSuperview()
            make.width.height.equalTo(28)
        }
        labels.snp.makeConstraints { make in
            make.leading.equalTo(iconView.snp.trailing).offset(16)
            make.top.greaterThanOrEqualToSuperview().offset(18)
            make.bottom.lessThanOrEqualToSuperview().inset(18)
            make.centerY.equalToSuperview()
        }
        disclosureView.snp.makeConstraints { make in
            make.leading.greaterThanOrEqualTo(labels.snp.trailing).offset(12)
            make.trailing.equalToSuperview().inset(5)
            make.centerY.equalToSuperview()
            make.width.equalTo(10)
            make.height.equalTo(18)
        }
        snp.makeConstraints { $0.height.greaterThanOrEqualTo(72) }
    }
}
