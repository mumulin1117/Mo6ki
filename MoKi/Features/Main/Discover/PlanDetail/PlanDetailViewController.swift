import UIKit
import SnapKit
import RxCocoa
import RxSwift

protocol PlanDetailCoordinating: AnyObject {
    func showPlanConfirmation(
        _ content: PlanDetailConfirmationContent,
        onConfirm: @escaping (PlanDetailConfirmedAction) -> Void
    )
    func showIcebreakers()
    func showPlanReportConcern(planID: UUID)
}

final class PlanDetailViewController: BaseViewController<PlanDetailViewModel> {
    private weak var coordinator: PlanDetailCoordinating?
    private let loadAction = PublishRelay<Void>()
    private let primaryAction = PublishRelay<Void>()
    private let secondaryAction = PublishRelay<Void>()
    private let cancelAction = PublishRelay<Void>()
    private let helpAction = PublishRelay<Void>()
    private let feedbackAction = PublishRelay<Void>()
    private let reportAction = PublishRelay<Void>()
    private let confirmedAction = PublishRelay<PlanDetailConfirmedAction>()

    private let scrollView: UIScrollView = {
        let view = UIScrollView()
        view.alwaysBounceVertical = true
        view.showsVerticalScrollIndicator = false
        return view
    }()
    private let contentView = UIView()
    private let detailStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        return stack
    }()
    private let hostView: HostPlanDetailView
    private let memberView: MemberPlanDetailContentView
    private let invitationView: InvitationPlanDetailContentView
    private let loadingIndicator: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .large)
        view.color = AppTheme.primaryText
        view.hidesWhenStopped = true
        return view
    }()

    init(
        viewModel: PlanDetailViewModel,
        imageLoader: RemoteImageLoading,
        coordinator: PlanDetailCoordinating
    ) {
        self.coordinator = coordinator
        hostView = HostPlanDetailView(imageLoader: imageLoader)
        memberView = MemberPlanDetailContentView(imageLoader: imageLoader)
        invitationView = InvitationPlanDetailContentView(imageLoader: imageLoader)
        super.init(viewModel: viewModel)
    }

    override func configureAppearance() {
        view.backgroundColor = AppTheme.background
        navigationItem.largeTitleDisplayMode = .never
    }

    override func buildViewHierarchy() {
        view.addSubview(scrollView)
        scrollView.addSubview(contentView)
        contentView.addSubview(detailStack)
        hostView.isHidden = true
        memberView.isHidden = true
        invitationView.isHidden = true
        detailStack.addArrangedSubview(hostView)
        detailStack.addArrangedSubview(memberView)
        detailStack.addArrangedSubview(invitationView)
        view.addSubview(loadingIndicator)
    }

    override func makeConstraints() {
        scrollView.snp.makeConstraints { make in
            make.edges.equalTo(view.safeAreaLayoutGuide)
        }
        contentView.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide)
            make.width.equalTo(scrollView.frameLayoutGuide)
        }
        detailStack.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        loadingIndicator.snp.makeConstraints { make in
            make.center.equalToSuperview()
        }
    }

    override func bindViewModel() {
        Observable.merge(
            hostView.primaryTap,
            memberView.primaryTap,
            invitationView.acceptTap
        )
            .bind(to: primaryAction)
            .disposed(by: disposeBag)
        memberView.secondaryTap
            .bind(to: secondaryAction)
            .disposed(by: disposeBag)
        memberView.cancelTap
            .bind(to: cancelAction)
            .disposed(by: disposeBag)
        invitationView.declineTap
            .bind(to: cancelAction)
            .disposed(by: disposeBag)
        memberView.helpTap
            .bind(to: helpAction)
            .disposed(by: disposeBag)
        memberView.feedbackTap
            .bind(to: feedbackAction)
            .disposed(by: disposeBag)
        memberView.reportTap
            .bind(to: reportAction)
            .disposed(by: disposeBag)

        let output = viewModel.transform(
            input: .init(
                load: loadAction.asObservable(),
                primaryTapped: primaryAction.asObservable(),
                secondaryTapped: secondaryAction.asObservable(),
                cancelTapped: cancelAction.asObservable(),
                helpTapped: helpAction.asObservable(),
                feedbackTapped: feedbackAction.asObservable(),
                reportTapped: reportAction.asObservable(),
                confirmedAction: confirmedAction.asObservable()
            )
        )

        output.content
            .compactMap { $0 }
            .drive(with: self, onNext: { owner, content in
                owner.navigationItem.title = content.navigationTitle
                let showsHostView = content.state == .hostManaging
                let showsInvitationView: Bool
                switch content.state {
                case .invitationPending, .invitationAccepted, .invitationDeclined:
                    showsInvitationView = true
                default:
                    showsInvitationView = false
                }
                owner.hostView.isHidden = !showsHostView
                owner.invitationView.isHidden = !showsInvitationView
                owner.memberView.isHidden = showsHostView || showsInvitationView
                if showsHostView {
                    owner.hostView.update(content: content)
                } else if showsInvitationView {
                    owner.invitationView.update(content: content)
                } else {
                    owner.memberView.update(content: content)
                }
            })
            .disposed(by: disposeBag)
        output.isLoading
            .drive(loadingIndicator.rx.isAnimating)
            .disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self, onNext: { owner, message in
                owner.showError(title: "No se pudo cargar la cena", message: message)
            })
            .disposed(by: disposeBag)
        output.toastMessage
            .emit(with: self, onNext: { owner, message in
                owner.showToast(message: message)
            })
            .disposed(by: disposeBag)
        output.confirmation
            .emit(with: self, onNext: { owner, confirmation in
                owner.coordinator?.showPlanConfirmation(confirmation) { [weak owner] action in
                    guard let owner = owner else { return }
                    owner.confirmedAction.accept(action)
                }
            })
            .disposed(by: disposeBag)
        output.route
            .emit(with: self, onNext: { owner, route in
                switch route {
                case .icebreakers:
                    owner.coordinator?.showIcebreakers()
                case let .reportConcern(planID):
                    owner.coordinator?.showPlanReportConcern(planID: planID)
                }
            })
            .disposed(by: disposeBag)

        loadAction.accept(())
    }
}

