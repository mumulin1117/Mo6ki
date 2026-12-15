import PhotosUI
import SnapKit
import RxCocoa
import RxSwift
import UIKit
import UniformTypeIdentifiers

protocol CreatePlanCoordinating: AnyObject {
    func showCreatedPlan(id: UUID, accessMode: CreatePlanAccessMode)
}

final class CreatePlanViewController: BaseViewController<CreatePlanViewModel> {
    private let imageLoader: RemoteImageLoading
    private weak var coordinator: CreatePlanCoordinating?
    private let inviteeTapped = PublishRelay<Int>()
    private let accessModeTapped = PublishRelay<CreatePlanAccessMode>()
    private let capacityTapped = PublishRelay<Int>()
    private let cityTapped = PublishRelay<String>()
    private let photoPickerTapped = PublishRelay<Void>()
    private let photoEvent = PublishRelay<CreatePlanPhotoEvent>()

    private let scrollView: UIScrollView = {
        let view = UIScrollView()
        view.keyboardDismissMode = .interactive
        view.alwaysBounceVertical = true
        return view
    }()
    private let contentView = UIView()
    private let contentStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0
        return stack
    }()
    private let heroLabel: UILabel = {
        let label = UILabel()
        label.text = "Crea otro\nrecuerdo."
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 40, weight: .bold)
        label.numberOfLines = 0
        return label
    }()
    private let coverPhotoView = CreatePlanCoverPhotoView()
    private let photoErrorLabel: UILabel = {
        let label = UILabel()
        label.text = "Elige una imagen de menos de 5 MB."
        label.textColor = UIColor(red: 0.96, green: 0.60, blue: 0.69, alpha: 1)
        label.font = AppTheme.roundedFont(size: 16, weight: .regular)
        label.numberOfLines = 0
        label.isHidden = true
        return label
    }()
    private let nameField = CreatePlanTextField()
    private let accessModeTags = PreferenceTagCollectionView()
    private let capacityTags = PreferenceTagCollectionView()
    private let inviteeSectionStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0
        return stack
    }()
    private let inviteeStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        return stack
    }()
    private let inviteeEmptyLabel: UILabel = {
        let label = UILabel()
        label.text = "Agrega una amistad desde su perfil antes de enviar una invitación."
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 16, weight: .regular)
        label.numberOfLines = 0
        label.isHidden = true
        return label
    }()
    private let dateCard = CreatePlanValueCard(
        iconAssetName: "profile_calendar",
        title: "",
        subtitle: "Elige una velada con tus amistades"
    )
    private let timeCard = CreatePlanValueCard(
        iconAssetName: "discover_clock",
        title: "",
        subtitle: "Hora local de la cena"
    )
    private let calendarView = DateSelectionCalendarView()
    private let datePickerContainer = CreatePlanPickerContainer()
    private let timeSelectionView = TimeSelectionPickerView()
    private let cityField: CreatePlanTextField = {
        let field = CreatePlanTextField()
        field.attributedPlaceholder = NSAttributedString(
            string: "Ingresa otra ciudad",
            attributes: [.foregroundColor: AppTheme.secondaryText]
        )
        field.accessibilityLabel = "Ciudad de la cena"
        return field
    }()
    private let cityTags = PreferenceTagCollectionView()
    private let budgetCard = CreatePlanValueCard(
        iconAssetName: "plan_price",
        title: "$25–40",
        subtitle: "Costo estimado por comensal"
    )
    private let budgetSelectionView = PriceRangeSelectionView(
        configuration: .init(
            lowerBound: 5,
            upperBound: 200,
            step: 5,
            valuePrefix: "$",
            dragInstruction: "Arrastra cualquiera de los controles para definir el presupuesto de la cena."
        ),
        initialMinimum: 25,
        initialMaximum: 40
    )
    private let submitButton = GradientButton(
        title: "Enviar invitaciones",
        icon: UIImage(named: "right_arrow_icon")?.withRenderingMode(.alwaysOriginal),
        iconPlacement: .trailing
    )

    init(
        viewModel: CreatePlanViewModel,
        imageLoader: RemoteImageLoading,
        coordinator: CreatePlanCoordinating
    ) {
        self.imageLoader = imageLoader
        self.coordinator = coordinator
        super.init(viewModel: viewModel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func configureAppearance() {
        super.configureAppearance()
        view.backgroundColor = AppTheme.background
        navigationItem.title = "Planear una cena"
        navigationItem.largeTitleDisplayMode = .never
        nameField.attributedPlaceholder = NSAttributedString(
            string: "Nombre de la cena",
            attributes: [.foregroundColor: AppTheme.secondaryText]
        )
        nameField.accessibilityLabel = "Nombre de la cena"
    }

    override func buildViewHierarchy() {
        super.buildViewHierarchy()
        view.addSubview(scrollView)
        scrollView.addSubview(contentView)
        contentView.addSubview(contentStack)
        let dismissKeyboardTap = UITapGestureRecognizer(
            target: self,
            action: #selector(dismissKeyboard)
        )
        dismissKeyboardTap.cancelsTouchesInView = false
        contentView.addGestureRecognizer(dismissKeyboardTap)

        contentStack.addArrangedSubview(heroLabel)
        contentStack.setCustomSpacing(28, after: heroLabel)
        addSelectionSection(
            title: "¿Quién puede unirse?",
            view: accessModeTags,
            bottomSpacing: 28
        )
        addSelectionSection(
            title: "Número de comensales",
            view: capacityTags,
            bottomSpacing: 28
        )
        addCoverSection()
        addLabeledView(title: "Ponle un nombre", view: nameField)
        contentStack.setCustomSpacing(30, after: nameField)
        addInviteeSection()
        contentStack.setCustomSpacing(28, after: inviteeEmptyLabel)
        addExpandableSection(
            title: "Fecha de la cena",
            card: dateCard,
            selectionView: datePickerContainer
        )
        addExpandableSection(
            title: "Hora de inicio",
            card: timeCard,
            selectionView: timeSelectionView
        )
        addCitySection()
        addExpandableSection(
            title: "Presupuesto por persona",
            card: budgetCard,
            selectionView: budgetSelectionView,
            bottomSpacing: 26
        )

        let note = makeBodyLabel(
            "Tus amistades pueden aceptar o rechazar esta fecha y hora. La reservación del restaurante se organizará por separado."
        )
        contentStack.addArrangedSubview(note)
        contentStack.setCustomSpacing(26, after: note)
        contentStack.addArrangedSubview(submitButton)

        datePickerContainer.embed(calendarView)
        datePickerContainer.isHidden = true
        timeSelectionView.isHidden = true
        budgetSelectionView.isHidden = true
        dateCard.addTarget(self, action: #selector(toggleDatePicker), for: .touchUpInside)
        timeCard.addTarget(self, action: #selector(toggleTimePicker), for: .touchUpInside)
        budgetCard.addTarget(self, action: #selector(toggleBudgetPicker), for: .touchUpInside)

        coverPhotoView.addPhotoButton.addTarget(
            self,
            action: #selector(requestPhotoPicker),
            for: .touchUpInside
        )
        coverPhotoView.replaceButton.addTarget(
            self,
            action: #selector(requestPhotoPicker),
            for: .touchUpInside
        )
        coverPhotoView.deleteButton.addTarget(
            self,
            action: #selector(removePhoto),
            for: .touchUpInside
        )
    }

    override func makeConstraints() {
        super.makeConstraints()
        scrollView.snp.makeConstraints { make in
            make.edges.equalTo(view.safeAreaLayoutGuide)
        }
        contentView.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide)
            make.width.equalTo(scrollView.frameLayoutGuide)
        }
        contentStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(
                UIEdgeInsets(top: 34, left: 24, bottom: 28, right: 24)
            )
        }
        nameField.snp.makeConstraints { $0.height.equalTo(48) }
        cityField.snp.makeConstraints { $0.height.equalTo(48) }
        dateCard.snp.makeConstraints { $0.height.greaterThanOrEqualTo(98) }
        timeCard.snp.makeConstraints { $0.height.greaterThanOrEqualTo(98) }
        budgetCard.snp.makeConstraints { $0.height.greaterThanOrEqualTo(98) }
    }

    override func bindViewModel() {
        super.bindViewModel()
        accessModeTags.tappedCode
            .compactMap(CreatePlanAccessMode.init(rawValue:))
            .bind(to: accessModeTapped)
            .disposed(by: disposeBag)
        capacityTags.tappedCode
            .compactMap(Int.init)
            .bind(to: capacityTapped)
            .disposed(by: disposeBag)
        cityTags.tappedCode
            .bind(to: cityTapped)
            .disposed(by: disposeBag)
        let output = viewModel.transform(input: .init(
            viewWillAppear: .just(()),
            titleChanged: nameField.rx.text.orEmpty.asObservable(),
            accessModeTapped: accessModeTapped.asObservable(),
            capacityTapped: capacityTapped.asObservable(),
            inviteeTapped: inviteeTapped.asObservable(),
            dateChanged: calendarView.dateSelected,
            timeChanged: timeSelectionView.timeChanged,
            cityNameChanged: cityField.rx.text.orEmpty.asObservable(),
            cityTapped: cityTapped.asObservable(),
            priceRangeChanged: budgetSelectionView.valueChanged,
            photoPickerTapped: photoPickerTapped.asObservable(),
            photoEvent: photoEvent.asObservable(),
            submitTapped: submitButton.rx.tap.asObservable()
        ))

        output.form
            .drive(with: self) { owner, form in
                owner.render(form)
            }
            .disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in
                owner.showToast(message: message)
            }
            .disposed(by: disposeBag)
        output.showPhotoPicker
            .emit(with: self) { owner, _ in owner.showPhotoPicker() }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in
                if case let .created(id, accessMode) = route {
                    owner.coordinator?.showCreatedPlan(id: id, accessMode: accessMode)
                }
            }
            .disposed(by: disposeBag)
    }

    private func addCoverSection() {
        let title = makeSectionTitle("Foto de portada")
        let sectionStack = UIStackView(arrangedSubviews: [title, coverPhotoView, photoErrorLabel])
        sectionStack.axis = .vertical
        sectionStack.alignment = .fill
        sectionStack.spacing = 0
        sectionStack.setCustomSpacing(12, after: title)
        sectionStack.setCustomSpacing(14, after: coverPhotoView)
        contentStack.addArrangedSubview(sectionStack)
        contentStack.setCustomSpacing(32, after: sectionStack)
    }

    private func addInviteeSection() {
        inviteeSectionStack.addArrangedSubview(makeSectionTitle("Invitar amistades"))
        inviteeSectionStack.setCustomSpacing(14, after: inviteeSectionStack.arrangedSubviews.last!)
        inviteeSectionStack.addArrangedSubview(inviteeStack)
        inviteeSectionStack.addArrangedSubview(inviteeEmptyLabel)
        contentStack.addArrangedSubview(inviteeSectionStack)
    }

    private func addCitySection() {
        let title = makeSectionTitle("Ciudad de la cena")
        let alternativeLabel = makeBodyLabel("O elige una ciudad")
        let sectionStack = UIStackView(arrangedSubviews: [
            title,
            cityField,
            alternativeLabel,
            cityTags
        ])
        sectionStack.axis = .vertical
        sectionStack.alignment = .fill
        sectionStack.spacing = 12
        sectionStack.setCustomSpacing(16, after: cityField)
        contentStack.addArrangedSubview(sectionStack)
        contentStack.setCustomSpacing(30, after: sectionStack)
    }

    private func addExpandableSection(
        title: String,
        card: CreatePlanValueCard,
        selectionView: UIView,
        bottomSpacing: CGFloat = 28
    ) {
        let sectionStack = UIStackView(arrangedSubviews: [makeBodyLabel(title), card, selectionView])
        sectionStack.axis = .vertical
        sectionStack.alignment = .fill
        sectionStack.spacing = 12
        contentStack.addArrangedSubview(sectionStack)
        contentStack.setCustomSpacing(bottomSpacing, after: sectionStack)
    }

    private func addLabeledView(title: String, view: UIView) {
        contentStack.addArrangedSubview(makeBodyLabel(title))
        contentStack.setCustomSpacing(12, after: contentStack.arrangedSubviews.last!)
        contentStack.addArrangedSubview(view)
    }

    private func addSelectionSection(
        title: String,
        view: UIView,
        bottomSpacing: CGFloat
    ) {
        let stack = UIStackView(arrangedSubviews: [makeSectionTitle(title), view])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 12
        contentStack.addArrangedSubview(stack)
        contentStack.setCustomSpacing(bottomSpacing, after: stack)
    }

    private func render(_ form: CreatePlanFormContent) {
        accessModeTags.update(
            items: [
                .init(code: CreatePlanAccessMode.invitation.rawValue, title: "Solo con invitación"),
                .init(code: CreatePlanAccessMode.public.rawValue, title: "Cena pública")
            ],
            selectedCodes: Set(form.accessMode.map { [$0.rawValue] } ?? [])
        )
        capacityTags.update(
            items: (2...10).map { .init(code: String($0), title: "\($0) personas") },
            selectedCodes: Set(form.capacity.map { [String($0)] } ?? [])
        )
        inviteeSectionStack.isHidden = form.accessMode != .invitation
        calendarView.update(selectedDate: form.startsAt)
        timeSelectionView.update(time: form.startsAt)
        dateCard.updateTitle(Self.dateFormatter.string(from: form.startsAt))
        timeCard.updateTitle(Self.timeFormatter.string(from: form.startsAt))
        submitButton.isEnabled = form.canSubmit
        submitButton.updateAvailableAppearance(form.canSubmit)
        let submitTitle = form.accessMode == .invitation ? "Enviar invitaciones" : "Publicar cena"
        submitButton.update(
            title: form.isSubmitting ? "Publicando…" : submitTitle,
            icon: UIImage(named: "right_arrow_icon")?.withRenderingMode(.alwaysOriginal)
        )
        coverPhotoView.update(state: form.photoState)
        photoErrorLabel.isHidden = form.photoState != .tooLarge
        renderInvitees(form.invitees)
        if cityField.text != form.customCityName {
            cityField.text = form.customCityName
        }
        cityTags.update(
            items: form.locations.map { .init(code: $0.cityCode, title: $0.city) },
            selectedCodes: Set(form.selectedCityCode.map { [$0] } ?? [])
        )
        budgetCard.updateTitle("$\(form.priceMinimum)–\(form.priceMaximum)")
        budgetSelectionView.update(
            minimum: form.priceMinimum,
            maximum: form.priceMaximum
        )
    }

    private func renderInvitees(_ invitees: [CreatePlanInviteeContent]) {
        inviteeEmptyLabel.isHidden = !invitees.isEmpty
        inviteeStack.isHidden = invitees.isEmpty
        inviteeStack.arrangedSubviews.forEach { view in
            inviteeStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        for (index, content) in invitees.enumerated() {
            let row = CreatePlanInviteeRow(content: content)
            inviteeStack.addArrangedSubview(row)
            row.snp.makeConstraints { $0.height.greaterThanOrEqualTo(76) }
            row.rx.controlEvent(.touchUpInside)
                .map { content.invitee.businessId }
                .bind(to: inviteeTapped)
                .disposed(by: disposeBag)
            if let url = content.invitee.avatarUrl {
                imageLoader.loadImage(from: url)
                    .observe(on: MainScheduler.instance)
                    .subscribe(with: row, onSuccess: { row, image in
                        row.updateAvatar(image)
                    })
                    .disposed(by: disposeBag)
            }
            if index < invitees.count - 1 {
                row.showsSeparator = true
            }
        }
    }

    @objc private func requestPhotoPicker() {
        photoPickerTapped.accept(())
    }

    private func showPhotoPicker() {
        photoEvent.accept(.preparing)
        var configuration = PHPickerConfiguration(photoLibrary: .shared())
        configuration.filter = .images
        configuration.selectionLimit = 1
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        present(picker, animated: true)
    }

    @objc private func removePhoto() {
        coverPhotoView.updateImage(nil)
        photoEvent.accept(.removed)
    }

    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }

    @objc private func toggleDatePicker() {
        setExpandedSelection(datePickerContainer, expanded: datePickerContainer.isHidden)
    }

    @objc private func toggleTimePicker() {
        setExpandedSelection(timeSelectionView, expanded: timeSelectionView.isHidden)
    }

    @objc private func toggleBudgetPicker() {
        setExpandedSelection(budgetSelectionView, expanded: budgetSelectionView.isHidden)
    }

    private func setExpandedSelection(_ selectionView: UIView, expanded: Bool) {
        [datePickerContainer, timeSelectionView, budgetSelectionView]
            .filter { $0 !== selectionView }
            .forEach { $0.isHidden = true }
        selectionView.isHidden = !expanded
        UIView.animate(
            withDuration: 0.25,
            delay: 0,
            options: [.beginFromCurrentState, .curveEaseInOut]
        ) { [weak self] in
            guard let self = self else { return }
            self.contentStack.layoutIfNeeded()
        }
    }

    private func makeSectionTitle(_ text: String, suffix: String = "") -> UILabel {
        let label = UILabel()
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 18, weight: .bold)
        label.numberOfLines = 0
        let attributed = NSMutableAttributedString(string: text, attributes: [
            .foregroundColor: AppTheme.primaryText,
            .font: AppTheme.roundedFont(size: 18, weight: .bold)
        ])
        attributed.append(NSAttributedString(string: suffix, attributes: [
            .foregroundColor: AppTheme.secondaryText,
            .font: AppTheme.roundedFont(size: 17, weight: .regular)
        ]))
        label.attributedText = attributed
        return label
    }

    private func makeBodyLabel(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 16, weight: .regular)
        label.numberOfLines = 0
        return label
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_MX")
        formatter.dateFormat = "EEE, d MMM yyyy"
        return formatter
    }()

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_MX")
        formatter.setLocalizedDateFormatFromTemplate("jm")
        return formatter
    }()
}

