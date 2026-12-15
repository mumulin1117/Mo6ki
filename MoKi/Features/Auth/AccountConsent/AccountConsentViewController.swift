import UIKit
import SnapKit
import RxCocoa
import RxSwift

final class AccountConsentViewController: BaseAuthViewController<AccountConsentViewModel> {
    private weak var coordinator: AuthCoordinating?
    private let documentTapped = PublishRelay<SettingsDocument>()

    private let contentStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        return stack
    }()

    private let eyebrowLabel: UILabel = {
        let label = UILabel()
        label.text = "UN LUGAR PARA TI"
        label.textColor = .white
        label.font = AppTheme.roundedFont(size: 14, weight: .semibold)
        label.setContentCompressionResistancePriority(.required, for: .vertical)
        return label
    }()

    private let consentSymbolView: UIImageView = {
        let imageView = UIImageView(image: UIImage(named: "account_consent_symbol"))
        imageView.contentMode = .scaleAspectFit
        return imageView
    }()

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.text = "Una bienvenida cálida\nempieza con respeto."
        label.textColor = .white
        label.font = AppTheme.roundedFont(size: 32, weight: .bold)
        label.numberOfLines = 0
        return label
    }()

    private let bodyLabel: UILabel = {
        let label = UILabel()
        label.text = "Sé amable. Respeta los límites.\nCumple con tus compañeros de mesa."
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 17, weight: .regular)
        label.numberOfLines = 0
        label.setLineSpacing(8)
        return label
    }()

    private let documentsCard: UIView = {
        let view = UIView()
        view.backgroundColor = AppTheme.fieldBackground
        view.layer.borderWidth = 1
        view.layer.borderColor = AppTheme.fieldBorder.cgColor
        view.layer.cornerRadius = 18
        view.layer.masksToBounds = true
        return view
    }()

    private let documentsStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        return stack
    }()

    private let termsRow = DocumentRowControl(title: "Términos")
    private let privacyRow = DocumentRowControl(title: "Política de privacidad")
    private let communityRow = DocumentRowControl(
        title: "Normas de la comunidad",
        showsSeparator: false
    )

    private let agreementButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(
            UIImage(named: "welcome_checkbox")?.withRenderingMode(.alwaysOriginal),
            for: .normal
        )
        button.imageView?.contentMode = .scaleAspectFit
        button.accessibilityLabel = "Confirmar edad y aceptar políticas"
        button.snp.makeConstraints { $0.width.height.equalTo(24) }
        return button
    }()

    private let agreementLabel: UILabel = {
        let label = UILabel()
        label.text = "Tengo 18 años o más y acepto los Términos, la Política de privacidad y las Normas de la comunidad."
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 15, weight: .regular)
        label.numberOfLines = 0
        return label
    }()

    private let agreementStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .top
        stack.spacing = 12
        return stack
    }()

    private let createAccountButton = GradientButton(
        title: "Crear cuenta",
        icon: UIImage(named: "right_arrow_icon"),
        iconPlacement: .trailing
    )

    private let footnoteLabel: UILabel = {
        let label = UILabel()
        label.text = "Tu cuenta se creará después de verificar tu correo."
        label.textColor = UIColor(red: 0.64, green: 0.62, blue: 0.66, alpha: 1)
        label.font = AppTheme.roundedFont(size: 13, weight: .regular)
        label.textAlignment = .center
        label.numberOfLines = 0
        return label
    }()

    init(viewModel: AccountConsentViewModel, coordinator: AuthCoordinating) {
        self.coordinator = coordinator
        super.init(viewModel: viewModel)
    }

    override func configureAppearance() {
        super.configureAppearance()
        navigationItem.title = ""
    }

    override func buildViewHierarchy() {
        super.buildViewHierarchy()

        contentView.addSubview(contentStack)
        contentStack.addArrangedSubview(eyebrowLabel)
        contentStack.addArrangedSubview(consentSymbolView)
        contentStack.addArrangedSubview(titleLabel)
        contentStack.addArrangedSubview(bodyLabel)
        contentStack.addArrangedSubview(documentsCard)
        contentStack.addArrangedSubview(agreementStack)
        contentStack.addArrangedSubview(createAccountButton)
        contentStack.addArrangedSubview(footnoteLabel)

        documentsCard.addSubview(documentsStack)
        [termsRow, privacyRow, communityRow].forEach(documentsStack.addArrangedSubview)
        agreementStack.addArrangedSubview(agreementButton)
        agreementStack.addArrangedSubview(agreementLabel)

        contentStack.setCustomSpacing(26, after: eyebrowLabel)
        contentStack.setCustomSpacing(24, after: consentSymbolView)
        contentStack.setCustomSpacing(18, after: titleLabel)
        contentStack.setCustomSpacing(20, after: bodyLabel)
        contentStack.setCustomSpacing(28, after: documentsCard)
        contentStack.setCustomSpacing(30, after: agreementStack)
        contentStack.setCustomSpacing(16, after: createAccountButton)
    }

    override func makeConstraints() {
        super.makeConstraints()

        contentStack.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(32)
            make.leading.trailing.equalToSuperview().inset(24)
            make.bottom.lessThanOrEqualToSuperview().inset(28)
        }
        consentSymbolView.snp.makeConstraints { make in
            make.width.height.equalTo(52)
        }
        documentsStack.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    override func bindViewModel() {
        super.bindViewModel()

        let output = viewModel.transform(input: .init(
            agreementTapped: agreementButton.rx.tap.asObservable(),
            documentTapped: documentTapped.asObservable(),
            createAccountTapped: createAccountButton.rx.tap.asObservable()
        ))

        termsRow.rx.controlEvent(.touchUpInside)
            .map { SettingsDocument.terms }
            .bind(to: documentTapped)
            .disposed(by: disposeBag)
        privacyRow.rx.controlEvent(.touchUpInside)
            .map { SettingsDocument.privacy }
            .bind(to: documentTapped)
            .disposed(by: disposeBag)
        communityRow.rx.controlEvent(.touchUpInside)
            .map { SettingsDocument.communityGuidelines }
            .bind(to: documentTapped)
            .disposed(by: disposeBag)

        output.isAgreed
            .drive(with: self) { owner, agreed in
                let imageName = agreed ? "welcome_checkbox_selected" : "welcome_checkbox"
                owner.agreementButton.setImage(
                    UIImage(named: imageName)?.withRenderingMode(.alwaysOriginal),
                    for: .normal
                )
                owner.agreementButton.accessibilityValue = agreed ? "Seleccionada" : "No seleccionada"
                owner.createAccountButton.isEnabled = agreed
            }
            .disposed(by: disposeBag)

        output.route
            .emit(with: self) { owner, route in
                switch route {
                case .emailEntry:
                    owner.coordinator?.showEmailEntry()
                case let .document(document):
                    owner.coordinator?.showDocument(document)
                }
            }
            .disposed(by: disposeBag)
    }
}