private final class HostPlanDetailView: UIView {
    private let imageLoader: RemoteImageLoading
    private let imageDisposable = SerialDisposable()
    private let rootStack = UIStackView()
    private let statusLabel = PlanDetailUI.makePillLabel()
    private let titleLabel = PlanDetailUI.makeLabel(size: 34, weight: .bold)
    private let heroImageView = PlanDetailUI.makeHeroImageView()
    private let hostAvatar = PlanDetailRemoteImageView()
    private let hostLabel = PlanDetailUI.makeLabel(size: 20, weight: .regular)
    private let dateValueLabel = PlanDetailUI.makeLabel(size: 20, weight: .regular)
    private let dateCaptionLabel = PlanDetailUI.makeLabel(
        size: 15,
        weight: .regular,
        color: AppTheme.secondaryText
    )
    private let areaLabel = PlanDetailUI.makeLabel(size: 23, weight: .bold)
    private let priceLabel = PlanDetailUI.makeLabel(
        size: 17,
        weight: .regular,
        color: AppTheme.secondaryText
    )
    private let venueLabel = PlanDetailUI.makeLabel(
        size: 15,
        weight: .regular,
        color: AppTheme.secondaryText
    )
    private let reservationLabel = PlanDetailUI.makePillLabel()
    private let invitedStack = UIStackView()
    private let restaurantValueLabel = PlanDetailUI.makeLabel(size: 17, weight: .regular)
    private let primaryButton = GradientButton(
        title: "Marcar restaurante como reservado",
        icon: UIImage(named: "right_arrow_icon")?.withRenderingMode(.alwaysOriginal),
        iconPlacement: .trailing
    )