extension CreatePlanViewController: PHPickerViewControllerDelegate {
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider else {
            photoEvent.accept(.removed)
            return
        }
        provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) {
            [weak self] data, _ in
            guard let self = self else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                guard let data else {
                    self.photoEvent.accept(.removed)
                    return
                }
                if data.count <= 5 * 1_024 * 1_024 {
                    self.coverPhotoView.updateImage(UIImage(data: data))
                } else {
                    self.coverPhotoView.updateImage(nil)
                }
                self.photoEvent.accept(.selected(byteCount: data.count))
            }
        }
    }
}

private final class CreatePlanTextField: UITextField {
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = AppTheme.fieldBackground
        textColor = AppTheme.primaryText
        font = AppTheme.roundedFont(size: 18, weight: .regular)
        layer.cornerRadius = 16
        layer.borderWidth = 1.5
        layer.borderColor = AppTheme.fieldBorder.cgColor
        clearButtonMode = .whileEditing
        autocorrectionType = .no
        let padding = UIView(frame: CGRect(x: 0, y: 0, width: 18, height: 1))
        leftView = padding
        leftViewMode = .always
        rightView = UIView(frame: CGRect(x: 0, y: 0, width: 18, height: 1))
        rightViewMode = .always
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

private final class CreatePlanValueCard: UIControl {
    private let titleLabel = UILabel()

