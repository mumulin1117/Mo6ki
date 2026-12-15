import RxCocoa
import RxSwift
import SnapKit
import UIKit

final class InvitationPlanDetailContentView: UIView {
    private let imageLoader: RemoteImageLoading
    private let coverDisposable = SerialDisposable()
    private let rootStack = UIStackView()
    private let statusLabel = InvitationInsetLabel()
    private let titleLabel = InvitationPlanDetailContentView.makeLabel(size: 34, weight: .bold)
    private let coverImageView: UIImageView = {
        let view = UIImageView()
        view.backgroundColor = AppTheme.fieldBackground
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.layer.cornerRadius = 22
        return view
    }()
    private let hostAvatar = InvitationRemoteImageView()
    private let hostLabel = InvitationPlanDetailContentView.makeLabel(size: 20, weight: .regular)
    private let dateValueLabel = InvitationPlanDetailContentView.makeLabel(size: 20, weight: .regular)
    private let dateCaptionLabel = InvitationPlanDetailContentView.makeLabel(
        size: 15,
        weight: .regular,
        color: AppTheme.secondaryText
    )
    private let areaLabel = InvitationPlanDetailContentView.makeLabel(size: 23, weight: .bold)
    private let priceLabel = InvitationPlanDetailContentView.makeLabel(
        size: 17,
        weight: .regular,
        color: AppTheme.secondaryText
    )
    private let venueLabel = InvitationPlanDetailContentView.makeLabel(
        size: 15,
        weight: .regular,
        color: AppTheme.secondaryText
    )
    private let invitedAvatars = UIStackView()
    private let acceptButton = GradientButton(
        title: "Aceptar invitación",
        icon: UIImage(named: "action_checkmark")?
            .withRenderingMode(.alwaysOriginal),
        iconPlacement: .trailing
    )
    private let declineButton = UIButton(type: .system)
    private let planCard = UIView()
    private let attendanceCard = UIView()
    private let acceptedCancelButton = UIButton(type: .system)

    var acceptTap: Observable<Void> { acceptButton.rx.tap.asObservable() }
    var declineTap: Observable<Void> {
        Observable.merge(
            declineButton.rx.tap.asObservable(),
            acceptedCancelButton.rx.tap.asObservable()
        )
    }

