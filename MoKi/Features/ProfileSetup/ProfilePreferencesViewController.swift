import UIKit
import SnapKit
import RxCocoa
import RxSwift

final class ProfilePreferencesViewController: BaseAuthViewController<ProfilePreferencesViewModel> {
    private weak var coordinator: AuthCoordinating?

    private let mealPriceTags = PreferenceTagCollectionView()
    private let dietaryTags = PreferenceTagCollectionView()
    private let foodRestrictionTags = PreferenceTagCollectionView()
    private let languageTags = PreferenceTagCollectionView()
    private let socialTags = PreferenceTagCollectionView(style: .fullWidth)
    private let mealPriceErrorView = InlineValidationView()
    private let dietaryErrorView = InlineValidationView()
    private let foodRestrictionsErrorView = InlineValidationView()
    private let notesErrorView = InlineValidationView()
    private let languagesErrorView = InlineValidationView()
    private let socialErrorView = InlineValidationView()

    private let notesTextView = FormTextView(
        placeholder: "Agrega alergias u otros requisitos del restaurante"
    )
    private let notesCountLabel = ProfilePreferencesViewController.makeCaption(
        "0/300 · Se usa para planear el restaurante; no aparece en tu perfil público."
    )
    private let saveButton = GradientButton(
        title: "Guardar preferencias",
        icon: UIImage(named: "right_arrow_icon"),
        iconPlacement: .trailing
    )

    init(viewModel: ProfilePreferencesViewModel, coordinator: AuthCoordinating) {
        self.coordinator = coordinator
        super.init(viewModel: viewModel)
    }

    override func configureAppearance() {
        super.configureAppearance()
        navigationItem.title = ""
    }

    override func buildViewHierarchy() {
        super.buildViewHierarchy()

        let eyebrow = Self.makeEyebrow("UN LUGAR PARA TI")
        let title = Self.makeTitle("Tu tipo\nde velada.")
        let subtitle = Self.makeBody(
            "Ayúdanos a encontrar una mesa donde te sientas en casa. Estos valores se aplican a futuras cenas."
        )

        let budgetSection = makeTagSection(
            title: "Presupuesto de comida por persona",
            caption: "Valor predeterminado para Nueva York. Revisa el costo estimado al unirte.",
            tags: mealPriceTags,
            validationView: mealPriceErrorView
        )
        let dietarySection = makeTagSection(
            title: "Estilo de alimentación",
            caption: "Elige uno.",
            tags: dietaryTags,
            validationView: dietaryErrorView
        )
        let restrictionsSection = makeTagSection(
            title: "Alimentos que evitas",
            caption: "Elige al menos uno. Selecciona todos los que correspondan.",
            tags: foodRestrictionTags,
            validationView: foodRestrictionsErrorView
        )
        let languagesSection = makeTagSection(
            title: "Idiomas para conversar",
            caption: "Elige al menos un idioma que te resulte cómodo hablar durante la cena.",
            tags: languageTags,
            validationView: languagesErrorView
        )
        let socialSection = makeTagSection(
            title: "Tu energía social",
            caption: "Una guía para equilibrar la mesa, no una exigencia de comportarse de cierta manera.",
            tags: socialTags,
            validationView: socialErrorView
        )

        let notesTitle = Self.makeCaption("Alergias u otros requisitos (opcional)")
        let allergyNotice = Self.makeCaption(
            "Confirma siempre las alergias directamente con el restaurante. No podemos garantizar una cocina sin alérgenos."
        )
        let saveCaption = Self.makeCaption(
            "Los cambios no modificarán una cena a la que ya te uniste."
        )
        saveCaption.textAlignment = .center

        let contentStack = UIStackView(arrangedSubviews: [
            eyebrow,
            title,
            subtitle,
            budgetSection,
            Self.makeDivider(),
            dietarySection,
            restrictionsSection,
            notesTitle,
            notesTextView,
            notesErrorView,
            notesCountLabel,
            allergyNotice,
            Self.makeDivider(),
            languagesSection,
            Self.makeDivider(),
            socialSection,
            Self.makeDivider(),
            saveButton,
            saveCaption
        ])
        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 0
        contentStack.setCustomSpacing(22, after: eyebrow)
        contentStack.setCustomSpacing(20, after: title)
        contentStack.setCustomSpacing(40, after: subtitle)
        contentStack.setCustomSpacing(30, after: budgetSection)
        contentStack.setCustomSpacing(30, after: contentStack.arrangedSubviews[4])
        contentStack.setCustomSpacing(24, after: dietarySection)
        contentStack.setCustomSpacing(22, after: restrictionsSection)
        contentStack.setCustomSpacing(10, after: notesTitle)
        contentStack.setCustomSpacing(8, after: notesTextView)
        contentStack.setCustomSpacing(10, after: notesErrorView)
        contentStack.setCustomSpacing(16, after: notesCountLabel)
        contentStack.setCustomSpacing(30, after: allergyNotice)
        contentStack.setCustomSpacing(30, after: contentStack.arrangedSubviews[12])
        contentStack.setCustomSpacing(30, after: languagesSection)
        contentStack.setCustomSpacing(30, after: contentStack.arrangedSubviews[14])
        contentStack.setCustomSpacing(30, after: socialSection)
        contentStack.setCustomSpacing(20, after: contentStack.arrangedSubviews[16])
        contentStack.setCustomSpacing(10, after: saveButton)

        contentView.addSubview(contentStack)
        contentStack.snp.makeConstraints { make in
            make.top.equalTo(contentView.safeAreaLayoutGuide).offset(24)
            make.leading.trailing.equalToSuperview().inset(24)
            make.bottom.equalToSuperview().inset(28)
        }
        notesTextView.snp.makeConstraints { make in
            make.height.greaterThanOrEqualTo(112)
        }
    }

