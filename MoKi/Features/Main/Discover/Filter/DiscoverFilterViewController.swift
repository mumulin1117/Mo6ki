import UIKit
import SnapKit
import RxCocoa
import RxSwift

final class DiscoverFilterViewController: BaseViewController<DiscoverFilterViewModel> {
    private let onRoute: (DiscoverFilterRoute) -> Void
    private let dateTapped = PublishRelay<DiscoverFilter.DatePreset>()
    private let timeTapped = PublishRelay<DiscoverFilter.TimePreset>()
    private var hasRenderedExpandableState = false

    private let grabberView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.white.withAlphaComponent(0.32)
        view.layer.cornerRadius = 2.5
        return view
    }()

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.text = "Encuentra la noche ideal para ti"
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 28, weight: .bold)
        label.adjustsFontForContentSizeCategory = true
        return label
    }()

    private let subtitleLabel = DiscoverFilterViewController.makeCaption(
        "Encuentra una cena que se adapte a tu velada."
    )

    private let closeButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(
            UIImage(named: "close_circle_icon")?.withRenderingMode(.alwaysOriginal),
            for: .normal
        )
        button.accessibilityLabel = "Cerrar filtros"
        return button
    }()

    private let scrollView: UIScrollView = {
        let view = UIScrollView()
        view.alwaysBounceVertical = true
        view.keyboardDismissMode = .interactive
        return view
    }()
    private let contentView = UIView()
    private let dateTags = PreferenceTagCollectionView()
    private let calendarView: DateSelectionCalendarView = {
        let view = DateSelectionCalendarView()
        view.isHidden = true
        return view
    }()
    private let timeTags = PreferenceTagCollectionView()
    private let cityTags = PreferenceTagCollectionView()
    private let budgetTags = PreferenceTagCollectionView()
    private let priceRangeView: PriceRangeSelectionView = {
        let view = PriceRangeSelectionView(
            configuration: .init(
                lowerBound: 5,
                upperBound: 200,
                step: 5,
                valuePrefix: "$",
                unitText: "por persona",
                dragInstruction: "Arrastra cualquiera de los controles para definir tu rango de precios.",
                rangeInstruction: "El costo total estimado debe estar dentro de tu rango."
            ),
            initialMinimum: 20,
            initialMaximum: 60
        )
        view.isHidden = true
        return view
    }()
    private let dietaryTags = PreferenceTagCollectionView()
    private let interestTags: InterestTagCollectionView
    private let socialTags = PreferenceTagCollectionView()

    private let applyButton = GradientButton(
        title: "Mostrar cenas",
        icon: UIImage(named: "right_arrow_icon")?.withRenderingMode(.alwaysOriginal),
        iconPlacement: .trailing
    )
    private let resetButton: UIButton = {
        let button = UIButton(type: .system)
        button.setTitle("Restablecer filtros", for: .normal)
        button.setTitleColor(AppTheme.secondaryText, for: .normal)
        button.titleLabel?.font = AppTheme.roundedFont(size: 16, weight: .regular)
        return button
    }()
    private let footerView: UIView = {
        let view = UIView()
        view.backgroundColor = AppTheme.fieldBackground
        return view
    }()
    private let footerSeparator: UIView = {
        let view = UIView()
        view.backgroundColor = AppTheme.fieldBorder.withAlphaComponent(0.55)
        return view
    }()
    private let loadingIndicator: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .medium)
        view.color = AppTheme.primaryText
        view.hidesWhenStopped = true
        return view
    }()

    init(
        viewModel: DiscoverFilterViewModel,
        imageLoader: RemoteImageLoading,
        onRoute: @escaping (DiscoverFilterRoute) -> Void
    ) {
        self.onRoute = onRoute
        interestTags = InterestTagCollectionView(imageLoader: imageLoader)
        super.init(viewModel: viewModel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func configureAppearance() {
        super.configureAppearance()
        view.backgroundColor = AppTheme.fieldBackground
    }

    override func buildViewHierarchy() {
        super.buildViewHierarchy()

        let headerStack = UIStackView(arrangedSubviews: [titleLabel, closeButton])
        headerStack.axis = .horizontal
        headerStack.alignment = .center
        headerStack.distribution = .equalSpacing

        let headingStack = UIStackView(arrangedSubviews: [headerStack, subtitleLabel])
        headingStack.axis = .vertical
        headingStack.alignment = .fill
        headingStack.spacing = 8

        let contentStack = UIStackView(arrangedSubviews: [
            makeSection(title: "Fecha", caption: nil, tags: dateTags, extraView: calendarView),
            makeSection(title: "Hora de inicio", caption: "Las horas se muestran en tu hora local.", tags: timeTags),
            makeSection(title: "Ciudad", caption: "Elige la ciudad donde quieres reunirte.", tags: cityTags),
            makeSection(
                title: "Presupuesto por persona",
                caption: nil,
                tags: budgetTags,
                extraView: priceRangeView
            ),
            makeSection(
                title: "Opciones alimentarias",
                caption: "Busca cenas con personas que comparten al menos una preferencia.",
                tags: dietaryTags
            ),
            makeSection(
                title: "Intereses y temas",
                caption: "Elige cualquiera · Coincide con al menos un tema seleccionado.",
                tags: interestTags
            ),
            makeSection(
                title: "Ambiente social",
                caption: "Coincide con las preferencias de quienes ya están en la mesa.",
                tags: socialTags
            )
        ])
        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 30

        let footerStack = UIStackView(arrangedSubviews: [applyButton, resetButton])
        footerStack.axis = .vertical
        footerStack.alignment = .fill
        footerStack.spacing = 8

        view.addSubview(grabberView)
        view.addSubview(headingStack)
        view.addSubview(scrollView)
        view.addSubview(footerView)
        view.addSubview(loadingIndicator)
        scrollView.addSubview(contentView)
        contentView.addSubview(contentStack)
        footerView.addSubview(footerSeparator)
        footerView.addSubview(footerStack)

        grabberView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.centerX.equalToSuperview()
            make.width.equalTo(44)
            make.height.equalTo(5)
        }
        headingStack.snp.makeConstraints { make in
            make.top.equalTo(grabberView.snp.bottom).offset(12)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
        }
        closeButton.snp.makeConstraints { make in
            make.width.height.equalTo(44)
        }
        footerView.snp.makeConstraints { make in
            make.leading.trailing.bottom.equalToSuperview()
        }
        footerSeparator.snp.makeConstraints { make in
            make.top.leading.trailing.equalToSuperview()
            make.height.equalTo(1)
        }
        footerStack.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(14)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
            make.bottom.equalTo(view.safeAreaLayoutGuide).inset(10)
        }
        scrollView.snp.makeConstraints { make in
            make.top.equalTo(headingStack.snp.bottom).offset(28)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide)
            make.bottom.equalTo(footerView.snp.top)
        }
        contentView.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide)
            make.width.equalTo(scrollView.frameLayoutGuide)
        }
        contentStack.snp.makeConstraints { make in
            make.top.equalToSuperview()
            make.leading.trailing.equalToSuperview().inset(24)
            make.bottom.equalToSuperview().inset(30)
        }
        loadingIndicator.snp.makeConstraints { make in
            make.center.equalTo(view.safeAreaLayoutGuide)
        }
    }

    override func bindViewModel() {
        super.bindViewModel()

        dateTags.tappedCode
            .compactMap(DiscoverFilter.DatePreset.init(rawValue:))
            .bind(to: dateTapped)
            .disposed(by: disposeBag)
        timeTags.tappedCode
            .compactMap(DiscoverFilter.TimePreset.init(rawValue:))
            .bind(to: timeTapped)
            .disposed(by: disposeBag)

        let output = viewModel.transform(input: .init(
            load: .just(()),
            closeTapped: closeButton.rx.tap.asObservable(),
            applyTapped: applyButton.rx.tap.asObservable(),
            resetTapped: resetButton.rx.tap.asObservable(),
            dateTapped: dateTapped.asObservable(),
            customDateSelected: calendarView.dateSelected,
            timeTapped: timeTapped.asObservable(),
            cityTapped: cityTags.tappedCode,
            mealPriceTapped: budgetTags.tappedCode,
            customPriceRangeChanged: priceRangeView.valueChanged,
            dietaryTapped: dietaryTags.tappedCode,
            interestTapped: interestTags.tappedCode,
            socialTapped: socialTags.tappedCode
        ))

        output.filter
            .drive(with: self) { owner, filter in
                owner.updatePresetTags(filter)
                let animated = owner.hasRenderedExpandableState
                owner.setExpanded(
                    filter.datePreset == .custom,
                    view: owner.calendarView,
                    animated: animated
                )
                if let customDate = filter.customDate {
                    owner.calendarView.update(selectedDate: customDate)
                }
                owner.setExpanded(
                    filter.usesCustomPriceRange,
                    view: owner.priceRangeView,
                    animated: animated
                )
                owner.priceRangeView.update(
                    minimum: filter.customPriceMinimum,
                    maximum: filter.customPriceMaximum
                )
                owner.hasRenderedExpandableState = true
            }
            .disposed(by: disposeBag)
        Driver.combineLatest(output.locations, output.filter)
            .drive(with: cityTags) { view, value in
                view.update(
                    items: value.0.map { .init(code: $0.cityCode, title: $0.city) },
                    selectedCodes: [value.1.cityCode]
                )
            }
            .disposed(by: disposeBag)
        bindSingle(
            options: output.mealPriceOptions,
            filter: output.filter,
            selectedCode: {
                $0.usesCustomPriceRange
                    ? DiscoverFilterViewModel.customPriceCode
                    : $0.mealPriceCode
            },
            to: budgetTags
        )
        bindMultiple(
            options: output.dietaryOptions.map { $0.map { .init(code: $0.code, title: $0.name) } },
            filter: output.filter,
            selectedCodes: { $0.dietaryCodes },
            to: dietaryTags
        )
        Driver.combineLatest(output.interestOptions, output.filter)
            .drive(with: interestTags) { tagView, value in
                let selectedCodes = value.1.interestCodes
                let anyItem = InterestTagCollectionView.Item(
                    code: DiscoverFilterViewModel.anyCode,
                    name: "Cualquiera",
                    iconURL: nil
                )
                let items = [anyItem] + value.0.map {
                    InterestTagCollectionView.Item(
                        code: $0.code,
                        name: $0.name,
                        iconURL: $0.iconUrl
                    )
                }
                tagView.update(
                    items: items,
                    selectedCodes: selectedCodes.isEmpty
                        ? [DiscoverFilterViewModel.anyCode]
                        : selectedCodes
                )
            }
            .disposed(by: disposeBag)
        bindMultiple(
            options: output.socialOptions.map { $0.map { .init(code: $0.code, title: $0.name) } },
            filter: output.filter,
            selectedCodes: { $0.socialCodes },
            to: socialTags
        )
        output.applyTitle
            .drive(with: applyButton) { button, title in
                button.update(
                    title: title,
                    icon: UIImage(named: "right_arrow_icon")?.withRenderingMode(.alwaysOriginal)
                )
            }
            .disposed(by: disposeBag)
        output.isLoading
            .drive(with: self) { owner, isLoading in
                isLoading ? owner.loadingIndicator.startAnimating() : owner.loadingIndicator.stopAnimating()
            }
            .disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in
                owner.showError(title: "No se pudieron cargar los filtros", message: message)
            }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in owner.onRoute(route) }
            .disposed(by: disposeBag)
    }

    private func updatePresetTags(_ filter: DiscoverFilter) {
        dateTags.update(
            items: DiscoverFilter.DatePreset.allCases.map { .init(code: $0.rawValue, title: $0.title) },
            selectedCodes: [filter.datePreset.rawValue]
        )
        timeTags.update(
            items: DiscoverFilter.TimePreset.allCases.map { .init(code: $0.rawValue, title: $0.title) },
            selectedCodes: [filter.timePreset.rawValue]
        )
    }

    private func setExpanded(_ expanded: Bool, view content: UIView, animated: Bool) {
        guard content.isHidden == expanded else { return }
        guard animated else {
            content.isHidden = !expanded
            content.alpha = 1
            content.transform = .identity
            return
        }

        guard let rootView = self.view else { return }
        if expanded {
            content.alpha = 0
            content.transform = CGAffineTransform(translationX: 0, y: -10)
                .scaledBy(x: 0.98, y: 0.98)
            rootView.layoutIfNeeded()
            UIView.animate(
                withDuration: 0.34,
                delay: 0,
                usingSpringWithDamping: 0.88,
                initialSpringVelocity: 0.2,
                options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseOut]
            ) {
                content.isHidden = false
                content.alpha = 1
                content.transform = .identity
                rootView.layoutIfNeeded()
            }
        } else {
            UIView.animate(
                withDuration: 0.24,
                delay: 0,
                options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseIn],
                animations: {
                    content.isHidden = true
                    content.alpha = 0
                    content.transform = CGAffineTransform(translationX: 0, y: -8)
                        .scaledBy(x: 0.98, y: 0.98)
                    rootView.layoutIfNeeded()
                },
                completion: { _ in
                    content.alpha = 1
                    content.transform = .identity
                }
            )
        }
    }

    private func bindSingle(
        options: Driver<[ProfilePreferenceOption]>,
        filter: Driver<DiscoverFilter>,
        selectedCode: @escaping (DiscoverFilter) -> String?,
        to view: PreferenceTagCollectionView
    ) {
        let items = options.map { options in
            let anyItem = PreferenceTagCollectionView.Item(
                code: DiscoverFilterViewModel.anyCode,
                title: "Cualquier presupuesto"
            )
            let optionItems: [PreferenceTagCollectionView.Item] = options.map {
                .init(code: $0.code, title: $0.name)
            }
            let customItem = PreferenceTagCollectionView.Item(
                code: DiscoverFilterViewModel.customPriceCode,
                title: "Definir rango de precios"
            )
            return [anyItem] + optionItems + [customItem]
        }
        Driver.combineLatest(items, filter)
            .drive(with: view) { tagView, value in
                tagView.update(
                    items: value.0,
                    selectedCodes: [selectedCode(value.1) ?? DiscoverFilterViewModel.anyCode]
                )
            }
            .disposed(by: disposeBag)
    }

    private func bindMultiple(
        options: Driver<[PreferenceTagCollectionView.Item]>,
        filter: Driver<DiscoverFilter>,
        selectedCodes: @escaping (DiscoverFilter) -> Set<String>,
        to view: PreferenceTagCollectionView
    ) {
        let items = options.map {
            [.init(code: DiscoverFilterViewModel.anyCode, title: "Cualquiera") ] + $0
        }
        Driver.combineLatest(items, filter)
            .drive(with: view) { tagView, value in
                let codes = selectedCodes(value.1)
                tagView.update(
                    items: value.0,
                    selectedCodes: codes.isEmpty ? [DiscoverFilterViewModel.anyCode] : codes
                )
            }
            .disposed(by: disposeBag)
    }

    private func makeSection(
        title: String,
        caption: String?,
        tags: UIView,
        extraView: UIView? = nil
    ) -> UIView {
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.textColor = AppTheme.primaryText
        titleLabel.font = AppTheme.roundedFont(size: 19, weight: .bold)
        titleLabel.adjustsFontForContentSizeCategory = true

        var views: [UIView] = [titleLabel]
        if let caption {
            views.append(Self.makeCaption(caption))
        }
        views.append(tags)
        if let extraView {
            views.append(extraView)
        }
        let stack = UIStackView(arrangedSubviews: views)
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 10
        return stack
    }

    private static func makeCaption(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 15, weight: .regular)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        return label
    }
}
