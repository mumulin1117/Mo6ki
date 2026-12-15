import UIKit
import SnapKit
import RxCocoa
import RxSwift

final class InterestTagCollectionView: UIView {
    struct Item: Equatable {
        let code: String
        let name: String
        let iconURL: URL?
        var assetImageName: String? = nil
    }

    private let imageLoader: RemoteImageLoading
    private let tapRelay = PublishRelay<String>()
    private var items: [Item] = []
    private var selectedCodes: Set<String> = []
    private var previousContentHeight: CGFloat = 0

    private let collectionView: IntrinsicCollectionView = {
        let layout = LeftAlignedCollectionViewFlowLayout()
        layout.scrollDirection = .vertical
        layout.estimatedItemSize = .zero
        layout.minimumInteritemSpacing = 8
        layout.minimumLineSpacing = 8
        layout.sectionInset = .zero
        let view = IntrinsicCollectionView(frame: .zero, collectionViewLayout: layout)
        view.backgroundColor = .clear
        view.isScrollEnabled = false
        view.contentInset = .zero
        return view
    }()

    var tappedCode: Observable<String> { tapRelay.asObservable() }

    init(imageLoader: RemoteImageLoading) {
        self.imageLoader = imageLoader
        super.init(frame: .zero)
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(
            InterestTagCell.self,
            forCellWithReuseIdentifier: InterestTagCell.reuseIdentifier
        )
        addSubview(collectionView)
        collectionView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: collectionView.contentSize.height)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        collectionView.layoutIfNeeded()
        let contentHeight = collectionView.contentSize.height
        guard contentHeight != previousContentHeight else { return }
        previousContentHeight = contentHeight
        invalidateIntrinsicContentSize()
    }

    func update(items: [Item], selectedCodes: Set<String>) {
        let itemsChanged = self.items != items
        let selectionChanged = self.selectedCodes != selectedCodes
        self.items = items
        self.selectedCodes = selectedCodes

        guard itemsChanged else {
            guard selectionChanged else { return }
            collectionView.indexPathsForVisibleItems.forEach { indexPath in
                guard let cell = collectionView.cellForItem(at: indexPath) as? InterestTagCell else {
                    return
                }
                cell.updateSelection(selectedCodes.contains(items[indexPath.item].code))
            }
            UIView.performWithoutAnimation {
                collectionView.collectionViewLayout.invalidateLayout()
                collectionView.layoutIfNeeded()
                collectionView.invalidateIntrinsicContentSize()
                invalidateIntrinsicContentSize()
            }
            return
        }

        collectionView.reloadData()
        collectionView.collectionViewLayout.invalidateLayout()
        collectionView.layoutIfNeeded()
        collectionView.invalidateIntrinsicContentSize()
        invalidateIntrinsicContentSize()
    }
}

extension InterestTagCollectionView: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    private static let itemHeight: CGFloat = 44
    private static let horizontalInsets: CGFloat = 28
    private static let iconWidth: CGFloat = 22
    private static let checkmarkWidth: CGFloat = 18
    private static let itemSpacing: CGFloat = 8

    func collectionView(
        _ collectionView: UICollectionView,
        numberOfItemsInSection section: Int
    ) -> Int {
        items.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: InterestTagCell.reuseIdentifier,
            for: indexPath
        ) as? InterestTagCell else {
            return UICollectionViewCell()
        }
        let item = items[indexPath.item]
        cell.configure(
            item: item,
            selected: selectedCodes.contains(item.code),
            imageLoader: imageLoader
        )
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        tapRelay.accept(items[indexPath.item].code)
    }

    func collectionView(
        _ collectionView: UICollectionView,
        layout collectionViewLayout: UICollectionViewLayout,
        sizeForItemAt indexPath: IndexPath
    ) -> CGSize {
        let item = items[indexPath.item]
        let selected = selectedCodes.contains(item.code)
        let font = AppTheme.roundedFont(size: 16, weight: selected ? .semibold : .regular)
        let textWidth = ceil((item.name as NSString).size(withAttributes: [.font: font]).width)
        let iconWidth = item.iconURL == nil && item.assetImageName == nil
            ? 0
            : Self.iconWidth + Self.itemSpacing
        let checkmarkWidth = selected ? Self.itemSpacing + Self.checkmarkWidth : 0
        let desiredWidth = Self.horizontalInsets
            + iconWidth
            + textWidth
            + checkmarkWidth
        let availableWidth = collectionView.bounds.width
        let width = availableWidth > 0 ? min(desiredWidth, availableWidth) : desiredWidth
        return CGSize(width: ceil(width), height: Self.itemHeight)
    }
}

