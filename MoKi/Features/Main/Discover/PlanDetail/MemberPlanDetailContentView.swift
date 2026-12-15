import UIKit
import SnapKit
import RxCocoa
import RxSwift

final class MemberPlanDetailContentView: UIView {
    private let imageLoader: RemoteImageLoading
    private let imageDisposable = SerialDisposable()
    private var coverImageURL: URL?

    private let rootStack = UIStackView()
    private let heroView = UIView()
    private let heroImageView: UIImageView = {
        let view = UIImageView()
        view.backgroundColor = AppTheme.fieldBackground
        return view
    }()
    private let statusLabel = InsetLabel()
    private let eyebrowLabel = MemberPlanDetailContentView.makeLabel(
        size: 14,
        weight: .bold,
        color: AppTheme.accent
    )
    private let heroTitleLabel = MemberPlanDetailContentView.makeLabel(size: 36, weight: .bold)
    private let heroLocationLabel = MemberPlanDetailContentView.makeLabel(
        size: 17,
        weight: .regular
    )
    private let heroDateLabel = MemberPlanDetailContentView.makeLabel(size: 17, weight: .regular)
    private let heroLocationRow = UIStackView()
    private let heroDateRow = UIStackView()
    private let summaryRow = UIStackView()
    private let summaryLabel = MemberPlanDetailContentView.makeLabel(size: 17, weight: .regular)
    private let priceLabel = MemberPlanDetailContentView.makeLabel(size: 17, weight: .regular)
    private let stateStack = UIStackView()
    private let actionHintLabel = MemberPlanDetailContentView.makeLabel(
        size: 14,
        weight: .regular,
        color: AppTheme.secondaryText
    )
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
    private let supportStack = UIStackView()
    private let feedbackTopDivider = MemberPlanDetailContentView.makeDivider()
    private let feedbackReportDivider = MemberPlanDetailContentView.makeDivider()
    private let reportHelpDivider = MemberPlanDetailContentView.makeDivider()
    private let helpBottomDivider = MemberPlanDetailContentView.makeDivider()

    var primaryTap: Observable<Void> { primaryButton.rx.tap.asObservable() }
    var secondaryTap: Observable<Void> { secondaryButton.rx.tap.asObservable() }
    var cancelTap: Observable<Void> { cancelButton.rx.tap.asObservable() }
    var helpTap: Observable<Void> { helpButton.rx.tap.asObservable() }
    var feedbackTap: Observable<Void> { feedbackButton.rx.tap.asObservable() }
    var reportTap: Observable<Void> { reportButton.rx.tap.asObservable() }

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

    func update(content: PlanDetailContent) {
        statusLabel.text = content.statusText
        eyebrowLabel.text = content.eyebrow
        let isJoinable = content.state == .joinable
        heroTitleLabel.text = isJoinable ? content.locationText : content.heroTitle
        heroLocationLabel.text = content.locationText
        heroDateLabel.text = content.dateTimeText
        heroLocationRow.isHidden = isJoinable
        heroDateRow.isHidden = !isJoinable
        summaryLabel.text = content.capacityText
        priceLabel.attributedText = Self.makePriceText(content.priceText)
        summaryRow.isHidden = isJoinable

        primaryButton.update(
            title: content.primaryActionTitle ?? "",
            icon: UIImage(named: "right_arrow_icon")?.withRenderingMode(.alwaysOriginal)
        )
        primaryButton.isHidden = content.primaryActionTitle == nil
        primaryButton.isEnabled = content.primaryActionEnabled
        primaryButton.alpha = content.primaryActionEnabled ? 1 : 0.45
        secondaryButton.setTitle(content.secondaryActionTitle, for: .normal)
        secondaryButton.isHidden = content.secondaryActionTitle == nil
        secondaryButton.isEnabled = true
        cancelButton.isHidden = !content.showsCancel
        helpButton.isHidden = true
        feedbackButton.isHidden = true
        let showsReport = !isJoinable
        reportButton.isHidden = !showsReport
        supportStack.isHidden = isJoinable
        feedbackTopDivider.isHidden = true
        feedbackReportDivider.isHidden = true
        reportHelpDivider.isHidden = true
        helpBottomDivider.isHidden = true
        actionHintLabel.text = content.actionHint
        actionHintLabel.isHidden = content.actionHint == nil

        rebuildStateContent(content)
        updateImage(content.coverImageURL)
    }