    var primaryTap: Observable<Void> { primaryButton.rx.tap.asObservable() }

    init(imageLoader: RemoteImageLoading) {
        self.imageLoader = imageLoader
        super.init(frame: .zero)
        configure()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }

    func update(content: PlanDetailContent) {
        statusLabel.text = content.statusText
        titleLabel.text = content.planTitle
        dateValueLabel.text = content.dateTimeText
        dateCaptionLabel.text = "Hora local en \(content.locationText.split(separator: ",").last?.trimmingCharacters(in: .whitespaces) ?? content.locationText)"
        areaLabel.text = content.locationText.split(separator: ",").first.map(String.init)
        priceLabel.text = "Comida \(content.priceText)"
        venueLabel.text = [content.venueName, content.venueAddress]
            .compactMap { $0 }
            .joined(separator: " · ")
        reservationLabel.text = content.restaurantStatusText
        restaurantValueLabel.text = content.venueName
        primaryButton.update(
            title: content.primaryActionTitle ?? "Marcar restaurante como reservado",
            icon: UIImage(named: "right_arrow_icon")?.withRenderingMode(.alwaysOriginal)
        )
        primaryButton.isHidden = content.primaryActionTitle == nil
        primaryButton.isEnabled = content.canMarkRestaurantBooked
            || content.canCheckIn
            || (content.canFinish && content.primaryActionTitle == "Finalizar cena")
        updateImage(content.coverImageURL)
        updatePeople(content.people)
    }

    private func configure() {
        rootStack.axis = .vertical
        rootStack.alignment = .fill
        rootStack.spacing = 18
        addSubview(rootStack)
        rootStack.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview().inset(24)
            make.leading.trailing.equalToSuperview().inset(24)
        }

        rootStack.addArrangedSubview(statusLabel)
        rootStack.addArrangedSubview(titleLabel)
        rootStack.addArrangedSubview(heroImageView)
        heroImageView.snp.makeConstraints { $0.height.equalTo(heroImageView.snp.width).multipliedBy(0.62) }
        rootStack.setCustomSpacing(24, after: heroImageView)

        hostAvatar.imageLoader = imageLoader
        hostAvatar.layer.cornerRadius = 22
        hostAvatar.clipsToBounds = true
        hostAvatar.snp.makeConstraints { $0.width.height.equalTo(44) }
        let hostRow = UIStackView(arrangedSubviews: [hostAvatar, hostLabel, UIView()])
        hostRow.axis = .horizontal
        hostRow.alignment = .center
        hostRow.spacing = 12
        hostLabel.text = "Organizada por ti"
        rootStack.addArrangedSubview(hostRow)

        rootStack.addArrangedSubview(PlanDetailUI.makeSectionTitle("Fecha y hora"))
        let dateTextStack = UIStackView(arrangedSubviews: [dateValueLabel, dateCaptionLabel])
        dateTextStack.axis = .vertical
        dateTextStack.spacing = 6
        let dateRow = PlanDetailUI.makeIconRow(
            assetName: "discover_calendar",
            content: dateTextStack
        )
        rootStack.addArrangedSubview(dateRow)
        rootStack.addArrangedSubview(PlanDetailUI.makeDivider())

        let planEyebrow = PlanDetailUI.makeLabel(size: 15, weight: .bold, color: AppTheme.accent)
        planEyebrow.text = "EL PLAN"
        let planStack = UIStackView(
            arrangedSubviews: [planEyebrow, areaLabel, priceLabel, venueLabel, reservationLabel]
        )
        planStack.axis = .vertical
        planStack.alignment = .leading
        planStack.spacing = 13
        planStack.isLayoutMarginsRelativeArrangement = true
        planStack.layoutMargins = UIEdgeInsets(top: 24, left: 22, bottom: 24, right: 22)
        planStack.backgroundColor = AppTheme.fieldBackground
        planStack.layer.cornerRadius = 24
        rootStack.addArrangedSubview(planStack)

