import UIKit
import SnapKit

final class MyDinnersSegmentControl: UIControl {
    private let selectionView = UIView()
    private let gradientLayer = CAGradientLayer()
    private let labels = MyDinnersCategory.allCases.map { _ in UILabel() }
    private let buttons = MyDinnersCategory.allCases.map { _ in UIButton(type: .custom) }
    private var counts = MyDinnersCategory.allCases.map { _ in 0 }

    private(set) var selectedIndex = MyDinnersCategory.upcoming.rawValue

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = AppTheme.fieldBackground
        layer.cornerRadius = 22
        clipsToBounds = true

        gradientLayer.colors = [AppTheme.gradientStart.cgColor, AppTheme.gradientEnd.cgColor]
        gradientLayer.startPoint = CGPoint(x: 0, y: 0.5)
        gradientLayer.endPoint = CGPoint(x: 1, y: 0.5)
        selectionView.layer.addSublayer(gradientLayer)
        selectionView.layer.cornerRadius = 18
        selectionView.clipsToBounds = true
        addSubview(selectionView)

        let labelStack = UIStackView(arrangedSubviews: labels)
        labelStack.axis = .horizontal
        labelStack.distribution = .fillEqually
        labelStack.isUserInteractionEnabled = false
        addSubview(labelStack)
        labelStack.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        for (index, button) in buttons.enumerated() {
            button.tag = index
            button.addTarget(self, action: #selector(didTapButton(_:)), for: .touchUpInside)
            addSubview(button)
        }
        updateLabels()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let itemWidth = bounds.width / CGFloat(labels.count)
        let inset: CGFloat = 6
        selectionView.frame = CGRect(
            x: CGFloat(selectedIndex) * itemWidth + inset,
            y: inset,
            width: itemWidth - inset * 2,
            height: bounds.height - inset * 2
        )
        gradientLayer.frame = selectionView.bounds
        for (index, button) in buttons.enumerated() {
            button.frame = CGRect(
                x: CGFloat(index) * itemWidth,
                y: 0,
                width: itemWidth,
                height: bounds.height
            )
        }
    }

    func update(counts: [Int]) {
        self.counts = MyDinnersCategory.allCases.indices.map { index in
            counts.indices.contains(index) ? counts[index] : 0
        }
        updateLabels()
    }

    func setSelectedIndex(_ index: Int, animated: Bool) {
        guard labels.indices.contains(index) else { return }
        selectedIndex = index
        updateLabels()
        let changes = { [weak self] in
            guard let self = self else { return }
            self.layoutSubviews()
        }
        if animated {
            UIView.animate(
                withDuration: 0.28,
                delay: 0,
                options: [.curveEaseInOut, .beginFromCurrentState, .allowUserInteraction],
                animations: changes
            )
        } else {
            changes()
        }
    }

    private func updateLabels() {
        for (index, category) in MyDinnersCategory.allCases.enumerated() {
            let title = category.title
            let fullText = "\(title)  \(counts[index])"
            let text = NSMutableAttributedString(
                string: fullText,
                attributes: [
                    .font: AppTheme.roundedFont(size: 15, weight: .regular),
                    .foregroundColor: index == selectedIndex
                        ? AppTheme.primaryText
                        : AppTheme.secondaryText
                ]
            )
            let countRange = (fullText as NSString).range(of: "\(counts[index])")
            text.addAttributes(
                [
                    .font: AppTheme.roundedFont(size: 11, weight: .medium),
                    .baselineOffset: 5
                ],
                range: countRange
            )
            labels[index].attributedText = text
            labels[index].textAlignment = .center
        }
    }

    @objc private func didTapButton(_ sender: UIButton) {
        guard selectedIndex != sender.tag else { return }
        selectedIndex = sender.tag
        sendActions(for: .valueChanged)
    }
}