    private func configureAppearance() {
        rootStack.axis = .vertical
        rootStack.alignment = .fill
        rootStack.spacing = 18
        stateStack.axis = .vertical
        stateStack.alignment = .fill
        stateStack.spacing = 18
        supportStack.axis = .vertical
        supportStack.alignment = .fill
        supportStack.spacing = 0
        actionHintLabel.textAlignment = .center

        heroView.clipsToBounds = true
        heroView.layer.cornerRadius = 28
        heroImageView.contentMode = .scaleAspectFill
        heroImageView.clipsToBounds = true

        statusLabel.textInsets = UIEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
        statusLabel.textColor = AppTheme.primaryText
        statusLabel.font = AppTheme.roundedFont(size: 17, weight: .regular)
        statusLabel.backgroundColor = UIColor(
            red: 32 / 255,
            green: 22 / 255,
            blue: 28 / 255,
            alpha: 0.7
        )
        statusLabel.layer.borderWidth = 1
        statusLabel.layer.borderColor = UIColor.white.withAlphaComponent(0.25).cgColor
        statusLabel.clipsToBounds = true
        statusLabel.setContentHuggingPriority(.required, for: .horizontal)
        statusLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        Self.configureOutlineButton(secondaryButton)
        Self.configureTextButton(cancelButton, title: "Cancelar mi lugar")
        Self.configureHelpButton(helpButton)
        Self.configureRowButton(
            feedbackButton,
            title: "Comentarios sobre esta cena   Opcional",
            image: nil
        )
        Self.configureRowButton(
            reportButton,
            title: "Reportar un problema",
            image: UIImage(named: "plan_notice")?.withRenderingMode(.alwaysOriginal)
        )
    }

    private func buildViewHierarchy() {
        addSubview(rootStack)
        rootStack.addArrangedSubview(heroView)
        heroView.addSubview(heroImageView)
        let overlay = HeroGradientView()
        heroView.addSubview(overlay)

        let locationIcon = Self.makeImageView(named: "plan_detail_location", size: 20)
        heroLocationRow.addArrangedSubview(locationIcon)
        heroLocationRow.addArrangedSubview(heroLocationLabel)
        heroLocationRow.axis = .horizontal
        heroLocationRow.alignment = .center
        heroLocationRow.spacing = 10

        let calendarIcon = UIImageView(
            image: UIImage(named: "discover_calendar")?.withRenderingMode(.alwaysOriginal)
        )
        calendarIcon.contentMode = .scaleAspectFit
        calendarIcon.snp.makeConstraints { $0.width.height.equalTo(20) }
        heroDateRow.addArrangedSubview(calendarIcon)
        heroDateRow.addArrangedSubview(heroDateLabel)
        heroDateRow.axis = .horizontal
        heroDateRow.alignment = .center
        heroDateRow.spacing = 10

        let heroText = UIStackView(
            arrangedSubviews: [
                statusLabel,
                UIView(),
                eyebrowLabel,
                heroTitleLabel,
                heroLocationRow,
                heroDateRow
            ]
        )
        heroText.axis = .vertical
        heroText.alignment = .leading
        heroText.spacing = 8
        heroView.addSubview(heroText)

        let tableIcon = Self.makeImageView(named: "plan_detail_table", size: 22)
        let capacityRow = UIStackView(arrangedSubviews: [tableIcon, summaryLabel])
        capacityRow.axis = .horizontal
        capacityRow.alignment = .center
        capacityRow.spacing = 8
        summaryRow.addArrangedSubview(capacityRow)
        summaryRow.addArrangedSubview(UIView())
        summaryRow.addArrangedSubview(priceLabel)
        summaryRow.axis = .horizontal
        summaryRow.alignment = .center
        summaryRow.spacing = 10
        summaryRow.isLayoutMarginsRelativeArrangement = true
        summaryRow.layoutMargins = UIEdgeInsets(top: 0, left: 8, bottom: 0, right: 8)
        rootStack.addArrangedSubview(summaryRow)
        rootStack.addArrangedSubview(Self.makeDivider())
        rootStack.addArrangedSubview(stateStack)
        rootStack.addArrangedSubview(actionHintLabel)
        rootStack.addArrangedSubview(primaryButton)
        rootStack.addArrangedSubview(secondaryButton)
        rootStack.addArrangedSubview(cancelButton)
        rootStack.addArrangedSubview(supportStack)
        supportStack.addArrangedSubview(feedbackTopDivider)
        supportStack.addArrangedSubview(feedbackButton)
        supportStack.addArrangedSubview(feedbackReportDivider)
        supportStack.addArrangedSubview(reportButton)
        supportStack.addArrangedSubview(reportHelpDivider)
        supportStack.addArrangedSubview(helpButton)
        supportStack.addArrangedSubview(helpBottomDivider)

        heroImageView.snp.makeConstraints { $0.edges.equalToSuperview() }
        overlay.snp.makeConstraints { $0.edges.equalToSuperview() }
        heroText.snp.makeConstraints { $0.edges.equalToSuperview().inset(20) }
    }

