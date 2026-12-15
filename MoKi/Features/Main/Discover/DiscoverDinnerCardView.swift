import UIKit
import SnapKit
import RxSwift

final class DiscoverDinnerCardView: UIView {
    private let imageLoader: RemoteImageLoading
    private let imageDisposable = SerialDisposable()
    private var coverImageURL: URL?
    private let seatArea = UIView()
    private let seatSlots = (0..<6).map { _ in UIView() }
    private var visibleSeatCount = 0
    private var lastSeatLayoutSize = CGSize.zero
    private var lastLaidOutSeatCount = 0
    private let backgroundImageView: UIImageView = {
        let view = UIImageView()
        view.backgroundColor = AppTheme.fieldBackground
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        return view
    }()

    private let shadeView = DiscoverGradientShadeView()
    private let eyebrowLabel = DiscoverDinnerCardView.makeLabel(
        size: 13,
        weight: .bold,
        color: AppTheme.accent
    )
    private let titleLabel = DiscoverDinnerCardView.makeLabel(size: 29, weight: .bold)
    private let locationLabel = DiscoverDinnerCardView.makeLabel(size: 14, weight: .regular)
    private let userCountLabel = DiscoverDinnerCardView.makeLabel(size: 17, weight: .bold)
    private let remainingLabel = DiscoverDinnerCardView.makeLabel(
        size: 14,
        weight: .bold,
        color: AppTheme.accent
    )
    private let weekdayLabel = DiscoverDinnerCardView.makeLabel(size: 12, weight: .medium)
    private let dateLabel = DiscoverDinnerCardView.makeLabel(size: 18, weight: .semibold)
    private let startLabel = DiscoverDinnerCardView.makeLabel(size: 12, weight: .medium)
    private let startTimeLabel = DiscoverDinnerCardView.makeLabel(size: 18, weight: .semibold)
    private let estimateLabel = DiscoverDinnerCardView.makeLabel(size: 14, weight: .regular)
    private let priceLabel = DiscoverDinnerCardView.makeLabel(size: 20, weight: .bold)
    private let priceSuffixLabel = DiscoverDinnerCardView.makeLabel(size: 13, weight: .regular)
    private let paymentNoteLabel = DiscoverDinnerCardView.makeLabel(size: 12, weight: .regular)

    init(imageLoader: RemoteImageLoading) {
        self.imageLoader = imageLoader
        super.init(frame: .zero)
        clipsToBounds = true
        layer.cornerRadius = 28
        layer.borderWidth = 1
        layer.borderColor = AppTheme.fieldBorder.cgColor

        addSubview(backgroundImageView)
        addSubview(shadeView)
        backgroundImageView.snp.makeConstraints { $0.edges.equalToSuperview() }
        shadeView.snp.makeConstraints { $0.edges.equalToSuperview() }

        let pinIcon = UIImageView(
            image: UIImage(named: "discover_card_location")?.withRenderingMode(.alwaysOriginal)
        )
        pinIcon.contentMode = .scaleAspectFit
        let locationRow = UIStackView(arrangedSubviews: [pinIcon, locationLabel])
        locationRow.axis = .horizontal
        locationRow.alignment = .center
        locationRow.spacing = 7

        let headingStack = UIStackView(arrangedSubviews: [eyebrowLabel, titleLabel, locationRow])
        headingStack.axis = .vertical
        headingStack.alignment = .leading
        headingStack.spacing = 5
        addSubview(headingStack)
        headingStack.snp.makeConstraints { make in
            make.top.leading.equalToSuperview().inset(18)
            make.trailing.lessThanOrEqualToSuperview().inset(18)
        }
        pinIcon.snp.makeConstraints { make in
            make.width.height.equalTo(16)
        }

        addSubview(seatArea)
        seatSlots.forEach(seatArea.addSubview)

        seatSlots.forEach { slot in
            slot.snp.makeConstraints { make in
                make.center.equalToSuperview()
                make.width.height.equalTo(Self.seatSlotSize)
            }
        }

        let userCountStack = UIStackView(arrangedSubviews: [userCountLabel, remainingLabel])
        userCountStack.axis = .vertical
        userCountStack.alignment = .center
        userCountStack.spacing = 5
        userCountStack.backgroundColor = UIColor.black.withAlphaComponent(0.48)
        userCountStack.isLayoutMarginsRelativeArrangement = true
        userCountStack.layoutMargins = UIEdgeInsets(top: 10, left: 14, bottom: 10, right: 14)
        userCountStack.layer.cornerRadius = 16
        seatArea.addSubview(userCountStack)
        userCountStack.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.centerY.equalToSuperview()
        }