        rootStack.addArrangedSubview(PlanDetailUI.makeSectionTitle("Amistades invitadas"))
        invitedStack.axis = .horizontal
        invitedStack.alignment = .center
        invitedStack.spacing = -8
        rootStack.addArrangedSubview(invitedStack)

        let restaurantLabel = PlanDetailUI.makeLabel(
            size: 17,
            weight: .regular,
            color: AppTheme.secondaryText
        )
        restaurantLabel.text = "Restaurante"
        rootStack.addArrangedSubview(restaurantLabel)
        let restaurantField = UIView()
        restaurantField.backgroundColor = AppTheme.fieldBackground
        restaurantField.layer.cornerRadius = 15
        restaurantField.layer.borderWidth = 1
        restaurantField.layer.borderColor = AppTheme.fieldBorder.cgColor
        restaurantField.addSubview(restaurantValueLabel)
        restaurantValueLabel.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(18)
        }
        rootStack.addArrangedSubview(restaurantField)
        rootStack.addArrangedSubview(primaryButton)
        let note = PlanDetailUI.makeLabel(
            size: 14,
            weight: .regular,
            color: AppTheme.secondaryText
        )
        note.numberOfLines = 0
        note.text = "Las respuestas se actualizan cuando contestan tus amistades. Los cambios pueden requerir que todos confirmen de nuevo."
        rootStack.addArrangedSubview(note)
    }

    private func updatePeople(_ people: [PlanDetailPersonContent]) {
        invitedStack.arrangedSubviews.forEach {
            invitedStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        let invited = people.filter { !$0.isViewer }
        for person in invited {
            let avatar = PlanDetailRemoteImageView()
            avatar.imageLoader = imageLoader
            avatar.update(url: person.avatarURL)
            avatar.layer.cornerRadius = 22
            avatar.clipsToBounds = true
            avatar.layer.borderWidth = 2
            avatar.layer.borderColor = AppTheme.background.cgColor
            avatar.snp.makeConstraints { $0.width.height.equalTo(44) }
            invitedStack.addArrangedSubview(avatar)
        }
        invitedStack.addArrangedSubview(UIView())
        if let host = people.first(where: { $0.isViewer }) {
            hostAvatar.update(url: host.avatarURL)
        }
    }

    private func updateImage(_ url: URL?) {
        heroImageView.image = nil
        guard let url else {
            imageDisposable.disposable = Disposables.create()
            return
        }
        imageDisposable.disposable = imageLoader.loadImage(from: url)
            .subscribe(with: self, onSuccess: { owner, image in
                owner.heroImageView.image = image
            })
    }
}

private final class MemberPlanDetailView: UIView {
    private let imageLoader: RemoteImageLoading
    private let imageDisposable = SerialDisposable()
    private let rootStack = UIStackView()
    private let heroView = UIView()
    private let heroImageView = PlanDetailUI.makeHeroImageView()
    private let statusLabel = PlanDetailUI.makeHeroStatusPillLabel()
    private let eyebrowLabel = PlanDetailUI.makeLabel(size: 14, weight: .bold, color: AppTheme.accent)
    private let heroTitleLabel = PlanDetailUI.makeLabel(size: 36, weight: .bold)
    private let heroSubtitleLabel = PlanDetailUI.makeLabel(size: 17, weight: .regular)
    private let summaryLabel = PlanDetailUI.makeLabel(size: 17, weight: .regular)
    private let priceLabel = PlanDetailUI.makeLabel(size: 17, weight: .regular)
    private let messageLabel = PlanDetailUI.makeLabel(size: 19, weight: .regular)
    private let peopleStack = UIStackView()
    private let primaryButton = GradientButton(
        title: "Unirme a la cena",
        icon: UIImage(named: "right_arrow_icon")?.withRenderingMode(.alwaysOriginal),
        iconPlacement: .trailing
    )
    private let secondaryButton = UIButton(type: .system)
    private let cancelButton = UIButton(type: .system)
    private let helpButton = UIButton(type: .system)
    private let feedbackButton = UIButton(type: .system)
    private let reportButton = UIButton(type: .system)

