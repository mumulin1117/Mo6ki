import RxCocoa
import RxSwift
import SnapKit
import UIKit

protocol DinnerPreferencesCoordinating: AnyObject {
    func handleDinnerPreferencesRoute(_ route: DinnerPreferencesRoute)
}

final class DinnerPreferencesViewController: BaseViewController<DinnerPreferencesViewModel> {
    private weak var coordinator: DinnerPreferencesCoordinating?
    private let loadRelay = PublishRelay<Void>()

    private let scrollView: UIScrollView = {
        let view = UIScrollView()
        view.alwaysBounceVertical = true
        view.showsVerticalScrollIndicator = false
        view.keyboardDismissMode = .interactive
        return view
    }()
    private let contentStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0
        return stack
    }()
    private let mealPriceTags = PreferenceTagCollectionView()
    private let dietaryTags = PreferenceTagCollectionView()
    private let foodRestrictionTags = PreferenceTagCollectionView()
    private let languageTags = PreferenceTagCollectionView()
    private let interestTags: InterestTagCollectionView
    private let socialTags = PreferenceTagCollectionView(style: .fullWidth)
    private let notesTextView = FormTextView(
        placeholder: "Agrega alergias u otros requisitos del restaurante"
    )
    private let notesCountLabel = DinnerPreferencesViewController.makeCaption(
        "0/300 · Se usa para planear el restaurante; no aparece en tu perfil público."
    )
    private let interestCountLabel = DinnerPreferencesViewController.makeCaption("0/5")
    private let saveButton = GradientButton(
        title: "Guardar preferencias",
        icon: UIImage(named: "right_arrow_icon")?.withRenderingMode(.alwaysOriginal),
        iconPlacement: .trailing
    )
    private let loadingIndicator: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .large)
        view.color = AppTheme.primaryText
        view.hidesWhenStopped = true
        return view
    }()

    init(
        viewModel: DinnerPreferencesViewModel,
        imageLoader: RemoteImageLoading,
        coordinator: DinnerPreferencesCoordinating
    ) {
        self.coordinator = coordinator
        interestTags = InterestTagCollectionView(imageLoader: imageLoader)
        super.init(viewModel: viewModel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func configureAppearance() {
        super.configureAppearance()
        view.backgroundColor = AppTheme.background
        navigationItem.title = "Preferencias para cenar"
        navigationItem.largeTitleDisplayMode = .never
        let tap = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)
    }

    override func buildViewHierarchy() {
        super.buildViewHierarchy()
        view.addSubview(scrollView)
        scrollView.addSubview(contentStack)
        view.addSubview(loadingIndicator)

        let title = Self.makeTitle("Tu tipo\nde velada.")
        let subtitle = Self.makeBody(
            "Ayúdanos a encontrar una mesa donde te sientas en casa. Estos valores se aplican a futuras cenas."
        )
        let budgetSection = makeTagSection(
            title: "Presupuesto de comida por persona",
            caption: "Valor predeterminado para Nueva York. Revisa el costo estimado al unirte.",
            tags: mealPriceTags
        )
        let dietarySection = makeTagSection(
            title: "Estilo de alimentación",
            caption: "Elige uno.",
            tags: dietaryTags
        )
        let restrictionsSection = makeTagSection(
            title: "Alimentos que evitas",
            caption: "Opcional · Elige todas las que correspondan.",
            tags: foodRestrictionTags
        )
        let languagesSection = makeTagSection(
            title: "Idiomas para conversar",
            caption: "Elige al menos un idioma que te resulte cómodo hablar durante la cena.",
            tags: languageTags
        )
        let interestsHeader = UIStackView(arrangedSubviews: [
            Self.makeSectionTitle("Intereses"),
            UIView(),
            interestCountLabel
        ])
        interestsHeader.axis = .horizontal
        interestsHeader.alignment = .center
        interestsHeader.spacing = 12
        let interestsSection = UIStackView(arrangedSubviews: [
            interestsHeader,
            Self.makeCaption("Elige hasta 5. Aparecerán en tu perfil."),
            interestTags
        ])
        interestsSection.axis = .vertical
        interestsSection.alignment = .fill
        interestsSection.spacing = 0
        interestsSection.setCustomSpacing(12, after: interestsHeader)
        interestsSection.setCustomSpacing(18, after: interestsSection.arrangedSubviews[1])
        let socialSection = makeTagSection(
            title: "Tu energía social",
            caption: "Una guía para equilibrar la mesa, no una exigencia de comportarse de cierta manera.",
            tags: socialTags
        )
        let notesTitle = Self.makeCaption("Alergias u otros requisitos (opcional)")
        let allergyNotice = Self.makeCaption(
            "Confirma siempre las alergias directamente con el restaurante. No podemos garantizar una cocina sin alérgenos."
        )
        let saveCaption = Self.makeCaption(
            "Los cambios no modificarán una cena a la que ya te uniste."
        )
        saveCaption.textAlignment = .center

        let arrangedSubviews: [UIView] = [
            title,
            subtitle,
            budgetSection,
            Self.makeDivider(),
            dietarySection,
            restrictionsSection,
            notesTitle,
            notesTextView,
            notesCountLabel,
            allergyNotice,
            Self.makeDivider(),
            languagesSection,
            Self.makeDivider(),
            interestsSection,
            Self.makeDivider(),
            socialSection,
            Self.makeDivider(),
            saveButton,
            saveCaption
        ]
        arrangedSubviews.forEach(contentStack.addArrangedSubview)
        contentStack.setCustomSpacing(20, after: title)
        contentStack.setCustomSpacing(40, after: subtitle)
        contentStack.setCustomSpacing(30, after: budgetSection)
        contentStack.setCustomSpacing(30, after: arrangedSubviews[3])
        contentStack.setCustomSpacing(24, after: dietarySection)
        contentStack.setCustomSpacing(22, after: restrictionsSection)
        contentStack.setCustomSpacing(10, after: notesTitle)
        contentStack.setCustomSpacing(8, after: notesTextView)
        contentStack.setCustomSpacing(16, after: notesCountLabel)
        contentStack.setCustomSpacing(30, after: allergyNotice)
        contentStack.setCustomSpacing(30, after: arrangedSubviews[10])
        contentStack.setCustomSpacing(30, after: languagesSection)
        contentStack.setCustomSpacing(30, after: arrangedSubviews[12])
        contentStack.setCustomSpacing(30, after: interestsSection)
        contentStack.setCustomSpacing(30, after: arrangedSubviews[14])
        contentStack.setCustomSpacing(30, after: socialSection)
        contentStack.setCustomSpacing(20, after: arrangedSubviews[16])
        contentStack.setCustomSpacing(10, after: saveButton)
    }

    override func makeConstraints() {
        super.makeConstraints()
        scrollView.snp.makeConstraints { make in
            make.edges.equalTo(view.safeAreaLayoutGuide)
        }
        contentStack.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide).inset(
                UIEdgeInsets(top: 24, left: 24, bottom: 28, right: 24)
            )
            make.width.equalTo(scrollView.frameLayoutGuide).inset(24)
        }
        notesTextView.snp.makeConstraints { make in
            make.height.greaterThanOrEqualTo(112)
        }
        saveButton.snp.makeConstraints { make in
            make.height.greaterThanOrEqualTo(56)
        }
        loadingIndicator.snp.makeConstraints { make in
            make.center.equalTo(view.safeAreaLayoutGuide)
        }
    }

    override func bindViewModel() {
        super.bindViewModel()
        let output = viewModel.transform(input: .init(
            load: loadRelay.asObservable(),
            mealPriceTapped: mealPriceTags.tappedCode,
            dietaryTapped: dietaryTags.tappedCode,
            foodRestrictionTapped: foodRestrictionTags.tappedCode,
            languageTapped: languageTags.tappedCode,
            interestTapped: interestTags.tappedCode,
            socialTapped: socialTags.tappedCode,
            notes: notesTextView.rx.text.orEmpty.asObservable(),
            saveTapped: saveButton.rx.tap.asObservable()
        ))

        bindCatalog(output)
        Driver.combineLatest(output.interests, output.selectedInterestCodes)
            .drive(with: interestTags) { view, value in
                view.update(
                    items: value.0.map {
                        .init(code: $0.code, name: $0.name, iconURL: $0.iconUrl)
                    },
                    selectedCodes: value.1
                )
            }
            .disposed(by: disposeBag)
        output.initialNotes
            .emit(with: notesTextView) { textView, text in
                textView.updateText(text)
            }
            .disposed(by: disposeBag)
        output.notesCountText.drive(notesCountLabel.rx.text).disposed(by: disposeBag)
        output.interestCountText.drive(interestCountLabel.rx.text).disposed(by: disposeBag)
        output.canSave
            .drive(with: saveButton) { button, canSave in
                button.isEnabled = canSave
                button.updateAvailableAppearance(canSave)
            }
            .disposed(by: disposeBag)
        Driver.combineLatest(output.isLoading, output.isSaving)
            .drive(with: loadingIndicator) { indicator, state in
                state.0 || state.1 ? indicator.startAnimating() : indicator.stopAnimating()
            }
            .disposed(by: disposeBag)
        output.isSaving
            .drive(with: saveButton) { button, isSaving in
                button.update(
                    title: isSaving ? "Guardando…" : "Guardar preferencias",
                    icon: isSaving
                        ? nil
                        : UIImage(named: "right_arrow_icon")?.withRenderingMode(.alwaysOriginal)
                )
            }
            .disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in
                owner.showError(title: "No se pudieron guardar tus preferencias", message: message)
            }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in
                owner.coordinator?.handleDinnerPreferencesRoute(route)
            }
            .disposed(by: disposeBag)
        loadRelay.accept(())
    }

    private func bindCatalog(_ output: DinnerPreferencesViewModel.Output) {
        Driver.combineLatest(output.catalog, output.selectedMealPriceCode)
            .drive(with: mealPriceTags) { view, value in
                view.update(
                    items: value.0?.mealPricePreferences.map {
                        .init(code: $0.code, title: $0.name)
                    } ?? [],
                    selectedCodes: value.1.map { Set([$0]) } ?? []
                )
            }
            .disposed(by: disposeBag)
        Driver.combineLatest(output.catalog, output.selectedDietaryCode)
            .drive(with: dietaryTags) { view, value in
                view.update(
                    items: value.0?.dietaryPreferences.map {
                        .init(code: $0.code, title: $0.name)
                    } ?? [],
                    selectedCodes: value.1.map { Set([$0]) } ?? []
                )
            }
            .disposed(by: disposeBag)
        Driver.combineLatest(output.catalog, output.selectedFoodRestrictionCodes)
            .drive(with: foodRestrictionTags) { view, value in
                view.update(
                    items: value.0?.foodRestrictions.map {
                        .init(code: $0.code, title: $0.name)
                    } ?? [],
                    selectedCodes: value.1
                )
            }
            .disposed(by: disposeBag)
        Driver.combineLatest(output.catalog, output.selectedLanguageCodes)
            .drive(with: languageTags) { view, value in
                view.update(
                    items: value.0?.languages.map {
                        .init(code: $0.code, title: $0.name)
                    } ?? [],
                    selectedCodes: value.1
                )
            }
            .disposed(by: disposeBag)
        Driver.combineLatest(output.catalog, output.selectedSocialCode)
            .drive(with: socialTags) { view, value in
                view.update(
                    items: value.0?.socialPreferences.map {
                        .init(code: $0.code, title: $0.name)
                    } ?? [],
                    selectedCodes: value.1.map { Set([$0]) } ?? []
                )
            }
            .disposed(by: disposeBag)
    }

    private func makeTagSection(
        title: String,
        caption: String,
        tags: PreferenceTagCollectionView
    ) -> UIStackView {
        let stack = UIStackView(arrangedSubviews: [
            Self.makeSectionTitle(title),
            Self.makeCaption(caption),
            tags
        ])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0
        stack.setCustomSpacing(12, after: stack.arrangedSubviews[0])
        stack.setCustomSpacing(18, after: stack.arrangedSubviews[1])
        return stack
    }

    @objc private func dismissKeyboard() {
        view.endEditing(true)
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