    private func makeConstraints() {
        rootStack.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview().inset(24)
            make.leading.trailing.equalToSuperview().inset(16)
        }
        heroView.snp.makeConstraints {
            $0.height.equalTo(heroView.snp.width).multipliedBy(380.0 / 345.0)
        }
    }

    private func rebuildStateContent(_ content: PlanDetailContent) {
        stateStack.arrangedSubviews.forEach {
            stateStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        switch content.state {
        case .joinable:
            addJoinableContent(content)
        case .invitationPending, .invitationAccepted, .invitationDeclined:
            break
        case .matching:
            addMatchingContent(content)
        case .confirmed, .attendanceConfirmed, .checkedIn:
            addActiveDinnerContent(content)
        case .completed:
            addCompletedContent(content)
        case .hostManaging:
            break
        }
    }

    private func addJoinableContent(_ content: PlanDetailContent) {
        stateStack.addArrangedSubview(Self.makeSectionTitle("Quiénes se unen"))
        stateStack.addArrangedSubview(makeSeatRing(content))
        stateStack.addArrangedSubview(Self.makeDivider())
        stateStack.addArrangedSubview(
            makeInfoRow(
                assetName: "discover_calendar",
                title: content.dateTimeText,
                subtitle: "Fecha y hora de inicio programadas"
            )
        )
        stateStack.addArrangedSubview(Self.makeDivider())
        stateStack.addArrangedSubview(
            makeInfoRow(
                assetName: "plan_detail_location",
                title: content.locationText,
                subtitle: "Los datos del restaurante se compartirán cuando la mesa esté lista"
            )
        )
        stateStack.addArrangedSubview(Self.makeDivider())
        stateStack.addArrangedSubview(
            makeInfoRow(
                assetName: "plan_detail_table",
                title: "Costo estimado de comida \(content.priceText)",
                subtitle: "Unirse es gratis · Paga tu consumo en el lugar"
            )
        )
        stateStack.addArrangedSubview(Self.makeDivider())
        let note = Self.makeLabel(size: 14, weight: .regular, color: AppTheme.secondaryText)
        note.textAlignment = .center
        note.text = "¿Cambiaron tus planes? Puedes administrar tu lugar en Mis cenas cuando quieras."
        stateStack.addArrangedSubview(note)
    }

    private func addMatchingContent(_ content: PlanDetailContent) {
        stateStack.addArrangedSubview(makeSeatRing(content))
        let guestList = Self.makeLabel(size: 14, weight: .regular, color: AppTheme.secondaryText)
        guestList.text = "Estás en la lista de invitados"
        guestList.textAlignment = .center
        stateStack.addArrangedSubview(guestList)
        stateStack.addArrangedSubview(Self.makeSectionTitle("La buena compañía requiere un poco de cuidado."))
        let body = Self.makeLabel(size: 17, weight: .regular, color: AppTheme.secondaryText)
        body.text = "Estamos formando tu mesa según tu disponibilidad, presupuesto y preferencias."
        stateStack.addArrangedSubview(body)
        let notice = NoticeCardView()
        notice.update(
            image: UIImage(named: "plan_notice"),
            title: "Te avisaremos cuando tu mesa esté lista.",
            body: "Si no podemos formar una mesa, puedes elegir otra fecha."
        )
        stateStack.addArrangedSubview(notice)
    }

    private func addActiveDinnerContent(_ content: PlanDetailContent) {
        let restaurantCard = UIView()
        restaurantCard.backgroundColor = UIColor(red: 0.18, green: 0.17, blue: 0.18, alpha: 1)
        restaurantCard.layer.cornerRadius = 22
        restaurantCard.layer.borderWidth = 1
        restaurantCard.layer.borderColor = AppTheme.fieldBorder.withAlphaComponent(0.65).cgColor
        let eyebrow = Self.makeLabel(size: 13, weight: .bold, color: AppTheme.accent)
        eyebrow.text = "TU RESTAURANTE"
        let venue = Self.makeLabel(size: 23, weight: .bold)
        venue.text = content.venueName ?? "Restaurante por confirmar"
        let address = Self.makeLabel(size: 15, weight: .regular, color: AppTheme.secondaryText)
        address.text = content.venueAddress
        address.isHidden = content.venueAddress?.isEmpty != false
        let instructions = Self.makeLabel(size: 15, weight: .regular)
        instructions.text = "Indicaciones de llegada   ›"
        let cardStack = UIStackView(arrangedSubviews: [eyebrow, venue, address, instructions])
        cardStack.axis = .vertical
        cardStack.alignment = .leading
        cardStack.spacing = 10
        restaurantCard.addSubview(cardStack)
        cardStack.snp.makeConstraints { $0.edges.equalToSuperview().inset(20) }
        stateStack.addArrangedSubview(restaurantCard)

        stateStack.addArrangedSubview(Self.makeSectionTitle("Tu mesa · \(content.capacity) personas"))
        content.people.forEach { person in
            stateStack.addArrangedSubview(makePersonRow(person, showsDisclosure: !person.isViewer))
        }
        let note = Self.makeLabel(size: 13, weight: .regular, color: AppTheme.secondaryText)
        note.text = "Tú y \(max(0, content.people.count - 1)) compañeros de mesa. Asistir juntos no los convierte automáticamente en amistades."
        stateStack.addArrangedSubview(note)
    }

    private func addCompletedContent(_ content: PlanDetailContent) {
        stateStack.addArrangedSubview(Self.makeSectionTitle("Mantén la conversación."))
        let subtitle = Self.makeLabel(size: 15, weight: .regular, color: AppTheme.secondaryText)
        subtitle.text = "Una buena cena es solo el comienzo."
        stateStack.addArrangedSubview(subtitle)
        content.people.filter { !$0.isViewer }.forEach { person in
            stateStack.addArrangedSubview(makeCompletedPersonRow(person))
        }
        let hint = Self.makeLabel(size: 14, weight: .regular, color: AppTheme.secondaryText)
        hint.text = "Elige qué amistades invitar después."
        hint.textAlignment = .center
        stateStack.addArrangedSubview(hint)
    }

    private func makeSeatRing(_ content: PlanDetailContent) -> ParticipantSeatRingView {
        let ring = ParticipantSeatRingView(imageLoader: imageLoader)
        ring.update(
            participants: content.people.map {
                ParticipantSeatRingView.Participant(
                    name: $0.name,
                    avatarURL: $0.avatarURL,
                    isCurrentUser: $0.isViewer
                )
            },
            capacity: content.capacity
        )
        return ring
    }

    private func makeInfoRow(assetName: String, title: String, subtitle: String) -> UIView {
        let icon = UIImageView(
            image: UIImage(named: assetName)?.withRenderingMode(.alwaysOriginal)
        )
        icon.contentMode = .scaleAspectFit
        icon.snp.makeConstraints { $0.width.height.equalTo(28) }
        let titleLabel = Self.makeLabel(size: 17, weight: .regular)
        titleLabel.text = title
        let subtitleLabel = Self.makeLabel(size: 14, weight: .regular, color: AppTheme.secondaryText)
        subtitleLabel.text = subtitle
        let labels = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        labels.axis = .vertical
        labels.spacing = 5
        let row = UIStackView(arrangedSubviews: [icon, labels])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 16
        return row
    }

    private func makePersonRow(
        _ person: PlanDetailPersonContent,
        showsDisclosure: Bool
    ) -> UIView {
        let avatar = RemoteAvatarView(imageLoader: imageLoader)
        avatar.update(url: person.avatarURL)
        avatar.snp.makeConstraints { $0.width.height.equalTo(48) }
        let name = Self.makeLabel(size: 17, weight: .semibold)
        name.text = person.name
        let subtitle = Self.makeLabel(size: 14, weight: .regular, color: AppTheme.secondaryText)
        subtitle.text = person.subtitle
        let labels = UIStackView(arrangedSubviews: [name, subtitle])
        labels.axis = .vertical
        labels.spacing = 4
        let disclosure = UIImageView(
            image: UIImage(named: "profile_disclosure")?.withRenderingMode(.alwaysOriginal)
        )
        disclosure.isHidden = !showsDisclosure
        disclosure.contentMode = .scaleAspectFit
        disclosure.snp.makeConstraints { $0.width.height.equalTo(20) }
        let row = UIStackView(arrangedSubviews: [avatar, labels, UIView(), disclosure])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 14
        row.isLayoutMarginsRelativeArrangement = true
        row.layoutMargins = UIEdgeInsets(top: 12, left: 0, bottom: 12, right: 0)
        return row
    }

    private func makeCompletedPersonRow(_ person: PlanDetailPersonContent) -> UIView {
        let avatar = RemoteAvatarView(imageLoader: imageLoader)
        avatar.update(url: person.avatarURL)
        avatar.snp.makeConstraints { $0.width.height.equalTo(52) }
        let name = Self.makeLabel(size: 17, weight: .bold)
        name.text = person.name
        let subtitle = Self.makeLabel(size: 14, weight: .regular, color: AppTheme.secondaryText)
        subtitle.text = person.subtitle
        let labels = UIStackView(arrangedSubviews: [name, subtitle])
        labels.axis = .vertical
        labels.spacing = 4
        let addButton = UIButton(type: .system)
        addButton.setTitle("＋ Agregar", for: .normal)
        addButton.setTitleColor(AppTheme.accent, for: .normal)
        addButton.titleLabel?.font = AppTheme.roundedFont(size: 15, weight: .regular)
        addButton.layer.cornerRadius = 22
        addButton.layer.borderWidth = 1
        addButton.layer.borderColor = AppTheme.accent.withAlphaComponent(0.65).cgColor
        addButton.contentEdgeInsets = UIEdgeInsets(top: 10, left: 14, bottom: 10, right: 14)
        let row = UIStackView(arrangedSubviews: [avatar, labels, UIView(), addButton])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 12
        row.isLayoutMarginsRelativeArrangement = true
        row.layoutMargins = UIEdgeInsets(top: 10, left: 0, bottom: 10, right: 0)
        return row
    }

    private func updateImage(_ url: URL?) {
        guard coverImageURL != url else { return }
        coverImageURL = url
        imageDisposable.disposable = Disposables.create()
        heroImageView.image = nil
        guard let url else { return }
        imageDisposable.disposable = imageLoader.loadImage(from: url)
            .subscribe(with: self, onSuccess: { owner, image in
                guard owner.coverImageURL == url else { return }
                owner.heroImageView.image = image
            })
    }

    private static func makeLabel(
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

    private static func makeSectionTitle(_ title: String) -> UILabel {
        let label = makeLabel(size: 21, weight: .bold)
        label.text = title
        return label
    }

    private static func makeDivider() -> UIView {
        let divider = UIView()
        divider.backgroundColor = AppTheme.fieldBorder.withAlphaComponent(0.65)
        divider.snp.makeConstraints { $0.height.equalTo(1) }
        return divider
    }

    private static func makeImageView(named name: String, size: CGFloat) -> UIImageView {
        let view = UIImageView(image: UIImage(named: name)?.withRenderingMode(.alwaysOriginal))
        view.contentMode = .scaleAspectFit
        view.snp.makeConstraints { $0.width.height.equalTo(size) }
        return view
    }

    private static func makePriceText(_ text: String) -> NSAttributedString {
        let attributed = NSMutableAttributedString(
            string: text,
            attributes: [
                .font: AppTheme.roundedFont(size: 17, weight: .regular),
                .foregroundColor: AppTheme.primaryText
            ]
        )
        guard let suffixRange = text.range(of: "/ persona", options: .backwards) else {
            return attributed
        }
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.minimumLineHeight = 19.5
        paragraphStyle.maximumLineHeight = 19.5
        attributed.addAttributes(
            [
                .font: AppTheme.roundedFont(size: 13, weight: .regular),
                .foregroundColor: UIColor(red: 0.788, green: 0.753, blue: 0.776, alpha: 1),
                .paragraphStyle: paragraphStyle,
                .baselineOffset: 1.5
            ],
            range: NSRange(suffixRange, in: text)
        )
        return attributed
    }

    private static func configureOutlineButton(_ button: UIButton) {
        button.setTitleColor(AppTheme.primaryText, for: .normal)
        button.titleLabel?.font = AppTheme.roundedFont(size: 17, weight: .regular)
        button.layer.cornerRadius = 25
        button.layer.borderWidth = 1
        button.layer.borderColor = AppTheme.fieldBorder.cgColor
        button.contentEdgeInsets = UIEdgeInsets(top: 14, left: 18, bottom: 14, right: 18)
    }

    private static func configureTextButton(_ button: UIButton, title: String) {
        button.setTitle(title, for: .normal)
        button.setTitleColor(AppTheme.accent, for: .normal)
        button.titleLabel?.font = AppTheme.roundedFont(size: 16, weight: .regular)
        button.contentEdgeInsets = UIEdgeInsets(top: 10, left: 16, bottom: 10, right: 16)
    }

    private static func configureHelpButton(_ button: UIButton) {
        button.accessibilityLabel = "¿Necesitas ayuda?"

        let icon = UIImageView(
            image: UIImage(named: "plan_help")?.withRenderingMode(.alwaysOriginal)
        )
        icon.contentMode = .scaleAspectFit
        icon.snp.makeConstraints { $0.width.height.equalTo(26) }

        let titleLabel = makeLabel(size: 17, weight: .semibold)
        titleLabel.text = "¿Necesitas ayuda?"
        titleLabel.numberOfLines = 1
        titleLabel.setContentHuggingPriority(.required, for: .horizontal)
        titleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        spacer.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let disclosure = UIImageView(
            image: UIImage(named: "profile_disclosure")?.withRenderingMode(.alwaysOriginal)
        )
        disclosure.contentMode = .scaleAspectFit
        disclosure.snp.makeConstraints { $0.width.height.equalTo(22) }

        let contentStack = UIStackView(
            arrangedSubviews: [icon, titleLabel, spacer, disclosure]
        )
        contentStack.axis = .horizontal
        contentStack.alignment = .center
        contentStack.spacing = 0
        contentStack.setCustomSpacing(14, after: icon)
        contentStack.setCustomSpacing(14, after: spacer)
        contentStack.isUserInteractionEnabled = false
        button.addSubview(contentStack)
        contentStack.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview().inset(18)
            make.leading.trailing.equalToSuperview().inset(4)
        }
    }

    private static func configureRowButton(
        _ button: UIButton,
        title: String,
        image: UIImage?
    ) {
        button.accessibilityLabel = title

        var arrangedSubviews: [UIView] = []
        if let image {
            let icon = UIImageView(image: image)
            icon.tintColor = AppTheme.secondaryText
            icon.contentMode = .scaleAspectFit
            icon.snp.makeConstraints { $0.width.height.equalTo(22) }
            arrangedSubviews.append(icon)
        }

        let titleLabel = makeLabel(size: 17, weight: .regular, color: AppTheme.secondaryText)
        titleLabel.text = title
        titleLabel.numberOfLines = 1
        titleLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        arrangedSubviews.append(titleLabel)
        arrangedSubviews.append(UIView())

        let disclosure = UIImageView(
            image: UIImage(named: "profile_disclosure")?.withRenderingMode(.alwaysOriginal)
        )
        disclosure.contentMode = .scaleAspectFit
        disclosure.snp.makeConstraints { $0.width.height.equalTo(22) }
        arrangedSubviews.append(disclosure)

        let contentStack = UIStackView(arrangedSubviews: arrangedSubviews)
        contentStack.axis = .horizontal
        contentStack.alignment = .center
        contentStack.spacing = 12
        contentStack.isUserInteractionEnabled = false
        button.addSubview(contentStack)
        contentStack.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview().inset(18)
            make.leading.trailing.equalToSuperview().inset(4)
        }
    }
}

