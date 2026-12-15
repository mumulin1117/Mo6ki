import UIKit
import SnapKit
import RxCocoa
import RxSwift

final class ProfileBasicsViewController: BaseAuthViewController<ProfileBasicsViewModel> {
    private weak var coordinator: AuthCoordinating?
    private let birthDateSelected = PublishRelay<Date>()
    private let interestTagsView: InterestTagCollectionView

    private let eyebrowLabel: UILabel = {
        let label = UILabel()
        label.attributedText = NSAttributedString(
            string: "UN LUGAR PARA TI",
            attributes: [
                .kern: 2.3,
                .foregroundColor: UIColor.white,
                .font: AppTheme.roundedFont(size: 14, weight: .bold)
            ]
        )
        return label
    }()

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.text = "Un poco\nsobre ti."
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 36, weight: .bold)
        label.numberOfLines = 2
        return label
    }()

    private let subtitleLabel: UILabel = {
        let label = UILabel()
        label.text = "Tu nombre ayuda a que tus compañeros de mesa te encuentren.\nTu fecha de nacimiento se mantiene privada."
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 17, weight: .regular)
        label.numberOfLines = 0
        label.setLineSpacing(9)
        return label
    }()

    private let nameLabel = ProfileBasicsViewController.makeFieldLabel("Nombre para mostrar")
    private let nameErrorView = InlineValidationView()

    private let nameField: FormTextField = {
        let field = FormTextField(placeholder: "Ingresa tu nombre para mostrar")
        field.textContentType = .name
        field.autocapitalizationType = .words
        field.returnKeyType = .done
        field.accessibilityLabel = "Nombre para mostrar"
        return field
    }()

    private let birthDateLabel = ProfileBasicsViewController.makeFieldLabel("Fecha de nacimiento")
    private let birthDateField = BirthDateFieldView()
    private let birthDateErrorView = InlineValidationView()

    private let interestsTitleLabel: UILabel = {
        let label = UILabel()
        label.text = "Intereses"
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 18, weight: .bold)
        return label
    }()

    private let interestCountLabel: UILabel = {
        let label = UILabel()
        label.text = "0/5"
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 16, weight: .regular)
        return label
    }()

    private let interestCaptionLabel: UILabel = {
        let label = UILabel()
        label.text = "Elige hasta 5. Aparecerán en tu perfil."
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 14, weight: .regular)
        label.numberOfLines = 0
        return label
    }()

    private let footnoteLabel: UILabel = {
        let label = UILabel()
        label.text = "Debes tener 18 años o más. Ingresa datos reales de tu cuenta."
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 14, weight: .regular)
        label.numberOfLines = 0
        label.setLineSpacing(7)
        return label
    }()

    private let continueButton = GradientButton(
        title: "Continuar",
        icon: UIImage(named: "right_arrow_icon"),
        iconPlacement: .trailing
    )

    init(
        viewModel: ProfileBasicsViewModel,
        imageLoader: RemoteImageLoading,
        coordinator: AuthCoordinating
    ) {
        interestTagsView = InterestTagCollectionView(imageLoader: imageLoader)
        self.coordinator = coordinator
        super.init(viewModel: viewModel)
    }

    override func configureAppearance() {
        super.configureAppearance()
        navigationItem.title = ""
    }

    override func buildViewHierarchy() {
        super.buildViewHierarchy()

        let interestHeader = UIStackView(arrangedSubviews: [interestsTitleLabel, interestCountLabel])
        interestHeader.axis = .horizontal
        interestHeader.alignment = .center
        interestHeader.distribution = .equalSpacing

        let nameSection = makeFieldSection(
            label: nameLabel,
            field: nameField,
            errorView: nameErrorView
        )
        let birthDateSection = makeFieldSection(
            label: birthDateLabel,
            field: birthDateField,
            errorView: birthDateErrorView
        )

        let contentStack = UIStackView(arrangedSubviews: [
            eyebrowLabel,
            titleLabel,
            subtitleLabel,
            nameSection,
            birthDateSection,
            interestHeader,
            interestCaptionLabel,
            interestTagsView,
            footnoteLabel,
            continueButton
        ])
        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 0
        contentStack.setCustomSpacing(22, after: eyebrowLabel)
        contentStack.setCustomSpacing(20, after: titleLabel)
        contentStack.setCustomSpacing(28, after: subtitleLabel)
        contentStack.setCustomSpacing(26, after: nameSection)
        contentStack.setCustomSpacing(25, after: birthDateSection)
        contentStack.setCustomSpacing(12, after: interestHeader)
        contentStack.setCustomSpacing(18, after: interestCaptionLabel)
        contentStack.setCustomSpacing(30, after: interestTagsView)
        contentStack.setCustomSpacing(22, after: footnoteLabel)
        contentView.addSubview(contentStack)
        contentStack.snp.makeConstraints { make in
            make.top.equalTo(contentView.safeAreaLayoutGuide).offset(24)
            make.leading.trailing.equalToSuperview().inset(24)
            make.bottom.equalToSuperview().inset(28)
        }
    }

    override func bindViewModel() {
        super.bindViewModel()
        let output = viewModel.transform(input: .init(
            load: .just(()),
            name: nameField.rx.text.orEmpty.asObservable(),
            birthDateSelected: birthDateSelected.asObservable(),
            interestTapped: interestTagsView.tappedCode,
            continueTapped: continueButton.rx.tap.asObservable()
        ))

        output.birthDateText
            .drive(with: self) { owner, value in
                owner.birthDateField.update(dateText: value)
            }
            .disposed(by: disposeBag)
        output.selectionCount.drive(interestCountLabel.rx.text).disposed(by: disposeBag)
        Driver.combineLatest(output.interests, output.selectedCodes)
            .drive(with: self) { owner, value in
                let items = value.0.map {
                    InterestTagCollectionView.Item(
                        code: $0.code,
                        name: $0.name,
                        iconURL: $0.iconUrl
                    )
                }
                owner.interestTagsView.update(items: items, selectedCodes: value.1)
            }
            .disposed(by: disposeBag)
        output.canContinue
            .drive(with: continueButton) { button, isAvailable in
                button.updateAvailableAppearance(isAvailable)
            }
            .disposed(by: disposeBag)
        output.nameError
            .drive(with: nameErrorView) { view, message in view.update(message: message) }
            .disposed(by: disposeBag)
        output.birthDateError
            .drive(with: birthDateErrorView) { view, message in view.update(message: message) }
            .disposed(by: disposeBag)
        output.validationTarget
            .emit(with: self) { owner, target in
                switch target {
                case .name:
                    owner.scrollToValidationView(owner.nameField)
                    owner.nameField.becomeFirstResponder()
                case .birthDate:
                    owner.scrollToValidationView(owner.birthDateField)
                }
            }
            .disposed(by: disposeBag)

        birthDateField.tap
            .asObservable()
            .withLatestFrom(output.birthDate.asObservable())
            .subscribe(with: self, onNext: { owner, selectedDate in
                owner.coordinator?.showBirthDatePicker(selectedDate: selectedDate) { [weak owner] date in
                    guard let owner = owner else { return }
                    owner.birthDateSelected.accept(date)
                }
            })
            .disposed(by: disposeBag)

        output.errorMessage
            .emit(with: self) { owner, message in
                owner.showError(title: "No se pudo actualizar tu perfil", message: message)
            }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in
                switch route {
                case let .preferences(draft):
                    owner.coordinator?.showProfilePreferences(draft: draft)
                }
            }
            .disposed(by: disposeBag)
    }

    private static func makeFieldLabel(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 16, weight: .regular)
        return label
    }

    private func makeFieldSection(
        label: UILabel,
        field: UIView,
        errorView: InlineValidationView
    ) -> UIStackView {
        let stack = UIStackView(arrangedSubviews: [label, field, errorView])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 10
        stack.setCustomSpacing(8, after: field)
        return stack
    }

    private func scrollToValidationView(_ targetView: UIView) {
        view.layoutIfNeeded()
        var targetRect = targetView.convert(targetView.bounds, to: contentView)
        targetRect = targetRect.insetBy(dx: 0, dy: -24)
        scrollView.scrollRectToVisible(targetRect, animated: true)
    }
}