    init(imageLoader: RemoteImageLoading) {
        self.imageLoader = imageLoader
        super.init(frame: .zero)
        configureAppearance()
        buildViewHierarchy()
        makeConstraints()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    deinit {
        coverDisposable.dispose()
    }

    func update(content: PlanDetailContent) {
        statusLabel.text = content.statusText
        titleLabel.text = content.planTitle
        dateValueLabel.text = content.dateTimeText
        dateCaptionLabel.text = "Hora local en \(content.cityText)"
        areaLabel.text = content.areaText
        priceLabel.text = "Comida \(content.priceText)"
        venueLabel.text = content.venueName ?? "Restaurante aún no seleccionado"

        if let host = content.people.first(where: \.isHost) {
            hostLabel.text = "Organizada por \(host.name)"
            hostAvatar.update(url: host.avatarURL, imageLoader: imageLoader)
        } else {
            hostLabel.text = "Cena organizada"
            hostAvatar.update(url: nil, imageLoader: imageLoader)
        }

        updateInvitedPeople(content.people)
        updateImage(content.coverImageURL)

        let isPending = content.state == .invitationPending
        let isAccepted = content.state == .invitationAccepted
        attendanceCard.isHidden = !isAccepted
        acceptedCancelButton.isHidden = !isAccepted
        acceptButton.isHidden = isAccepted
        declineButton.isHidden = !isPending
    }

    private func configureAppearance() {
        rootStack.axis = .vertical
        rootStack.alignment = .fill
        rootStack.spacing = 20

        statusLabel.textInsets = UIEdgeInsets(top: 8, left: 13, bottom: 8, right: 13)
        statusLabel.font = AppTheme.roundedFont(size: 16, weight: .regular)
        statusLabel.textColor = AppTheme.accent
        statusLabel.backgroundColor = UIColor(red: 0.23, green: 0.15, blue: 0.19, alpha: 1)
        statusLabel.layer.cornerRadius = 18
        statusLabel.layer.borderWidth = 1
        statusLabel.layer.borderColor = AppTheme.accent.withAlphaComponent(0.35).cgColor
        statusLabel.clipsToBounds = true
        statusLabel.setContentHuggingPriority(.required, for: .horizontal)

        hostAvatar.layer.cornerRadius = 24
        hostAvatar.clipsToBounds = true

        invitedAvatars.axis = .horizontal
        invitedAvatars.alignment = .center
        invitedAvatars.spacing = -8

        declineButton.setTitle("Rechazar invitación", for: .normal)
        acceptedCancelButton.setTitle("Cancelar asistencia", for: .normal)
        [declineButton, acceptedCancelButton].forEach { button in
            button.setTitleColor(AppTheme.secondaryText, for: .normal)
            button.titleLabel?.font = AppTheme.roundedFont(size: 17, weight: .regular)
            button.contentEdgeInsets = UIEdgeInsets(top: 10, left: 16, bottom: 10, right: 16)
        }

        planCard.backgroundColor = AppTheme.fieldBackground
        planCard.layer.cornerRadius = 22
        attendanceCard.backgroundColor = AppTheme.fieldBackground
        attendanceCard.layer.cornerRadius = 22
    }

    private func buildViewHierarchy() {
        addSubview(rootStack)

        let statusRow = UIStackView(arrangedSubviews: [statusLabel, UIView()])
        statusRow.axis = .horizontal
        statusRow.alignment = .center
        rootStack.addArrangedSubview(statusRow)
        rootStack.addArrangedSubview(titleLabel)
        rootStack.addArrangedSubview(coverImageView)

        let hostRow = UIStackView(arrangedSubviews: [hostAvatar, hostLabel, UIView()])
        hostRow.axis = .horizontal
        hostRow.alignment = .center
        hostRow.spacing = 14
        rootStack.addArrangedSubview(hostRow)
        hostAvatar.snp.makeConstraints { $0.width.height.equalTo(48) }

        let dateTitle = Self.makeLabel(size: 20, weight: .semibold)
        dateTitle.text = "Fecha y hora"
        rootStack.addArrangedSubview(dateTitle)

        let calendarIcon = UIImageView(
            image: UIImage(named: "discover_calendar")?.withRenderingMode(.alwaysOriginal)
        )
        calendarIcon.contentMode = .scaleAspectFit
        calendarIcon.snp.makeConstraints { $0.width.height.equalTo(24) }
        let dateLabels = UIStackView(arrangedSubviews: [dateValueLabel, dateCaptionLabel])
        dateLabels.axis = .vertical
        dateLabels.spacing = 4
        let dateRow = UIStackView(arrangedSubviews: [calendarIcon, dateLabels])
        dateRow.axis = .horizontal
        dateRow.alignment = .center
        dateRow.spacing = 16
        dateRow.isLayoutMarginsRelativeArrangement = true
        dateRow.layoutMargins = UIEdgeInsets(top: 8, left: 2, bottom: 8, right: 0)
        rootStack.addArrangedSubview(dateRow)
        rootStack.addArrangedSubview(Self.makeDivider())

        let eyebrow = Self.makeLabel(size: 14, weight: .bold, color: AppTheme.accent)
        eyebrow.attributedText = NSAttributedString(
            string: "EL PLAN",
            attributes: [.kern: 2.5]
        )
        let planStack = UIStackView(arrangedSubviews: [eyebrow, areaLabel, priceLabel, venueLabel])
        planStack.axis = .vertical
        planStack.alignment = .fill
        planStack.spacing = 12
        planCard.addSubview(planStack)
        planStack.snp.makeConstraints { $0.edges.equalToSuperview().inset(22) }
        rootStack.addArrangedSubview(planCard)

        let invitedTitle = Self.makeLabel(size: 20, weight: .semibold)
        invitedTitle.text = "Amistades invitadas"
        rootStack.addArrangedSubview(invitedTitle)
        let avatarsRow = UIStackView(arrangedSubviews: [invitedAvatars, UIView()])
        avatarsRow.axis = .horizontal
        avatarsRow.alignment = .center
        rootStack.addArrangedSubview(avatarsRow)

        configureAttendanceCard()
        rootStack.addArrangedSubview(attendanceCard)
        rootStack.addArrangedSubview(acceptButton)
        rootStack.addArrangedSubview(declineButton)
        rootStack.addArrangedSubview(acceptedCancelButton)
    }

    private func makeConstraints() {
        rootStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(UIEdgeInsets(top: 24, left: 22, bottom: 28, right: 22))
        }
        coverImageView.snp.makeConstraints { make in
            make.height.equalTo(coverImageView.snp.width).multipliedBy(0.59)
        }
    }