    init(iconAssetName: String, title: String, subtitle: String) {
        super.init(frame: .zero)
        backgroundColor = AppTheme.fieldBackground
        layer.cornerRadius = 20
        layer.borderWidth = 1.5
        layer.borderColor = AppTheme.fieldBorder.cgColor

        let icon = UIImageView(
            image: UIImage(named: iconAssetName)?.withRenderingMode(.alwaysOriginal)
        )
        icon.contentMode = .scaleAspectFit
        titleLabel.text = title
        titleLabel.textColor = AppTheme.primaryText
        titleLabel.font = AppTheme.roundedFont(size: 20, weight: .semibold)
        let subtitleLabel = UILabel()
        subtitleLabel.text = subtitle
        subtitleLabel.textColor = AppTheme.secondaryText
        subtitleLabel.font = AppTheme.roundedFont(size: 15, weight: .regular)
        subtitleLabel.numberOfLines = 0
        let labels = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        labels.axis = .vertical
        labels.spacing = 5
        let chevron = UIImageView(
            image: UIImage(named: "profile_disclosure")?.withRenderingMode(.alwaysOriginal)
        )
        chevron.contentMode = .scaleAspectFit
        let stack = UIStackView(arrangedSubviews: [icon, labels, chevron])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 16
        stack.isUserInteractionEnabled = false
        addSubview(stack)
        stack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(20)
        }
        icon.snp.makeConstraints { $0.width.height.equalTo(28) }
        chevron.snp.makeConstraints { $0.width.height.equalTo(22) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func updateTitle(_ title: String) {
        titleLabel.text = title
    }
}

private final class CreatePlanInviteeRow: UIControl {
    private let avatarView = UIImageView()
    private let separator = UIView()