private final class LeftAlignedCollectionViewFlowLayout: UICollectionViewFlowLayout {
    override func layoutAttributesForElements(
        in rect: CGRect
    ) -> [UICollectionViewLayoutAttributes]? {
        guard let sourceAttributes = super.layoutAttributesForElements(in: rect) else {
            return nil
        }
        let attributes = sourceAttributes.compactMap {
            $0.copy() as? UICollectionViewLayoutAttributes
        }
        var currentRowCenterY: CGFloat?
        var nextX = sectionInset.left

        for attribute in attributes where attribute.representedElementCategory == .cell {
            if currentRowCenterY.map({ abs($0 - attribute.center.y) > 1 }) ?? true {
                currentRowCenterY = attribute.center.y
                nextX = sectionInset.left
            }
            attribute.frame.origin.x = nextX
            nextX = attribute.frame.maxX + minimumInteritemSpacing
        }
        return attributes
    }
}

private final class IntrinsicCollectionView: UICollectionView {
    private var previousWidth: CGFloat = 0

    override var contentSize: CGSize {
        didSet {
            guard oldValue.height != contentSize.height else { return }
            invalidateIntrinsicContentSize()
        }
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: contentSize.height)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width != previousWidth else { return }
        previousWidth = bounds.width
        collectionViewLayout.invalidateLayout()
        invalidateIntrinsicContentSize()
    }
}

private final class InterestTagCell: UICollectionViewCell {
    static let reuseIdentifier = "InterestTagCell"

    private let gradientLayer = CAGradientLayer()
    private let gradientMask = CAShapeLayer()
    private var disposeBag = DisposeBag()

    private let iconView: UIImageView = {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        view.tintColor = AppTheme.accent
        return view
    }()

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 16, weight: .regular)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        return label
    }()

    private let checkView: UIImageView = {
        let view = UIImageView(
            image: UIImage(named: "action_checkmark")?
                .withRenderingMode(.alwaysOriginal)
        )
        view.contentMode = .scaleAspectFit
        return view
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = AppTheme.background
        contentView.layer.borderWidth = 1
        contentView.layer.borderColor = AppTheme.fieldBorder.cgColor
        contentView.layer.masksToBounds = true

        gradientLayer.colors = [AppTheme.gradientStart.cgColor, AppTheme.gradientEnd.cgColor]
        gradientLayer.startPoint = CGPoint(x: 0, y: 0.5)
        gradientLayer.endPoint = CGPoint(x: 1, y: 0.5)
        gradientLayer.mask = gradientMask
        contentView.layer.addSublayer(gradientLayer)

        let stack = UIStackView(arrangedSubviews: [iconView, titleLabel, checkView])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 8
        contentView.addSubview(stack)
        stack.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.leading.greaterThanOrEqualToSuperview().offset(14)
            make.trailing.lessThanOrEqualToSuperview().inset(14)
        }
        iconView.snp.makeConstraints { make in
            make.width.height.equalTo(22)
        }
        checkView.snp.makeConstraints { make in
            make.width.height.equalTo(18)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        disposeBag = DisposeBag()
        iconView.image = nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let cornerRadius = contentView.bounds.height / 2
        contentView.layer.cornerRadius = cornerRadius
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.frame = contentView.bounds
        gradientMask.path = UIBezierPath(
            roundedRect: contentView.bounds.insetBy(dx: 0.5, dy: 0.5),
            cornerRadius: max(0, cornerRadius - 0.5)
        ).cgPath
        gradientMask.fillColor = UIColor.clear.cgColor
        gradientMask.strokeColor = UIColor.black.cgColor
        gradientMask.lineWidth = 1
        CATransaction.commit()
    }

    func configure(
        item: InterestTagCollectionView.Item,
        selected: Bool,
        imageLoader: RemoteImageLoading
    ) {
        disposeBag = DisposeBag()
        iconView.image = item.assetImageName.flatMap {
            UIImage(named: $0)?.withRenderingMode(.alwaysOriginal)
        }
        iconView.isHidden = item.iconURL == nil && item.assetImageName == nil
        titleLabel.text = item.name
        accessibilityLabel = item.name
        updateSelection(selected)

        guard let iconURL = item.iconURL else { return }
        imageLoader.loadImage(from: iconURL)
            .observe(on: MainScheduler.instance)
            .subscribe(with: self, onSuccess: { owner, image in
                owner.iconView.image = image.withRenderingMode(.alwaysTemplate)
            })
            .disposed(by: disposeBag)
    }

    func updateSelection(_ selected: Bool) {
        titleLabel.textColor = selected ? .white : AppTheme.secondaryText
        titleLabel.font = AppTheme.roundedFont(
            size: 16,
            weight: selected ? .semibold : .regular
        )
        checkView.isHidden = !selected
        iconView.tintColor = selected ? .white : AppTheme.accent
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.isHidden = !selected
        contentView.layer.borderWidth = 1
        contentView.layer.borderColor = selected
            ? UIColor.clear.cgColor
            : AppTheme.fieldBorder.cgColor
        CATransaction.commit()
        accessibilityTraits = selected ? [.button, .selected] : .button
    }
}
