import SnapKit
import RxSwift
import UIKit

final class MyDinnerCardCell: UITableViewCell {
    static let reuseIdentifier = "MyDinnerCardCell"

    private let cardView: UIView = {
        let view = UIView()
        view.backgroundColor = AppTheme.fieldBackground
        view.layer.cornerRadius = 24
        view.layer.borderWidth = 1
        view.layer.borderColor = AppTheme.fieldBorder.withAlphaComponent(0.7).cgColor
        view.clipsToBounds = true
        return view
    }()

    private let coverImageView: UIImageView = {
        let view = UIImageView()
        view.backgroundColor = AppTheme.fieldBackground
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        return view
    }()

    private let badgeLabel = MyDinnerInsetLabel()
    private let titleLabel = MyDinnerCardCell.makeLabel(size: 25, weight: .bold)
    private let dateLabel = MyDinnerCardCell.makeLabel(
        size: 17,
        weight: .regular,
        color: AppTheme.secondaryText
    )
    private let locationLabel = MyDinnerCardCell.makeLabel(
        size: 17,
        weight: .regular,
        color: AppTheme.secondaryText
    )
    private let actionLabel = MyDinnerCardCell.makeLabel(
        size: 17,
        weight: .semibold,
        color: AppTheme.accent
    )
    private let imageDisposable = SerialDisposable()
    private var representedImageURL: URL?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        contentView.addSubview(cardView)
        cardView.addSubview(coverImageView)
        cardView.addSubview(badgeLabel)

        let calendarIcon = Self.makeAssetImageView(named: "discover_calendar", size: 20)
        let locationIcon = Self.makeAssetImageView(named: "plan_detail_location", size: 20)
        let dateRow = Self.makeDetailRow(icon: calendarIcon, label: dateLabel)
        let locationRow = Self.makeDetailRow(icon: locationIcon, label: locationLabel)
        let divider = UIView()
        divider.backgroundColor = AppTheme.fieldBorder.withAlphaComponent(0.55)
        let arrow = UIImageView(
            image: UIImage(named: "right_arrow_icon")?.withRenderingMode(.alwaysOriginal)
        )
        arrow.contentMode = .scaleAspectFit
        let actionRow = UIStackView(arrangedSubviews: [actionLabel, UIView(), arrow])
        actionRow.axis = .horizontal
        actionRow.alignment = .center
        actionRow.spacing = 12

        let detailsStack = UIStackView(
            arrangedSubviews: [titleLabel, dateRow, locationRow, divider, actionRow]
        )
        detailsStack.axis = .vertical
        detailsStack.alignment = .fill
        detailsStack.spacing = 12
        detailsStack.setCustomSpacing(17, after: titleLabel)
        detailsStack.setCustomSpacing(17, after: locationRow)
        detailsStack.isLayoutMarginsRelativeArrangement = true
        detailsStack.layoutMargins = UIEdgeInsets(top: 19, left: 20, bottom: 18, right: 20)
        cardView.addSubview(detailsStack)

        cardView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.leading.trailing.equalToSuperview().inset(24)
            make.bottom.equalToSuperview().inset(12)
        }
        coverImageView.snp.makeConstraints { make in
            make.top.leading.trailing.equalToSuperview()
            make.height.equalTo(coverImageView.snp.width).multipliedBy(0.59)
        }
        badgeLabel.snp.makeConstraints { make in
            make.top.leading.equalTo(coverImageView).inset(14)
            make.trailing.lessThanOrEqualTo(coverImageView).inset(14)
        }
        detailsStack.snp.makeConstraints { make in
            make.top.equalTo(coverImageView.snp.bottom)
            make.leading.trailing.bottom.equalToSuperview()
        }
        divider.snp.makeConstraints { make in
            make.height.equalTo(1)
        }
        arrow.snp.makeConstraints { make in
            make.width.height.equalTo(22)
        }

        badgeLabel.textInsets = UIEdgeInsets(top: 8, left: 13, bottom: 8, right: 13)
        badgeLabel.font = AppTheme.roundedFont(size: 15, weight: .semibold)
        badgeLabel.textColor = AppTheme.primaryText
        badgeLabel.backgroundColor = UIColor.black.withAlphaComponent(0.75)
        badgeLabel.layer.cornerRadius = 16
        badgeLabel.layer.borderWidth = 1
        badgeLabel.layer.borderColor = AppTheme.accent.withAlphaComponent(0.45).cgColor
        badgeLabel.clipsToBounds = true
        titleLabel.numberOfLines = 0
        locationLabel.numberOfLines = 0
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    deinit {
        imageDisposable.dispose()
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageDisposable.disposable = Disposables.create()
        representedImageURL = nil
        coverImageView.image = nil
        coverImageView.alpha = 1
    }

    func update(content: MyDinnerCardContent, imageLoader: RemoteImageLoading) {
        badgeLabel.text = content.badgeTitle
        titleLabel.text = content.title
        dateLabel.text = content.dateText
        locationLabel.text = content.locationText
        actionLabel.text = content.actionTitle
        cardView.alpha = content.isPast ? 0.78 : 1
        loadImage(url: content.coverImageURL, imageLoader: imageLoader)
    }

    private func loadImage(url: URL?, imageLoader: RemoteImageLoading) {
        representedImageURL = url
        coverImageView.image = nil
        guard let url else {
            imageDisposable.disposable = Disposables.create()
            return
        }
        imageDisposable.disposable = imageLoader.loadImage(from: url)
            .subscribe(with: self, onSuccess: { owner, image in
                guard owner.representedImageURL == url else { return }
                owner.coverImageView.image = image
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

    private static func makeAssetImageView(named name: String, size: CGFloat) -> UIImageView {
        let imageView = UIImageView(
            image: UIImage(named: name)?.withRenderingMode(.alwaysOriginal)
        )
        imageView.contentMode = .scaleAspectFit
        imageView.snp.makeConstraints { make in
            make.width.height.equalTo(size)
        }
        return imageView
    }

    private static func makeDetailRow(icon: UIImageView, label: UILabel) -> UIStackView {
        let stack = UIStackView(arrangedSubviews: [icon, label])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 11
        return stack
    }
}

private final class MyDinnerInsetLabel: UILabel {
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