private final class DocumentRowControl: UIControl {
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.textColor = .white
        label.font = AppTheme.roundedFont(size: 17, weight: .regular)
        return label
    }()

    private let arrowView: UIImageView = {
        let imageView = UIImageView(
            image: UIImage(named: "right_arrow_icon")?.withRenderingMode(.alwaysTemplate)
        )
        imageView.tintColor = AppTheme.secondaryText
        imageView.contentMode = .scaleAspectFit
        return imageView
    }()

    private let contentStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 12
        stack.isUserInteractionEnabled = false
        return stack
    }()

    private let separatorView: UIView = {
        let view = UIView()
        view.backgroundColor = AppTheme.fieldBorder.withAlphaComponent(0.7)
        return view
    }()

    init(title: String, showsSeparator: Bool = true) {
        super.init(frame: .zero)
        titleLabel.text = title
        separatorView.isHidden = !showsSeparator
        accessibilityLabel = title
        accessibilityTraits = .button

        addSubview(contentStack)
        addSubview(separatorView)
        contentStack.addArrangedSubview(titleLabel)
        contentStack.addArrangedSubview(arrowView)

        contentStack.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview().inset(18)
            make.leading.trailing.equalToSuperview().inset(18)
        }
        arrowView.snp.makeConstraints { make in
            make.width.height.equalTo(24)
        }
        separatorView.snp.makeConstraints { make in
            make.leading.trailing.bottom.equalToSuperview()
            make.height.equalTo(1)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.6 : 1 }
    }
}