    var showsSeparator: Bool = false {
        didSet { separator.isHidden = !showsSeparator }
    }

    init(content: CreatePlanInviteeContent) {
        super.init(frame: .zero)
        avatarView.backgroundColor = AppTheme.fieldBackground
        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 25
        let nameLabel = UILabel()
        nameLabel.text = content.invitee.name ?? "Miembro de MoKi"
        nameLabel.textColor = AppTheme.primaryText
        nameLabel.font = AppTheme.roundedFont(size: 19, weight: .regular)
        let check = UIImageView(
            image: UIImage(
                named: content.isSelected
                    ? "welcome_checkbox_selected"
                    : "welcome_checkbox"
            )?.withRenderingMode(.alwaysOriginal)
        )
        check.contentMode = .scaleAspectFit
        let stack = UIStackView(arrangedSubviews: [avatarView, nameLabel, check])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 12
        stack.isUserInteractionEnabled = false
        addSubview(stack)
        separator.backgroundColor = AppTheme.fieldBorder.withAlphaComponent(0.6)
        separator.isHidden = true
        addSubview(separator)
        stack.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview().inset(12)
            make.leading.trailing.equalToSuperview()
        }
        avatarView.snp.makeConstraints { $0.width.height.equalTo(50) }
        check.snp.makeConstraints { $0.width.height.equalTo(28) }
        separator.snp.makeConstraints { make in
            make.leading.equalTo(62)
            make.trailing.bottom.equalToSuperview()
            make.height.equalTo(1)
        }
        accessibilityLabel = nameLabel.text
        accessibilityValue = content.isSelected ? "Seleccionada" : "No seleccionada"
        accessibilityTraits = content.isSelected ? [.button, .selected] : .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func updateAvatar(_ image: UIImage) {
        avatarView.image = image
    }
}

private final class CreatePlanCoverPhotoView: UIView {
    let addPhotoButton = UIButton(type: .custom)
    let replaceButton = UIButton(type: .system)
    let deleteButton = UIButton(type: .system)
    private let imageView = UIImageView()
    private let rootStack = UIStackView()
    private let emptyContentView = CreatePlanEmptyCoverView()
    private let emptyStack = UIStackView()
    private let selectedStack = UIStackView()
    private let actionStack = UIStackView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear

