import UIKit
import SnapKit
import RxCocoa
import RxSwift

final class PreferenceTagCollectionView: UIView {
    struct Item: Equatable {
        let code: String
        let title: String
    }

    enum LayoutStyle {
        case wrapping
        case fullWidth
    }

    private let style: LayoutStyle
    private let tappedRelay = PublishRelay<String>()
    private var items: [Item] = []
    private var selectedCodes: Set<String> = []
    private var previousContentHeight: CGFloat = 0

    private let collectionView: PreferenceIntrinsicCollectionView = {
        let layout = PreferenceLeftAlignedFlowLayout()
        layout.estimatedItemSize = .zero
        layout.minimumInteritemSpacing = 8
        layout.minimumLineSpacing = 8
        let view = PreferenceIntrinsicCollectionView(
            frame: .zero,
            collectionViewLayout: layout
        )
        view.backgroundColor = .clear
        view.isScrollEnabled = false
        return view
    }()

    var tappedCode: Observable<String> { tappedRelay.asObservable() }

    init(style: LayoutStyle = .wrapping) {
        self.style = style
        super.init(frame: .zero)
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(
            PreferenceTagCell.self,
            forCellWithReuseIdentifier: PreferenceTagCell.reuseIdentifier
        )
        addSubview(collectionView)
        collectionView.snp.makeConstraints { $0.edges.equalToSuperview() }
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
        let height = collectionView.contentSize.height
        guard height != previousContentHeight else { return }
        previousContentHeight = height
        invalidateIntrinsicContentSize()
    }

    func update(items: [Item], selectedCodes: Set<String>) {
        guard self.items != items || self.selectedCodes != selectedCodes else { return }
        self.items = items
        self.selectedCodes = selectedCodes
        UIView.performWithoutAnimation {
            collectionView.reloadData()
            collectionView.collectionViewLayout.invalidateLayout()
            collectionView.layoutIfNeeded()
            invalidateIntrinsicContentSize()
        }
    }
}

extension PreferenceTagCollectionView: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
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
            withReuseIdentifier: PreferenceTagCell.reuseIdentifier,
            for: indexPath
        ) as? PreferenceTagCell else {
            return UICollectionViewCell()
        }
        let item = items[indexPath.item]
        let isSelected = selectedCodes.contains(item.code)
        cell.update(
            title: item.title,
            selected: isSelected,
            verticalContentInset: style == .fullWidth
                ? PreferenceTagCell.fullWidthVerticalContentInset
                : PreferenceTagCell.wrappingVerticalContentInset
        )
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        tappedRelay.accept(items[indexPath.item].code)
    }

    func collectionView(
        _ collectionView: UICollectionView,
        layout collectionViewLayout: UICollectionViewLayout,
        sizeForItemAt indexPath: IndexPath
    ) -> CGSize {
        let item = items[indexPath.item]
        let isSelected = selectedCodes.contains(item.code)
        let font = AppTheme.roundedFont(size: 16, weight: isSelected ? .semibold : .regular)
        let verticalContentInset = style == .fullWidth
            ? PreferenceTagCell.fullWidthVerticalContentInset
            : PreferenceTagCell.wrappingVerticalContentInset
        let height = ceil(font.lineHeight + (verticalContentInset * 2))
        if style == .fullWidth {
            return CGSize(width: collectionView.bounds.width, height: height)
        }
        let textWidth = ceil((item.title as NSString).size(withAttributes: [.font: font]).width)
        let checkmarkWidth: CGFloat = isSelected ? 26 : 0
        return CGSize(
            width: min(collectionView.bounds.width, textWidth + 30 + checkmarkWidth),
            height: height
        )
    }
}