    var primaryTap: Observable<Void> { primaryButton.rx.tap.asObservable() }
    var secondaryTap: Observable<Void> { secondaryButton.rx.tap.asObservable() }
    var cancelTap: Observable<Void> { cancelButton.rx.tap.asObservable() }
    var helpTap: Observable<Void> { helpButton.rx.tap.asObservable() }
    var feedbackTap: Observable<Void> { feedbackButton.rx.tap.asObservable() }
    var reportTap: Observable<Void> { reportButton.rx.tap.asObservable() }

    init(imageLoader: RemoteImageLoading) {
        self.imageLoader = imageLoader
        super.init(frame: .zero)
        configure()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }

    func update(content: PlanDetailContent) {
        statusLabel.text = content.statusText
        eyebrowLabel.text = content.eyebrow
        heroTitleLabel.text = content.heroTitle
        heroSubtitleLabel.text = content.heroSubtitle
        summaryLabel.text = content.capacityText
        priceLabel.attributedText = Self.makePriceText(content.priceText)
        messageLabel.text = message(for: content)
        messageLabel.isHidden = messageLabel.text?.isEmpty != false
        primaryButton.update(
            title: content.primaryActionTitle ?? "",
            icon: UIImage(named: "right_arrow_icon")?.withRenderingMode(.alwaysOriginal)
        )
        primaryButton.isHidden = content.primaryActionTitle == nil
        secondaryButton.setTitle(content.secondaryActionTitle, for: .normal)
        secondaryButton.isHidden = content.secondaryActionTitle == nil
        secondaryButton.isEnabled = content.secondaryActionTitle != "Finalizar cena" || content.canFinish
        cancelButton.isHidden = !content.showsCancel
        feedbackButton.isHidden = content.state != .completed
        reportButton.isHidden = content.state != .completed
        updateImage(content.coverImageURL)
        updatePeople(content.people, state: content.state)
    }