        rootStack.axis = .vertical
        rootStack.alignment = .fill
        addSubview(rootStack)

        let icon = CreatePlanPhotoPlaceholderIconView()
        icon.snp.makeConstraints { $0.width.height.equalTo(34) }
        titleLabel.text = "Agregar foto de portada"
        titleLabel.textColor = AppTheme.primaryText
        titleLabel.font = AppTheme.roundedFont(size: 19, weight: .bold)
        subtitleLabel.text = "Un adelanto de la velada"
        subtitleLabel.textColor = AppTheme.secondaryText
        subtitleLabel.font = AppTheme.roundedFont(size: 15, weight: .regular)
        emptyStack.addArrangedSubview(icon)
        emptyStack.addArrangedSubview(titleLabel)
        emptyStack.addArrangedSubview(subtitleLabel)
        emptyStack.axis = .vertical
        emptyStack.alignment = .center
        emptyStack.spacing = 12
        emptyStack.isUserInteractionEnabled = false
        emptyContentView.addSubview(emptyStack)
        addPhotoButton.accessibilityLabel = "Agregar foto de portada"
        emptyContentView.addSubview(addPhotoButton)
        rootStack.addArrangedSubview(emptyContentView)

        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 22
        var replaceConfiguration = UIButton.Configuration.plain()
        replaceConfiguration.title = "Reemplazar foto"
        replaceConfiguration.image = UIImage(named: "cover_photo_replace")?
            .withRenderingMode(.alwaysOriginal)
        replaceConfiguration.imagePadding = 10
        replaceConfiguration.contentInsets = NSDirectionalEdgeInsets(
            top: 0,
            leading: 20,
            bottom: 0,
            trailing: 22
        )
        replaceConfiguration.baseForegroundColor = AppTheme.primaryText
        replaceConfiguration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer {
            incoming in
            var outgoing = incoming
            outgoing.font = AppTheme.roundedFont(size: 17, weight: .regular)
            return outgoing
        }
        replaceButton.configuration = replaceConfiguration
        replaceButton.backgroundColor = AppTheme.fieldBackground
        replaceButton.layer.borderColor = AppTheme.fieldBorder.cgColor
        replaceButton.layer.borderWidth = 1.5
        replaceButton.layer.cornerRadius = 22
        deleteButton.setImage(
            UIImage(named: "cover_photo_remove")?.withRenderingMode(.alwaysOriginal),
            for: .normal
        )
        deleteButton.imageView?.contentMode = .scaleAspectFit
        actionStack.addArrangedSubview(replaceButton)
        actionStack.addArrangedSubview(UIView())
        actionStack.addArrangedSubview(deleteButton)
        actionStack.axis = .horizontal
        actionStack.alignment = .center
        selectedStack.axis = .vertical
        selectedStack.alignment = .fill
        selectedStack.spacing = 16
        selectedStack.addArrangedSubview(imageView)
        selectedStack.addArrangedSubview(actionStack)
        selectedStack.isHidden = true
        rootStack.addArrangedSubview(selectedStack)