private final class InsetLabel: UILabel {
    var textInsets = UIEdgeInsets.zero {
        didSet { invalidateIntrinsicContentSize() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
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

private final class HeroGradientView: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        guard let gradient = layer as? CAGradientLayer else { return }
        gradient.colors = [
            UIColor.black.withAlphaComponent(0.333).cgColor,
            UIColor.black.withAlphaComponent(0).cgColor,
            UIColor.black.withAlphaComponent(0.067).cgColor,
            UIColor.black.withAlphaComponent(0.733).cgColor,
            UIColor.black.withAlphaComponent(0.933).cgColor
        ]
        gradient.locations = [0, 0.28, 0.43, 0.76, 1]
        gradient.startPoint = CGPoint(x: 0.5, y: 0)
        gradient.endPoint = CGPoint(x: 0.5, y: 1)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }
}

private final class RemoteAvatarView: UIImageView {
    private let imageLoader: RemoteImageLoading
    private let imageDisposable = SerialDisposable()
    private var imageURL: URL?

    init(imageLoader: RemoteImageLoading) {
        self.imageLoader = imageLoader
        super.init(frame: .zero)
        backgroundColor = AppTheme.fieldBackground
        contentMode = .scaleAspectFill
        clipsToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = bounds.width / 2
    }

    func update(url: URL?) {
        guard imageURL != url else { return }
        imageURL = url
        imageDisposable.disposable = Disposables.create()
        image = nil
        guard let url else { return }
        imageDisposable.disposable = imageLoader.loadImage(from: url)
            .subscribe(with: self, onSuccess: { owner, image in
                guard owner.imageURL == url else { return }
                owner.image = image
            })
    }
}