    private func configure() {
        rootStack.axis = .vertical
        rootStack.alignment = .fill
        rootStack.spacing = 18
        addSubview(rootStack)
        rootStack.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview().inset(24)
            make.leading.trailing.equalToSuperview().inset(16)
        }
        rootStack.addArrangedSubview(heroView)
        heroView.clipsToBounds = true
        heroView.layer.cornerRadius = 28
        heroView.addSubview(heroImageView)
        heroImageView.snp.makeConstraints { $0.edges.equalToSuperview() }
        let overlay = PlanDetailHeroGradientView()
        heroView.addSubview(overlay)
        overlay.snp.makeConstraints { $0.edges.equalToSuperview() }
        let locationIcon = UIImageView(
            image: UIImage(named: "plan_detail_location")?.withRenderingMode(.alwaysOriginal)
        )
        locationIcon.contentMode = .scaleAspectFit
        locationIcon.snp.makeConstraints { make in
            make.width.height.equalTo(20)
        }
        let locationRow = UIStackView(arrangedSubviews: [locationIcon, heroSubtitleLabel])
        locationRow.axis = .horizontal
        locationRow.alignment = .center
        locationRow.spacing = 10
        let heroText = UIStackView(
            arrangedSubviews: [statusLabel, UIView(), eyebrowLabel, heroTitleLabel, locationRow]
        )
        heroText.axis = .vertical
        heroText.alignment = .leading
        heroText.spacing = 8
        heroView.addSubview(heroText)
        heroText.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(20)
        }
        heroView.snp.makeConstraints {
            $0.height.equalTo(heroView.snp.width).multipliedBy(380.0 / 345.0)
        }

        let tableIcon = UIImageView(
            image: UIImage(named: "plan_detail_table")?.withRenderingMode(.alwaysOriginal)
        )
        tableIcon.contentMode = .scaleAspectFit
        tableIcon.snp.makeConstraints { make in
            make.width.height.equalTo(22)
        }
        let capacityRow = UIStackView(arrangedSubviews: [tableIcon, summaryLabel])
        capacityRow.axis = .horizontal
        capacityRow.alignment = .center
        capacityRow.spacing = 8
        let summaryRow = UIStackView(arrangedSubviews: [capacityRow, UIView(), priceLabel])
        summaryRow.axis = .horizontal
        summaryRow.alignment = .center
        summaryRow.spacing = 10
        summaryRow.isLayoutMarginsRelativeArrangement = true
        summaryRow.layoutMargins = UIEdgeInsets(top: 0, left: 8, bottom: 0, right: 8)
        rootStack.addArrangedSubview(summaryRow)
        rootStack.addArrangedSubview(PlanDetailUI.makeDivider())
        messageLabel.numberOfLines = 0
        rootStack.addArrangedSubview(messageLabel)
        peopleStack.axis = .vertical
        peopleStack.spacing = 0
        rootStack.addArrangedSubview(peopleStack)
        rootStack.addArrangedSubview(primaryButton)
        PlanDetailUI.configureOutlineButton(secondaryButton)
        rootStack.addArrangedSubview(secondaryButton)
        PlanDetailUI.configureTextButton(cancelButton, title: "Cancelar mi lugar")
        rootStack.addArrangedSubview(cancelButton)
        PlanDetailUI.configureRowButton(
            helpButton,
            title: "¿Necesitas ayuda?",
            assetName: "plan_help"
        )
        rootStack.addArrangedSubview(helpButton)
        PlanDetailUI.configureRowButton(
            feedbackButton,
            title: "Comentarios sobre esta cena",
            assetName: "chat_new_message"
        )
        rootStack.addArrangedSubview(feedbackButton)
        PlanDetailUI.configureRowButton(
            reportButton,
            title: "Reportar un problema",
            assetName: "plan_notice"
        )
        rootStack.addArrangedSubview(reportButton)
    }

    private static func makePriceText(_ text: String) -> NSAttributedString {
        let mainFont = AppTheme.roundedFont(size: 17, weight: .regular)
        let attributedText = NSMutableAttributedString(
            string: text,
            attributes: [
                .font: mainFont,
                .foregroundColor: AppTheme.primaryText
            ]
        )
        guard let suffixRange = text.range(of: "/ persona", options: .backwards) else {
            return attributedText
        }

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.minimumLineHeight = 19.5
        paragraphStyle.maximumLineHeight = 19.5
        attributedText.addAttributes(
            [
                .font: AppTheme.roundedFont(size: 13, weight: .regular),
                .foregroundColor: UIColor(
                    red: 201 / 255,
                    green: 192 / 255,
                    blue: 198 / 255,
                    alpha: 1
                ),
                .paragraphStyle: paragraphStyle,
                .baselineOffset: 1.5
            ],
            range: NSRange(suffixRange, in: text)
        )
        return attributedText
    }

    private func updatePeople(
        _ people: [PlanDetailPersonContent],
        state: PlanDetailDisplayState
    ) {
        peopleStack.arrangedSubviews.forEach {
            peopleStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        for person in people {
            let row = PlanDetailPersonRow(imageLoader: imageLoader)
            row.update(person: person, completed: state == .completed)
            peopleStack.addArrangedSubview(row)
        }
    }

    private func message(for content: PlanDetailContent) -> String {
        switch content.state {
        case .joinable:
            return "Quiénes se unen"
        case .invitationPending, .invitationAccepted, .invitationDeclined:
            return ""
        case .matching:
            return "La buena compañía requiere un poco de cuidado.\n\nEstamos formando tu mesa según la disponibilidad, el presupuesto y las preferencias."
        case .confirmed, .attendanceConfirmed, .checkedIn:
            return content.venueName.map { "Tu restaurante\n\n\($0)\n\(content.venueAddress ?? "")" } ?? ""
        case .completed:
            return "Mantén la conversación.\n\nUna buena cena es solo el comienzo."
        case .hostManaging:
            return ""
        }
    }

    private func updateImage(_ url: URL?) {
        heroImageView.image = nil
        guard let url else {
            imageDisposable.disposable = Disposables.create()
            return
        }
        imageDisposable.disposable = imageLoader.loadImage(from: url)
            .subscribe(with: self, onSuccess: { owner, image in
                owner.heroImageView.image = image
            })
    }
}

