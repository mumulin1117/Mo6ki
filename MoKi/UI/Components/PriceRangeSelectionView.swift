import UIKit
import SnapKit
import RxCocoa
import RxSwift

final class PriceRangeSelectionView: UIView {
    struct Configuration {
        let lowerBound: Int
        let upperBound: Int
        let step: Int
        let valuePrefix: String
        let unitText: String?
        let minimumTitle: String
        let maximumTitle: String
        let dragInstruction: String
        let rangeInstruction: String?

        init(
            lowerBound: Int,
            upperBound: Int,
            step: Int,
            valuePrefix: String = "",
            unitText: String? = nil,
            minimumTitle: String = "Mínimo",
            maximumTitle: String = "Máximo",
            dragInstruction: String = "Arrastra cualquiera de los controles para definir el rango.",
            rangeInstruction: String? = nil
        ) {
            precondition(step > 0 && upperBound - lowerBound >= step)
            self.lowerBound = lowerBound
            self.upperBound = upperBound
            self.step = step
            self.valuePrefix = valuePrefix
            self.unitText = unitText
            self.minimumTitle = minimumTitle
            self.maximumTitle = maximumTitle
            self.dragInstruction = dragInstruction
            self.rangeInstruction = rangeInstruction
        }
    }

    private let configuration: Configuration
    private let valueRelay = PublishRelay<(Int, Int)>()
    private let disposeBag = DisposeBag()

    private let summaryLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 48, weight: .bold)
        label.textAlignment = .center
        return label
    }()
    private let unitLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 16, weight: .regular)
        label.textAlignment = .center
        return label
    }()
    private let minimumValueLabel = UILabel()
    private let maximumValueLabel = UILabel()
    private let rangeSlider: PriceRangeSliderControl
    private let minimumBoundLabel = PriceRangeSelectionView.makeCaption("")
    private let maximumBoundLabel = PriceRangeSelectionView.makeCaption("")
    private let dragInstructionLabel = PriceRangeSelectionView.makeCaption("")
    private let fitInstructionLabel = PriceRangeSelectionView.makeCaption("")
    var valueChanged: Observable<(Int, Int)> { valueRelay.asObservable() }

    init(
        configuration: Configuration,
        initialMinimum: Int,
        initialMaximum: Int
    ) {
        self.configuration = configuration
        rangeSlider = PriceRangeSliderControl(
            lowerBound: configuration.lowerBound,
            upperBound: configuration.upperBound,
            step: configuration.step,
            initialMinimum: initialMinimum,
            initialMaximum: initialMaximum,
            valuePrefix: configuration.valuePrefix
        )
        super.init(frame: .zero)
        unitLabel.text = configuration.unitText
        unitLabel.isHidden = configuration.unitText == nil
        minimumBoundLabel.text = formatted(configuration.lowerBound)
        maximumBoundLabel.text = formatted(configuration.upperBound)
        dragInstructionLabel.text = configuration.dragInstruction
        fitInstructionLabel.text = configuration.rangeInstruction
        fitInstructionLabel.isHidden = configuration.rangeInstruction == nil

        let valueCards = UIStackView(arrangedSubviews: [
            makeValueCard(title: configuration.minimumTitle, valueLabel: minimumValueLabel),
            makeValueCard(title: configuration.maximumTitle, valueLabel: maximumValueLabel)
        ])
        valueCards.axis = .horizontal
        valueCards.alignment = .fill
        valueCards.distribution = .fillEqually
        valueCards.spacing = 12

        let boundsStack = UIStackView(arrangedSubviews: [minimumBoundLabel, maximumBoundLabel])
        boundsStack.axis = .horizontal
        boundsStack.distribution = .equalSpacing

        let contentStack = UIStackView(arrangedSubviews: [
            summaryLabel,
            unitLabel,
            valueCards,
            rangeSlider,
            boundsStack,
            dragInstructionLabel,
            fitInstructionLabel
        ])
        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 0
        contentStack.setCustomSpacing(6, after: summaryLabel)
        contentStack.setCustomSpacing(28, after: unitLabel)
        contentStack.setCustomSpacing(28, after: valueCards)
        contentStack.setCustomSpacing(4, after: rangeSlider)
        contentStack.setCustomSpacing(24, after: boundsStack)
        contentStack.setCustomSpacing(14, after: dragInstructionLabel)
        addSubview(contentStack)

        contentStack.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        rangeSlider.snp.makeConstraints { make in
            make.height.equalTo(48)
        }
        dragInstructionLabel.textAlignment = .center
        fitInstructionLabel.textAlignment = .center

        rangeSlider.valueChanged
            .bind(with: self) { owner, value in
                owner.updateLabels(minimum: value.0, maximum: value.1)
                owner.valueRelay.accept(value)
            }
            .disposed(by: disposeBag)

        update(minimum: initialMinimum, maximum: initialMaximum)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    func update(minimum: Int, maximum: Int) {
        let normalizedMinimum = max(
            configuration.lowerBound,
            min(minimum, configuration.upperBound - configuration.step)
        )
        let normalizedMaximum = max(
            normalizedMinimum + configuration.step,
            min(maximum, configuration.upperBound)
        )
        rangeSlider.update(minimum: normalizedMinimum, maximum: normalizedMaximum)
        updateLabels(minimum: normalizedMinimum, maximum: normalizedMaximum)
    }

    private func updateLabels(minimum: Int, maximum: Int) {
        summaryLabel.text = "\(formatted(minimum))–\(formatted(maximum))"
        minimumValueLabel.text = formatted(minimum)
        maximumValueLabel.text = formatted(maximum)
    }

    private func formatted(_ value: Int) -> String {
        "\(configuration.valuePrefix)\(value)"
    }

    private func makeValueCard(title: String, valueLabel: UILabel) -> UIView {
        let titleLabel = Self.makeCaption(title)
        titleLabel.font = AppTheme.roundedFont(size: 16, weight: .regular)
        valueLabel.textColor = AppTheme.primaryText
        valueLabel.font = AppTheme.roundedFont(size: 22, weight: .bold)

        let stack = UIStackView(arrangedSubviews: [titleLabel, valueLabel])
        stack.axis = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        let container = UIView()
        container.backgroundColor = UIColor.white.withAlphaComponent(0.05)
        container.layer.cornerRadius = 18
        container.layer.borderWidth = 1
        container.layer.borderColor = AppTheme.fieldBorder.cgColor
        container.addSubview(stack)
        stack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(18)
        }
        container.snp.makeConstraints { make in
            make.height.greaterThanOrEqualTo(92)
        }
        return container
    }

    private static func makeCaption(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 14, weight: .regular)
        return label
    }

}