        rootStack.snp.makeConstraints { $0.edges.equalToSuperview() }
        emptyStack.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.leading.greaterThanOrEqualToSuperview().offset(20)
            make.trailing.lessThanOrEqualToSuperview().offset(-20)
        }
        emptyContentView.snp.makeConstraints { make in
            make.height.equalTo(emptyContentView.snp.width)
                .multipliedBy(0.6)
        }
        addPhotoButton.snp.makeConstraints { $0.edges.equalToSuperview() }
        imageView.snp.makeConstraints { make in
            make.height.equalTo(imageView.snp.width).multipliedBy(0.6)
        }
        replaceButton.snp.makeConstraints { $0.height.equalTo(44) }
        deleteButton.snp.makeConstraints { $0.width.height.equalTo(44) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(state: CreatePlanPhotoState) {
        switch state {
        case .empty, .tooLarge:
            titleLabel.text = "Agregar foto de portada"
            titleLabel.textColor = AppTheme.primaryText
        case .preparing:
            titleLabel.text = "Preparando foto…"
            titleLabel.textColor = AppTheme.secondaryText
        case .ready:
            break
        }
        let hasImage = state == .ready && imageView.image != nil
        emptyContentView.isHidden = hasImage
        selectedStack.isHidden = !hasImage
    }

    func updateImage(_ image: UIImage?) {
        imageView.image = image
    }
}

private final class CreatePlanPhotoPlaceholderIconView: UIView {
    private let outlineLayer = CAShapeLayer()
    private let detailLayer = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        [outlineLayer, detailLayer].forEach { layer in
            layer.fillColor = UIColor.clear.cgColor
            layer.strokeColor = AppTheme.accent.cgColor
            layer.lineWidth = 2.5
            layer.lineCap = .round
            layer.lineJoin = .round
            self.layer.addSublayer(layer)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let outline = UIBezierPath(
            roundedRect: bounds.insetBy(dx: 2, dy: 4),
            cornerRadius: 4
        )
        let details = UIBezierPath()
        details.move(to: CGPoint(x: bounds.minX + 5, y: bounds.maxY - 9))
        details.addLine(to: CGPoint(x: bounds.midX - 3, y: bounds.midY + 1))
        details.addLine(to: CGPoint(x: bounds.midX + 3, y: bounds.midY + 7))
        details.addLine(to: CGPoint(x: bounds.maxX - 5, y: bounds.midY - 1))
        details.append(
            UIBezierPath(
                ovalIn: CGRect(x: bounds.minX + 8, y: bounds.minY + 8, width: 5, height: 5)
            )
        )
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        outlineLayer.frame = bounds
        outlineLayer.path = outline.cgPath
        detailLayer.frame = bounds
        detailLayer.path = details.cgPath
        CATransaction.commit()
    }
}

private final class CreatePlanEmptyCoverView: UIView {
    private let dashedBorder = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(red: 0.20, green: 0.15, blue: 0.19, alpha: 1)
        layer.cornerRadius = 22
        layer.masksToBounds = true
        dashedBorder.strokeColor = AppTheme.accent.withAlphaComponent(0.48).cgColor
        dashedBorder.fillColor = UIColor.clear.cgColor
        dashedBorder.lineDashPattern = [4, 3]
        dashedBorder.lineWidth = 1.5
        layer.addSublayer(dashedBorder)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dashedBorder.frame = bounds
        dashedBorder.path = UIBezierPath(
            roundedRect: dashedBorder.bounds.insetBy(dx: 1, dy: 1),
            cornerRadius: 21
        ).cgPath
        CATransaction.commit()
    }
}

private final class CreatePlanPickerContainer: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = AppTheme.fieldBackground
        layer.cornerRadius = 20
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func embed(_ view: UIView) {
        addSubview(view)
        view.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(12)
        }
    }
}