        let divider = DiscoverDashedDividerView()
        let dateDetail = DiscoverEventDetailView(
            image: UIImage(named: "profile_calendar"),
            captionLabel: weekdayLabel,
            valueLabel: dateLabel
        )
        let timeDetail = DiscoverEventDetailView(
            image: UIImage(named: "discover_clock"),
            captionLabel: startLabel,
            valueLabel: startTimeLabel
        )
        let detailSeparator = UIView()
        detailSeparator.backgroundColor = UIColor.white.withAlphaComponent(0.25)
        let detailsRow = UIStackView(arrangedSubviews: [dateDetail, detailSeparator, timeDetail])
        detailsRow.axis = .horizontal
        detailsRow.alignment = .fill
        detailsRow.distribution = .fill
        detailsRow.spacing = 12
        dateDetail.snp.makeConstraints { $0.width.equalTo(timeDetail) }
        detailSeparator.snp.makeConstraints { $0.width.equalTo(1) }

        let priceStack = UIStackView(arrangedSubviews: [priceLabel, priceSuffixLabel])
        priceStack.axis = .horizontal
        priceStack.alignment = .lastBaseline
        priceStack.spacing = 4

        let estimateRow = UIStackView(arrangedSubviews: [estimateLabel, priceStack])
        estimateRow.axis = .horizontal
        estimateRow.alignment = .lastBaseline
        estimateRow.distribution = .equalSpacing