    private func configureAttendanceCard() {
        let icon = UIImageView(
            image: UIImage(named: "action_checkmark")?
                .withRenderingMode(.alwaysOriginal)
        )
        icon.contentMode = .scaleAspectFit
        icon.snp.makeConstraints { $0.width.height.equalTo(24) }

        let title = Self.makeLabel(size: 17, weight: .regular, color: AppTheme.secondaryText)
        title.text = "Asistirás"
        let subtitle = Self.makeLabel(size: 15, weight: .regular, color: AppTheme.secondaryText)
        subtitle.text = "Tu asistencia está confirmada."
        let labels = UIStackView(arrangedSubviews: [title, subtitle])
        labels.axis = .vertical
        labels.spacing = 8
        let row = UIStackView(arrangedSubviews: [icon, labels])
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 14
        attendanceCard.addSubview(row)
        row.snp.makeConstraints { $0.edges.equalToSuperview().inset(20) }
        attendanceCard.isHidden = true
    }

    private func updateInvitedPeople(_ people: [PlanDetailPersonContent]) {
        invitedAvatars.arrangedSubviews.forEach {
            invitedAvatars.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        for person in people.prefix(5) {
            let avatar = InvitationRemoteImageView()
            avatar.layer.cornerRadius = 24
            avatar.layer.borderWidth = 3
            avatar.layer.borderColor = AppTheme.fieldBackground.cgColor
            avatar.clipsToBounds = true
            avatar.update(url: person.avatarURL, imageLoader: imageLoader)
            avatar.snp.makeConstraints { $0.width.height.equalTo(48) }
            invitedAvatars.addArrangedSubview(avatar)
        }
    }

    private func updateImage(_ url: URL?) {
        coverImageView.image = nil
        guard let url else {
            coverDisposable.disposable = Disposables.create()
            return
        }
        coverDisposable.disposable = imageLoader.loadImage(from: url)
            .subscribe(with: self, onSuccess: { owner, image in
                owner.coverImageView.image = image
            })
    }

    private static func makeLabel(
        size: CGFloat,
        weight: UIFont.Weight,
        color: UIColor = AppTheme.primaryText
    ) -> UILabel {
        let label = UILabel()
        label.font = AppTheme.roundedFont(size: size, weight: weight)
        label.textColor = color
        label.numberOfLines = 0
        return label
    }

    private static func makeDivider() -> UIView {
        let view = UIView()
        view.backgroundColor = AppTheme.fieldBorder.withAlphaComponent(0.65)
        view.snp.makeConstraints { $0.height.equalTo(1) }
        return view
    }
}

private final class InvitationRemoteImageView: UIImageView {
    private let imageDisposable = SerialDisposable()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentMode = .scaleAspectFill
        backgroundColor = AppTheme.fieldBackground
    }

    convenience init() {
        self.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    deinit {
        imageDisposable.dispose()
    }

    func update(url: URL?, imageLoader: RemoteImageLoading) {
        image = UIImage(named: "tab_you_normal")?.withRenderingMode(.alwaysOriginal)
        guard let url else {
            imageDisposable.disposable = Disposables.create()
            return
        }
        imageDisposable.disposable = imageLoader.loadImage(from: url)
            .subscribe(with: self, onSuccess: { owner, image in
                owner.image = image
            })
    }
}

private final class InvitationInsetLabel: UILabel {
    var textInsets = UIEdgeInsets.zero {
        didSet { invalidateIntrinsicContentSize() }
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