    override func bindViewModel() {
        super.bindViewModel()
        let output = viewModel.transform(input: .init(
            load: .just(()),
            mealPriceTapped: mealPriceTags.tappedCode,
            dietaryTapped: dietaryTags.tappedCode,
            foodRestrictionTapped: foodRestrictionTags.tappedCode,
            languageTapped: languageTags.tappedCode,
            socialTapped: socialTags.tappedCode,
            notes: notesTextView.rx.text.orEmpty.asObservable(),
            saveTapped: saveButton.rx.tap.asObservable()
        ))

        bind(
            options: output.mealPriceOptions,
            selectedCode: output.selectedMealPriceCode,
            to: mealPriceTags
        )
        bind(
            options: output.dietaryOptions,
            selectedCode: output.selectedDietaryCode,
            to: dietaryTags
        )
        bind(
            options: output.foodRestrictionOptions,
            selectedCodes: output.selectedFoodRestrictionCodes,
            to: foodRestrictionTags
        )
        bind(
            options: output.languageOptions,
            selectedCodes: output.selectedLanguageCodes,
            to: languageTags
        )
        bind(
            options: output.socialOptions,
            selectedCode: output.selectedSocialCode,
            to: socialTags
        )

        output.notesCountText.drive(notesCountLabel.rx.text).disposed(by: disposeBag)
        output.canSave
            .drive(with: saveButton) { button, isAvailable in
                button.updateAvailableAppearance(isAvailable)
            }
            .disposed(by: disposeBag)
        bind(error: output.mealPriceError, to: mealPriceErrorView)
        bind(error: output.dietaryError, to: dietaryErrorView)
        bind(error: output.foodRestrictionsError, to: foodRestrictionsErrorView)
        bind(error: output.notesError, to: notesErrorView)
        bind(error: output.languagesError, to: languagesErrorView)
        bind(error: output.socialError, to: socialErrorView)
        output.validationTarget
            .emit(with: self) { owner, target in
                switch target {
                case .mealPrice:
                    owner.scrollToValidationView(owner.mealPriceTags)
                case .dietary:
                    owner.scrollToValidationView(owner.dietaryTags)
                case .foodRestrictions:
                    owner.scrollToValidationView(owner.foodRestrictionTags)
                case .notes:
                    owner.scrollToValidationView(owner.notesTextView)
                    owner.notesTextView.becomeFirstResponder()
                case .languages:
                    owner.scrollToValidationView(owner.languageTags)
                case .social:
                    owner.scrollToValidationView(owner.socialTags)
                }
            }
            .disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in
                owner.showError(title: "No se pudieron guardar tus preferencias", message: message)
            }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in
                switch route {
                case .authenticated:
                    owner.coordinator?.showAuthenticated()
                }
            }
            .disposed(by: disposeBag)
    }

    private func bind(
        options: Driver<[ProfilePreferenceOption]>,
        selectedCode: Driver<String?>,
        to view: PreferenceTagCollectionView
    ) {
        Driver.combineLatest(options, selectedCode)
            .drive(with: view) { tagView, value in
                tagView.update(
                    items: value.0.map { .init(code: $0.code, title: $0.name) },
                    selectedCodes: value.1.map { Set([$0]) } ?? []
                )
            }
            .disposed(by: disposeBag)
    }

    private func bind(
        options: Driver<[ProfilePreferenceOption]>,
        selectedCodes: Driver<Set<String>>,
        to view: PreferenceTagCollectionView
    ) {
        Driver.combineLatest(options, selectedCodes)
            .drive(with: view) { tagView, value in
                tagView.update(
                    items: value.0.map { .init(code: $0.code, title: $0.name) },
                    selectedCodes: value.1
                )
            }
            .disposed(by: disposeBag)
    }

    private func makeTagSection(
        title: String,
        caption: String,
        tags: PreferenceTagCollectionView,
        validationView: InlineValidationView? = nil
    ) -> UIStackView {
        let arrangedSubviews: [UIView] = [
            Self.makeSectionTitle(title),
            Self.makeCaption(caption),
            tags
        ] + (validationView.map { [$0] } ?? [])
        let stack = UIStackView(arrangedSubviews: arrangedSubviews)
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0
        stack.setCustomSpacing(12, after: stack.arrangedSubviews[0])
        stack.setCustomSpacing(18, after: stack.arrangedSubviews[1])
        if validationView != nil {
            stack.setCustomSpacing(8, after: tags)
        }
        return stack
    }

    private func bind(error: Driver<String?>, to view: InlineValidationView) {
        error
            .drive(with: view) { validationView, message in
                validationView.update(message: message)
            }
            .disposed(by: disposeBag)
    }

    private func scrollToValidationView(_ targetView: UIView) {
        view.layoutIfNeeded()
        var targetRect = targetView.convert(targetView.bounds, to: contentView)
        targetRect = targetRect.insetBy(dx: 0, dy: -24)
        scrollView.scrollRectToVisible(targetRect, animated: true)
    }

    private static func makeEyebrow(_ text: String) -> UILabel {
        let label = UILabel()
        label.attributedText = NSAttributedString(
            string: text,
            attributes: [
                .kern: 2.3,
                .foregroundColor: UIColor.white,
                .font: AppTheme.roundedFont(size: 14, weight: .bold)
            ]
        )
        return label
    }

    private static func makeTitle(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 36, weight: .bold)
        label.numberOfLines = 0
        return label
    }

    private static func makeBody(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 17, weight: .regular)
        label.numberOfLines = 0
        label.setLineSpacing(9)
        return label
    }

    private static func makeSectionTitle(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 18, weight: .bold)
        label.numberOfLines = 0
        return label
    }

    private static func makeCaption(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 14, weight: .regular)
        label.numberOfLines = 0
        label.setLineSpacing(5)
        return label
    }

    private static func makeDivider() -> UIView {
        let view = UIView()
        view.backgroundColor = AppTheme.fieldBorder.withAlphaComponent(0.7)
        view.snp.makeConstraints { $0.height.equalTo(1) }
        return view
    }
}