        paymentNoteLabel.textAlignment = .center
        paymentNoteLabel.numberOfLines = 0
        let bottomStack = UIStackView(arrangedSubviews: [divider, detailsRow, estimateRow, paymentNoteLabel])
        bottomStack.axis = .vertical
        bottomStack.alignment = .fill
        bottomStack.spacing = 10
        addSubview(bottomStack)
        bottomStack.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview().inset(18)
            make.bottom.equalToSuperview().inset(14)
        }
        divider.snp.makeConstraints { $0.height.equalTo(1) }
        seatArea.snp.makeConstraints { make in
            make.top.equalTo(headingStack.snp.bottom).offset(8)
            make.leading.trailing.equalToSuperview()
            make.bottom.equalTo(bottomStack.snp.top).offset(-8)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layoutSeatSlotsIfNeeded()
    }

    func update(content: DiscoverDinnerContent) {
        eyebrowLabel.text = content.eyebrow
        titleLabel.text = content.title
        locationLabel.text = content.locationSummary
        userCountLabel.text = content.userCountSummary
        remainingLabel.text = content.seatsRemaining
        weekdayLabel.text = content.weekday
        dateLabel.text = content.date
        startLabel.text = content.startLabel
        startTimeLabel.text = content.startTime
        estimateLabel.text = content.estimateLabel
        priceLabel.text = content.price
        priceSuffixLabel.text = content.priceSuffix
        paymentNoteLabel.text = content.paymentNote
        updateSeats(users: content.users, capacity: content.capacity)
        updateCoverImage(url: content.coverImageURL)
    }

    private func updateSeats(users: [DiscoverUserContent], capacity: Int) {
        let visibleSeatCount = min(capacity, seatSlots.count)
        self.visibleSeatCount = visibleSeatCount
        setNeedsLayout()

        for (index, slot) in seatSlots.enumerated() {
            slot.subviews.forEach { $0.removeFromSuperview() }
            slot.isHidden = index >= visibleSeatCount
            guard index < visibleSeatCount else { continue }

            let hasParticipant = users.indices.contains(index)
            let seat: UIView
            if hasParticipant {
                let user = users[index]
                seat = DiscoverParticipantView(
                    name: user.name,
                    avatarURL: user.avatarURL,
                    color: Self.avatarColors[index % Self.avatarColors.count],
                    imageLoader: imageLoader
                )
            } else {
                seat = Self.makeEmptySeat()
            }
            slot.addSubview(seat)
            seat.snp.makeConstraints { make in
                make.centerX.equalToSuperview()
                make.centerY.equalToSuperview().offset(
                    hasParticipant ? Self.participantSeatVerticalOffset : 0
                )
                make.width.lessThanOrEqualToSuperview()
                make.height.lessThanOrEqualToSuperview()
            }
        }
    }

    private func layoutSeatSlotsIfNeeded() {
        let layoutSize = seatArea.bounds.size
        guard layoutSize != .zero,
              layoutSize != lastSeatLayoutSize || visibleSeatCount != lastLaidOutSeatCount else {
            return
        }

        lastSeatLayoutSize = layoutSize
        lastLaidOutSeatCount = visibleSeatCount

        let offsets = seatOffsets(count: visibleSeatCount, in: layoutSize)
        for (index, offset) in offsets.enumerated() {
            seatSlots[index].snp.updateConstraints { make in
                make.centerX.equalToSuperview().offset(offset.x)
                make.centerY.equalToSuperview().offset(offset.y)
            }
        }
        seatArea.layoutIfNeeded()
    }

    private func seatOffsets(count: Int, in size: CGSize) -> [CGPoint] {
        guard count > 0 else { return [] }

        if count == 1 {
            return [.zero]
        }

        if count == 2 {
            let radius = max(0, (size.width - Self.seatSlotSize) / 2 - Self.seatAreaInset)
            return [CGPoint(x: -radius, y: 0), CGPoint(x: radius, y: 0)]
        }

        let angleStep = 2 * CGFloat.pi / CGFloat(count)
        let startAngle = count.isMultiple(of: 2)
            ? -CGFloat.pi / 2 - angleStep / 2
            : -CGFloat.pi / 2
        let unitOffsets = (0..<count).map { index in
            let angle = startAngle + CGFloat(index) * angleStep
            return CGPoint(
                x: cos(angle),
                y: sin(angle)
            )
        }
        let minimumUnitX = unitOffsets.map(\.x).min() ?? -1
        let maximumUnitX = unitOffsets.map(\.x).max() ?? 1
        let minimumUnitY = unitOffsets.map(\.y).min() ?? -1
        let maximumUnitY = unitOffsets.map(\.y).max() ?? 1
        let unitWidth = maximumUnitX - minimumUnitX
        let unitHeight = maximumUnitY - minimumUnitY
        let horizontalRadius = max(
            0,
            (size.width - Self.seatSlotSize - 2 * Self.seatAreaInset) / unitWidth
        )
        let verticalRadius = max(
            0,
            (size.height - Self.seatSlotSize) / unitHeight
        )
        let radius = min(horizontalRadius, verticalRadius)
        let centerAdjustment = CGPoint(
            x: -(minimumUnitX + maximumUnitX) * radius / 2,
            y: -(minimumUnitY + maximumUnitY) * radius / 2
        )

        return unitOffsets.map { offset in
            CGPoint(
                x: radius * offset.x + centerAdjustment.x,
                y: radius * offset.y + centerAdjustment.y
            )
        }
    }

    private func updateCoverImage(url: URL?) {
        guard url != coverImageURL else { return }

        coverImageURL = url
        backgroundImageView.image = nil
        guard let url else {
            imageDisposable.disposable = Disposables.create()
            return
        }
        imageDisposable.disposable = imageLoader.loadImage(from: url)
            .subscribe(with: self, onSuccess: { owner, image in
                guard owner.coverImageURL == url else { return }
                owner.backgroundImageView.image = image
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
        return label
    }

    private static func makeEmptySeat() -> UIView {
        DiscoverEmptySeatView()
    }

    private static let avatarColors: [UIColor] = [
        .systemTeal,
        .systemIndigo,
        .systemPurple,
        .systemOrange,
        .systemBlue,
        .systemPink
    ]
    private static let seatSlotSize: CGFloat = 74
    private static let seatAreaInset: CGFloat = 8
    private static let participantSeatVerticalOffset: CGFloat = 8
}

private final class DiscoverParticipantView: UIView {
    private let disposeBag = DisposeBag()

    init(
        name: String,
        avatarURL: URL?,
        color: UIColor,
        imageLoader: RemoteImageLoading
    ) {
        super.init(frame: .zero)

        let container = UIView()
        container.backgroundColor = AppTheme.accent.withAlphaComponent(0.38)
        container.layer.cornerRadius = 27

        let avatar = UIImageView()
        avatar.contentMode = .scaleAspectFill
        avatar.backgroundColor = color
        avatar.layer.cornerRadius = 25
        avatar.layer.masksToBounds = true
        avatar.layer.borderWidth = 2
        avatar.layer.borderColor = AppTheme.accent.withAlphaComponent(0.7).cgColor

        let initialsLabel = UILabel()
        initialsLabel.text = name.first.map { String($0).uppercased() } ?? "?"
        initialsLabel.textAlignment = .center
        initialsLabel.textColor = .white
        initialsLabel.font = AppTheme.roundedFont(size: 20, weight: .bold)

        let nameLabel = UILabel()
        nameLabel.text = name
        nameLabel.textColor = .white
        nameLabel.font = AppTheme.roundedFont(size: 12, weight: .medium)
        nameLabel.textAlignment = .center
        nameLabel.lineBreakMode = .byTruncatingTail

        let nameContainer = UIView()
        nameContainer.backgroundColor = UIColor(
            red: 0.17,
            green: 0.11,
            blue: 0.18,
            alpha: 0.92
        )
        nameContainer.layer.cornerRadius = 10

        addSubview(container)
        container.addSubview(avatar)
        avatar.addSubview(initialsLabel)
        addSubview(nameContainer)
        nameContainer.addSubview(nameLabel)
        snp.makeConstraints { $0.width.height.equalTo(74) }
        container.snp.makeConstraints { make in
            make.top.centerX.equalToSuperview()
            make.width.height.equalTo(54)
        }
        avatar.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(2)
        }
        initialsLabel.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        nameContainer.snp.makeConstraints { make in
            make.top.equalTo(container.snp.bottom).offset(-4)
            make.centerX.equalToSuperview()
            make.bottom.equalToSuperview()
            make.height.equalTo(20)
            make.width.greaterThanOrEqualTo(48)
            make.width.lessThanOrEqualTo(110)
        }
        nameLabel.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview().inset(8)
            make.centerY.equalToSuperview()
        }

        if let avatarURL {
            imageLoader.loadImage(from: avatarURL)
                .subscribe(with: self, onSuccess: { _, image in
                    avatar.image = image
                    initialsLabel.isHidden = true
                })
                .disposed(by: disposeBag)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }
}