private final class BirthDateFieldView: UIView {
    private let button = UIButton(type: .system)

    private let dateLabel: UILabel = {
        let label = UILabel()
        label.text = "Selecciona tu fecha de nacimiento"
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 17, weight: .semibold)
        return label
    }()

    var tap: ControlEvent<Void> { button.rx.tap }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = AppTheme.fieldBackground
        layer.borderColor = AppTheme.fieldBorder.cgColor
        layer.borderWidth = 1
        layer.cornerRadius = 16

        let iconView = UIImageView(
            image: UIImage(named: "profile_calendar")?.withRenderingMode(.alwaysTemplate)
        )
        iconView.tintColor = AppTheme.accent
        iconView.contentMode = .scaleAspectFit

        let detailLabel = UILabel()
        detailLabel.text = "Privado · Debes tener 18 años o más"
        detailLabel.textColor = AppTheme.secondaryText
        detailLabel.font = AppTheme.roundedFont(size: 13, weight: .regular)

        let textStack = UIStackView(arrangedSubviews: [dateLabel, detailLabel])
        textStack.axis = .vertical
        textStack.spacing = 5

        let disclosureView = UIImageView(
            image: UIImage(named: "profile_disclosure")?.withRenderingMode(.alwaysTemplate)
        )
        disclosureView.tintColor = AppTheme.secondaryText
        disclosureView.contentMode = .scaleAspectFit

        let stack = UIStackView(arrangedSubviews: [iconView, textStack, disclosureView])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 14
        addSubview(stack)
        addSubview(button)
        stack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(
                UIEdgeInsets(top: 17, left: 18, bottom: 17, right: 16)
            )
        }
        iconView.snp.makeConstraints { make in
            make.width.height.equalTo(26)
        }
        disclosureView.snp.makeConstraints { make in
            make.width.height.equalTo(22)
        }
        button.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        button.accessibilityLabel = "Selecciona tu fecha de nacimiento"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    func update(dateText: String) {
        dateLabel.text = dateText
        button.accessibilityValue = dateText
    }
}