private final class PriceRangeSliderControl: UIControl {
    private enum ActiveThumb {
        case minimum
        case maximum
        case overlapping
    }

    private let valueRelay = PublishRelay<(Int, Int)>()
    private let baseTrack = UIView()
    private let selectedTrack = UIView()
    private let selectedTrackGradient = CAGradientLayer()
    private let minimumThumb = UIView()
    private let maximumThumb = UIView()
    private let lowerBound: Int
    private let upperBound: Int
    private let step: Int
    private let valuePrefix: String
    private var minimumValue: Int
    private var maximumValue: Int
    private var activeThumb: ActiveThumb?
    private var touchStartX: CGFloat = 0
    private var trackingInitialMinimum: Int
    private var trackingInitialMaximum: Int

    var valueChanged: Observable<(Int, Int)> { valueRelay.asObservable() }

    init(
        lowerBound: Int,
        upperBound: Int,
        step: Int,
        initialMinimum: Int,
        initialMaximum: Int,
        valuePrefix: String
    ) {
        self.lowerBound = lowerBound
        self.upperBound = upperBound
        self.step = step
        self.valuePrefix = valuePrefix
        minimumValue = initialMinimum
        maximumValue = initialMaximum
        trackingInitialMinimum = initialMinimum
        trackingInitialMaximum = initialMaximum
        super.init(frame: .zero)
        baseTrack.backgroundColor = AppTheme.fieldBorder
        baseTrack.layer.cornerRadius = 3.5
        selectedTrack.layer.cornerRadius = 3.5
        selectedTrack.layer.masksToBounds = true
        selectedTrackGradient.colors = [
            AppTheme.gradientStart.cgColor,
            AppTheme.gradientEnd.cgColor
        ]
        selectedTrackGradient.startPoint = CGPoint(x: 0, y: 0.5)
        selectedTrackGradient.endPoint = CGPoint(x: 1, y: 0.5)
        selectedTrack.layer.addSublayer(selectedTrackGradient)
        minimumThumb.backgroundColor = AppTheme.gradientStart
        maximumThumb.backgroundColor = AppTheme.gradientEnd
        [baseTrack, selectedTrack, minimumThumb, maximumThumb].forEach {
            $0.isUserInteractionEnabled = false
        }
        [minimumThumb, maximumThumb].forEach {
            $0.layer.cornerRadius = 7
        }
        addSubview(baseTrack)
        addSubview(selectedTrack)
        addSubview(minimumThumb)
        addSubview(maximumThumb)
        isAccessibilityElement = true
        accessibilityLabel = "Rango de precios"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateRangeFrames()
    }