private final class PreferenceLeftAlignedFlowLayout: UICollectionViewFlowLayout {
    override func layoutAttributesForElements(
        in rect: CGRect
    ) -> [UICollectionViewLayoutAttributes]? {
        guard let source = super.layoutAttributesForElements(in: rect) else { return nil }
        let attributes = source.compactMap { $0.copy() as? UICollectionViewLayoutAttributes }
        var rowCenterY: CGFloat?
        var nextX = sectionInset.left
        for attribute in attributes where attribute.representedElementCategory == .cell {
            if rowCenterY.map({ abs($0 - attribute.center.y) > 1 }) ?? true {
                rowCenterY = attribute.center.y
                nextX = sectionInset.left
            }
            attribute.frame.origin.x = nextX
            nextX = attribute.frame.maxX + minimumInteritemSpacing
        }
        return attributes
    }
}

private final class PreferenceIntrinsicCollectionView: UICollectionView {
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

private final class PreferenceTagCell: UICollectionViewCell {
    static let reuseIdentifier = "PreferenceTagCell"
    static let wrappingVerticalContentInset: CGFloat = 10
    static let fullWidthVerticalContentInset: CGFloat = 15
    private static let cornerRadius: CGFloat = 16

    private let gradientLayer = CAGradientLayer()
    private let gradientMask = CAShapeLayer()
    private let normalBorderLayer = CAShapeLayer()
    private let titleLabel = UILabel()
    private let checkmarkView: UIImageView = {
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
        contentView.layer.masksToBounds = true
        contentView.preservesSuperviewLayoutMargins = false
        contentView.directionalLayoutMargins = NSDirectionalEdgeInsets(
            top: Self.wrappingVerticalContentInset,
            leading: 15,
            bottom: Self.wrappingVerticalContentInset,
            trailing: 15
        )

        normalBorderLayer.fillColor = UIColor.clear.cgColor
        normalBorderLayer.strokeColor = AppTheme.fieldBorder.cgColor
        normalBorderLayer.lineWidth = 1
        contentView.layer.addSublayer(normalBorderLayer)

        gradientLayer.colors = [AppTheme.gradientStart.cgColor, AppTheme.gradientEnd.cgColor]
        gradientLayer.startPoint = CGPoint(x: 0, y: 0.5)
        gradientLayer.endPoint = CGPoint(x: 1, y: 0.5)
        gradientLayer.mask = gradientMask
        contentView.layer.addSublayer(gradientLayer)

        titleLabel.textColor = AppTheme.secondaryText
        let contentStack = UIStackView(arrangedSubviews: [titleLabel, checkmarkView])
        contentStack.axis = .horizontal
        contentStack.alignment = .center
        contentStack.spacing = 8
        contentView.addSubview(contentStack)
        contentStack.snp.makeConstraints { make in
            make.edges.equalTo(contentView.layoutMarginsGuide)
        }
        checkmarkView.snp.makeConstraints { make in
            make.width.height.equalTo(18)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        contentView.layer.cornerRadius = Self.cornerRadius
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let borderPath = UIBezierPath(
            roundedRect: contentView.bounds.insetBy(dx: 0.5, dy: 0.5),
            cornerRadius: Self.cornerRadius - 0.5
        ).cgPath
        normalBorderLayer.frame = contentView.bounds
        normalBorderLayer.path = borderPath
        gradientLayer.frame = contentView.bounds
        gradientMask.path = borderPath
        gradientMask.fillColor = UIColor.clear.cgColor
        gradientMask.strokeColor = UIColor.black.cgColor
        gradientMask.lineWidth = 1
        CATransaction.commit()
    }

    func update(title: String, selected: Bool, verticalContentInset: CGFloat) {
        titleLabel.text = title
        titleLabel.textColor = selected ? .white : AppTheme.secondaryText
        titleLabel.font = AppTheme.roundedFont(
            size: 16,
            weight: selected ? .semibold : .regular
        )
        checkmarkView.isHidden = !selected
        contentView.directionalLayoutMargins = NSDirectionalEdgeInsets(
            top: verticalContentInset,
            leading: 15,
            bottom: verticalContentInset,
            trailing: 15
        )
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.isHidden = !selected
        normalBorderLayer.isHidden = selected
        CATransaction.commit()
        setNeedsLayout()
        accessibilityLabel = title
        accessibilityTraits = selected ? [.button, .selected] : .button
    }
}