private final class DiscoverEmptySeatView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(red: 0.23, green: 0.16, blue: 0.24, alpha: 0.58)
        layer.cornerRadius = 33

        let icon = UIImageView(
            image: UIImage(named: "discover_empty_seat")?.withRenderingMode(.alwaysOriginal)
        )
        icon.contentMode = .scaleAspectFit
        addSubview(icon)
        icon.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(2)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }
}

private final class DiscoverEventDetailView: UIView {
    init(image: UIImage?, captionLabel: UILabel, valueLabel: UILabel) {
        super.init(frame: .zero)
        let icon = UIImageView(image: image?.withRenderingMode(.alwaysOriginal))
        icon.contentMode = .scaleAspectFit
        let textStack = UIStackView(arrangedSubviews: [captionLabel, valueLabel])
        textStack.axis = .vertical
        textStack.alignment = .leading
        textStack.spacing = 1
        let stack = UIStackView(arrangedSubviews: [icon, textStack])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 8
        addSubview(stack)
        stack.snp.makeConstraints { $0.edges.equalToSuperview() }
        icon.snp.makeConstraints { make in
            make.width.height.equalTo(21)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }
}

private final class DiscoverGradientShadeView: UIView {
    private let gradientLayer = CAGradientLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        gradientLayer.colors = [
            UIColor.black.withAlphaComponent(0.58).cgColor,
            UIColor.black.withAlphaComponent(0.08).cgColor,
            UIColor.black.withAlphaComponent(0.16).cgColor,
            UIColor.black.withAlphaComponent(0.78).cgColor
        ]
        gradientLayer.locations = [0, 0.28, 0.62, 1]
        layer.addSublayer(gradientLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        gradientLayer.frame = bounds
    }
}

private final class DiscoverDashedDividerView: UIView {
    private let dashedLayer = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        dashedLayer.strokeColor = UIColor.white.withAlphaComponent(0.45).cgColor
        dashedLayer.lineWidth = 1
        dashedLayer.lineDashPattern = [4, 4]
        layer.addSublayer(dashedLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 0, y: bounds.midY))
        path.addLine(to: CGPoint(x: bounds.width, y: bounds.midY))
        dashedLayer.path = path.cgPath
    }
}