    private func updateRangeFrames() {
        let trackFrame = CGRect(x: 12, y: (bounds.height - 7) / 2, width: max(0, bounds.width - 24), height: 7)
        baseTrack.frame = trackFrame
        let minimumX = xPosition(for: minimumValue)
        let maximumX = xPosition(for: maximumValue)
        selectedTrack.frame = CGRect(
            x: minimumX,
            y: trackFrame.minY,
            width: max(0, maximumX - minimumX),
            height: trackFrame.height
        )
        minimumThumb.frame = CGRect(x: minimumX - 7, y: bounds.midY - 7, width: 14, height: 14)
        maximumThumb.frame = CGRect(x: maximumX - 7, y: bounds.midY - 7, width: 14, height: 14)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        selectedTrackGradient.frame = selectedTrack.bounds
        CATransaction.commit()
    }

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        let point = touch.location(in: self)
        touchStartX = point.x
        trackingInitialMinimum = minimumValue
        trackingInitialMaximum = maximumValue
        let minimumDistance = abs(point.x - xPosition(for: minimumValue))
        let maximumDistance = abs(point.x - xPosition(for: maximumValue))
        if abs(minimumDistance - maximumDistance) < 1 {
            activeThumb = .overlapping
        } else {
            activeThumb = minimumDistance < maximumDistance ? .minimum : .maximum
        }
        return true
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        let point = touch.location(in: self)
        if activeThumb == .overlapping {
            let delta = point.x - touchStartX
            guard abs(delta) >= 2 else { return true }
            activeThumb = delta < 0 ? .minimum : .maximum
        }
        let value = steppedValue(for: point.x)
        switch activeThumb {
        case .minimum:
            maximumValue = trackingInitialMaximum
            minimumValue = min(value, trackingInitialMaximum - step)
        case .maximum:
            minimumValue = trackingInitialMinimum
            maximumValue = max(value, trackingInitialMinimum + step)
        case .overlapping, .none:
            return true
        }
        updateRangeFrames()
        accessibilityValue = "\(valuePrefix)\(minimumValue) a \(valuePrefix)\(maximumValue)"
        valueRelay.accept((minimumValue, maximumValue))
        sendActions(for: .valueChanged)
        return true
    }

    override func endTracking(_ touch: UITouch?, with event: UIEvent?) {
        activeThumb = nil
    }

    override func cancelTracking(with event: UIEvent?) {
        activeThumb = nil
    }

    func update(minimum: Int, maximum: Int) {
        guard !isTracking else { return }
        minimumValue = minimum
        maximumValue = maximum
        accessibilityValue = "\(valuePrefix)\(minimum) a \(valuePrefix)\(maximum)"
        updateRangeFrames()
    }

    private func xPosition(for value: Int) -> CGFloat {
        let width = max(0, bounds.width - 24)
        let valueRange = max(1, upperBound - lowerBound)
        return 12 + width * CGFloat(value - lowerBound) / CGFloat(valueRange)
    }

    private func steppedValue(for x: CGFloat) -> Int {
        let width = max(1, bounds.width - 24)
        let progress = min(max((x - 12) / width, 0), 1)
        let rawValue = CGFloat(lowerBound) + progress * CGFloat(upperBound - lowerBound)
        let stepOffset = ((rawValue - CGFloat(lowerBound)) / CGFloat(step)).rounded()
        let steppedValue = lowerBound + Int(stepOffset) * step
        return min(max(steppedValue, lowerBound), upperBound)
    }
}