private final class PlanDetailPersonRow: UIView {
    private let avatar = PlanDetailRemoteImageView()
    private let nameLabel = PlanDetailUI.makeLabel(size: 17, weight: .semibold)
    private let subtitleLabel = PlanDetailUI.makeLabel(
        size: 14,
        weight: .regular,
        color: AppTheme.secondaryText
    )

    init(imageLoader: RemoteImageLoading) {
        super.init(frame: .zero)
        avatar.imageLoader = imageLoader
        avatar.layer.cornerRadius = 24
        avatar.clipsToBounds = true
        let labels = UIStackView(arrangedSubviews: [nameLabel, subtitleLabel])
        labels.axis = .vertical
        labels.spacing = 4
        let stack = UIStackView(arrangedSubviews: [avatar, labels])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 14
        addSubview(stack)
        stack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(UIEdgeInsets(top: 12, left: 0, bottom: 12, right: 0))
        }
        avatar.snp.makeConstraints { $0.width.height.equalTo(48) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }

    func update(person: PlanDetailPersonContent, completed: Bool) {
        nameLabel.text = person.name
        subtitleLabel.text = person.subtitle
        avatar.update(url: person.avatarURL)
    }
}

private final class PlanDetailRemoteImageView: UIImageView {
    weak var imageLoader: RemoteImageLoading?
    private let imageDisposable = SerialDisposable()

    init() {
        super.init(frame: .zero)
        contentMode = .scaleAspectFill
        backgroundColor = AppTheme.fieldBackground
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }

    func update(url: URL?) {
        image = nil
        guard let imageLoader, let url else {
            imageDisposable.disposable = Disposables.create()
            return
        }
        imageDisposable.disposable = imageLoader.loadImage(from: url)
            .subscribe(with: self, onSuccess: { owner, image in
                owner.image = image
            })
    }
}

private final class PlanDetailPillLabel: UILabel {
    var textInsets = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16) {
        didSet {
            invalidateIntrinsicContentSize()
            setNeedsDisplay()
        }
    }
    var usesCapsuleCornerRadius = false

    override func layoutSubviews() {
        super.layoutSubviews()
        guard usesCapsuleCornerRadius else { return }
        layer.cornerRadius = bounds.height / 2
    }

    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.inset(by: textInsets))
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(
            width: size.width + textInsets.left + textInsets.right,
            height: size.height + textInsets.top + textInsets.bottom
        )
    }
}

private final class PlanDetailHeroGradientView: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false

        guard let gradientLayer = layer as? CAGradientLayer else { return }
        gradientLayer.colors = [
            UIColor.black.withAlphaComponent(0.333).cgColor,
            UIColor.black.withAlphaComponent(0).cgColor,
            UIColor.black.withAlphaComponent(0.067).cgColor,
            UIColor.black.withAlphaComponent(0.733).cgColor,
            UIColor.black.withAlphaComponent(0.933).cgColor
        ]
        gradientLayer.locations = [0, 0.28, 0.43, 0.76, 1]
        gradientLayer.startPoint = CGPoint(x: 0.5, y: 0)
        gradientLayer.endPoint = CGPoint(x: 0.5, y: 1)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }
}

