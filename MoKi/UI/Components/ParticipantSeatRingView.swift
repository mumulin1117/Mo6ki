import UIKit
import SnapKit

final class ParticipantSeatRingView: UIView {
    struct Participant {
        let name: String
        let avatarURL: URL?
        let isCurrentUser: Bool
    }

    private struct SeatItem {
        let view: ParticipantSeatView
        let isParticipant: Bool
    }

    private let imageLoader: RemoteImageLoading
    private var seatItems: [SeatItem] = []
    private var lastLayoutSize = CGSize.zero
    private let joinedLabel: UILabel = {
        let label = UILabel()
        label.font = AppTheme.roundedFont(size: 18, weight: .bold)
        label.textColor = AppTheme.primaryText
        label.textAlignment = .center
        return label
    }()
    private let remainingLabel: UILabel = {
        let label = UILabel()
        label.font = AppTheme.roundedFont(size: 14, weight: .bold)
        label.textColor = AppTheme.accent
        label.textAlignment = .center
        return label
    }()
    private let countStack = UIStackView()

    init(imageLoader: RemoteImageLoading) {
        self.imageLoader = imageLoader
        super.init(frame: .zero)
        countStack.addArrangedSubview(joinedLabel)
        countStack.addArrangedSubview(remainingLabel)
        countStack.axis = .vertical
        countStack.spacing = 5
        countStack.alignment = .center
        countStack.backgroundColor = UIColor.black.withAlphaComponent(0.48)
        countStack.isLayoutMarginsRelativeArrangement = true
        countStack.layoutMargins = UIEdgeInsets(top: 10, left: 14, bottom: 10, right: 14)
        countStack.layer.cornerRadius = 16
        addSubview(countStack)
        countStack.snp.makeConstraints { $0.center.equalToSuperview() }
        snp.makeConstraints { $0.height.equalTo(snp.width).multipliedBy(0.78) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != .zero, bounds.size != lastLayoutSize else { return }
        lastLayoutSize = bounds.size
        let offsets = seatOffsets(count: seatItems.count, in: bounds.size)
        for (index, item) in seatItems.enumerated() {
            let offset = offsets[index]
            item.view.center = CGPoint(
                x: bounds.midX + offset.x,
                y: bounds.midY + offset.y + (item.isParticipant ? 8 : 0)
            )
            bringSubviewToFront(item.view)
        }
        bringSubviewToFront(countStack)
    }

    func update(participants: [Participant], capacity: Int) {
        seatItems.forEach { $0.view.removeFromSuperview() }
        seatItems.removeAll()
        let visibleCapacity = max(capacity, participants.count)
        for index in 0..<visibleCapacity {
            let seat = ParticipantSeatView(imageLoader: imageLoader)
            let isParticipant = participants.indices.contains(index)
            if isParticipant {
                let participant = participants[index]
                seat.update(
                    style: participant.isCurrentUser ? .currentUser : .member,
                    name: participant.name,
                    avatarURL: participant.avatarURL
                )
            } else {
                seat.update(style: .empty, name: nil, avatarURL: nil)
            }
            addSubview(seat)
            seatItems.append(SeatItem(view: seat, isParticipant: isParticipant))
        }
        joinedLabel.text = "\(participants.count)/\(capacity) se unieron"
        let remaining = max(0, capacity - participants.count)
        remainingLabel.text = "\(remaining) \(remaining == 1 ? "lugar disponible" : "lugares disponibles")"
        lastLayoutSize = .zero
        setNeedsLayout()
    }

    private func seatOffsets(count: Int, in size: CGSize) -> [CGPoint] {
        guard count > 0 else { return [] }
        if count == 1 { return [.zero] }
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
            return CGPoint(x: cos(angle), y: sin(angle))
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
        let verticalRadius = max(0, (size.height - Self.seatSlotSize) / unitHeight)
        let radius = min(horizontalRadius, verticalRadius)
        let centerAdjustment = CGPoint(
            x: -(minimumUnitX + maximumUnitX) * radius / 2,
            y: -(minimumUnitY + maximumUnitY) * radius / 2
        )
        return unitOffsets.map {
            CGPoint(
                x: radius * $0.x + centerAdjustment.x,
                y: radius * $0.y + centerAdjustment.y
            )
        }
    }

    private static let seatSlotSize: CGFloat = 74
    private static let seatAreaInset: CGFloat = 8
}