private enum PlanDetailUI {
    static func makeLabel(
        size: CGFloat,
        weight: UIFont.Weight,
        color: UIColor = AppTheme.primaryText
    ) -> UILabel {
        let label = UILabel()
        label.textColor = color
        label.font = AppTheme.roundedFont(size: size, weight: weight)
        label.numberOfLines = 0
        return label
    }

    static func makePillLabel() -> UILabel {
        let label = PlanDetailPillLabel()
        label.textColor = AppTheme.accent
        label.font = AppTheme.roundedFont(size: 15, weight: .regular)
        label.backgroundColor = AppTheme.accent.withAlphaComponent(0.15)
        label.layer.cornerRadius = 18
        label.clipsToBounds = true
        label.textAlignment = .center
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.snp.makeConstraints { make in
            make.height.equalTo(36)
        }
        return label
    }

    static func makeHeroStatusPillLabel() -> UILabel {
        let label = PlanDetailPillLabel()
        label.textInsets = UIEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
        label.usesCapsuleCornerRadius = true
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 17, weight: .regular)
        label.backgroundColor = UIColor(
            red: 32 / 255,
            green: 22 / 255,
            blue: 28 / 255,
            alpha: 0.7
        )
        label.layer.borderWidth = 1
        label.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        label.clipsToBounds = true
        label.textAlignment = .center
        label.setContentHuggingPriority(.required, for: .horizontal)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        return label
    }

    static func makeHeroImageView() -> UIImageView {
        let imageView = UIImageView()
        imageView.backgroundColor = AppTheme.fieldBackground
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 26
        return imageView
    }

    static func makeSectionTitle(_ title: String) -> UILabel {
        let label = makeLabel(size: 20, weight: .bold)
        label.text = title
        return label
    }

    static func makeDivider() -> UIView {
        let view = UIView()
        view.backgroundColor = AppTheme.fieldBorder.withAlphaComponent(0.65)
        view.snp.makeConstraints { $0.height.equalTo(1) }
        return view
    }

    static func makeIconRow(assetName: String, content: UIView) -> UIStackView {
        let icon = UIImageView(
            image: UIImage(named: assetName)?.withRenderingMode(.alwaysOriginal)
        )
        icon.contentMode = .scaleAspectFit
        icon.snp.makeConstraints { $0.width.height.equalTo(28) }
        let row = UIStackView(arrangedSubviews: [icon, content])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 16
        return row
    }

    static func configureOutlineButton(_ button: UIButton) {
        button.setTitleColor(AppTheme.primaryText, for: .normal)
        button.setTitleColor(AppTheme.secondaryText, for: .disabled)
        button.titleLabel?.font = AppTheme.roundedFont(size: 17, weight: .regular)
        button.layer.cornerRadius = 25
        button.layer.borderWidth = 1
        button.layer.borderColor = AppTheme.fieldBorder.cgColor
        button.contentEdgeInsets = UIEdgeInsets(top: 14, left: 18, bottom: 14, right: 18)
    }

    static func configureTextButton(_ button: UIButton, title: String) {
        button.setTitle(title, for: .normal)
        button.setTitleColor(AppTheme.accent, for: .normal)
        button.titleLabel?.font = AppTheme.roundedFont(size: 16, weight: .regular)
        button.contentEdgeInsets = UIEdgeInsets(top: 10, left: 16, bottom: 10, right: 16)
    }

    static func configureRowButton(
        _ button: UIButton,
        title: String,
        assetName: String
    ) {
        button.setTitle(title, for: .normal)
        button.setTitleColor(AppTheme.primaryText, for: .normal)
        button.titleLabel?.font = AppTheme.roundedFont(size: 17, weight: .semibold)
        button.setImage(
            UIImage(named: assetName)?.withRenderingMode(.alwaysOriginal),
            for: .normal
        )
        button.contentHorizontalAlignment = .leading
        button.configuration = nil
        button.contentEdgeInsets = UIEdgeInsets(top: 16, left: 4, bottom: 16, right: 4)
        button.imageEdgeInsets = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 12)
    }
}
