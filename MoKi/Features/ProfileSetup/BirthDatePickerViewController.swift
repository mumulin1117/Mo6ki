import UIKit
import SnapKit
import RxCocoa
import RxSwift

final class BirthDatePickerViewController: BaseViewController<BirthDatePickerViewModel> {
    private weak var coordinator: AuthCoordinating?
    private let onSelect: (Date) -> Void
    private let choiceSelected = PublishRelay<Int>()

    private let scrollView: UIScrollView = {
        let view = UIScrollView()
        view.alwaysBounceVertical = false
        return view
    }()

    private let contentView = UIView()
    private let fixedHeaderStack = UIStackView()

    private let grabberView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.white.withAlphaComponent(0.32)
        view.layer.cornerRadius = 2.5
        return view
    }()

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.text = "Tu fecha de nacimiento"
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 28, weight: .bold)
        return label
    }()

    private let subtitleLabel: UILabel = {
        let label = UILabel()
        label.text = "Tu fecha de nacimiento completa se mantiene privada."
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 17, weight: .regular)
        return label
    }()

    private let closeButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(UIImage(named: "close_circle_icon"), for: .normal)
        button.imageView?.contentMode = .scaleAspectFit
        button.accessibilityLabel = "Cerrar selector de fecha de nacimiento"
        return button
    }()

    private let formattedDateLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 31, weight: .bold)
        label.textAlignment = .center
        return label
    }()

    private let yearPart = DatePartView(title: "Año")
    private let monthPart = DatePartView(title: "Mes")
    private let dayPart = DatePartView(title: "Día")

    private let sectionTitleLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 18, weight: .bold)
        return label
    }()

    private let previousYearPageButton = BirthDatePickerViewController.makePagerButton(
        imageName: "birth_date_year_previous",
        accessibilityLabel: "Mostrar años anteriores"
    )
    private let nextYearPageButton = BirthDatePickerViewController.makePagerButton(
        imageName: "birth_date_year_next",
        accessibilityLabel: "Mostrar años posteriores"
    )

    private let yearRangeLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 16, weight: .regular)
        label.textAlignment = .center
        return label
    }()

    private let choiceGrid = BirthDateChoiceGridView()
    private let actionButton = GradientButton(
        title: "Siguiente: mes",
        icon: UIImage(named: "profile_disclosure")?.withRenderingMode(.alwaysOriginal),
        iconPlacement: .trailing
    )

    private let cancelButton: UIButton = {
        var configuration = UIButton.Configuration.plain()
        configuration.title = "Cancelar"
        configuration.baseForegroundColor = .white
        let button = UIButton(configuration: configuration)
        button.titleLabel?.font = AppTheme.roundedFont(size: 17, weight: .regular)
        return button
    }()

    private let pagerStack = UIStackView()
    private var hasDisplayedGrid = false

    init(
        viewModel: BirthDatePickerViewModel,
        coordinator: AuthCoordinating,
        onSelect: @escaping (Date) -> Void
    ) {
        self.coordinator = coordinator
        self.onSelect = onSelect
        super.init(viewModel: viewModel)
    }

    override func configureAppearance() {
        super.configureAppearance()
        view.backgroundColor = AppTheme.fieldBackground
    }

    override func buildViewHierarchy() {
        super.buildViewHierarchy()

        let headerStack = UIStackView(arrangedSubviews: [titleLabel, closeButton])
        headerStack.axis = .horizontal
        headerStack.alignment = .center
        headerStack.distribution = .equalSpacing

        let datePartStack = UIStackView(arrangedSubviews: [yearPart, monthPart, dayPart])
        datePartStack.axis = .horizontal
        datePartStack.alignment = .fill
        datePartStack.distribution = .fillEqually
        datePartStack.spacing = 10

        pagerStack.addArrangedSubview(previousYearPageButton)
        pagerStack.addArrangedSubview(yearRangeLabel)
        pagerStack.addArrangedSubview(nextYearPageButton)
        pagerStack.axis = .horizontal
        pagerStack.alignment = .center
        pagerStack.spacing = 10

        let sectionHeader = UIStackView(arrangedSubviews: [sectionTitleLabel, pagerStack])
        sectionHeader.axis = .horizontal
        sectionHeader.alignment = .center
        sectionHeader.distribution = .equalSpacing

        fixedHeaderStack.addArrangedSubview(headerStack)
        fixedHeaderStack.addArrangedSubview(subtitleLabel)
        fixedHeaderStack.axis = .vertical
        fixedHeaderStack.alignment = .fill
        fixedHeaderStack.spacing = 8

        let contentStack = UIStackView(arrangedSubviews: [
            formattedDateLabel,
            datePartStack,
            sectionHeader,
            choiceGrid,
            actionButton,
            cancelButton
        ])
        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 0
        contentStack.setCustomSpacing(28, after: formattedDateLabel)
        contentStack.setCustomSpacing(28, after: datePartStack)
        contentStack.setCustomSpacing(20, after: sectionHeader)
        contentStack.setCustomSpacing(44, after: choiceGrid)
        contentStack.setCustomSpacing(10, after: actionButton)

        view.addSubview(grabberView)
        view.addSubview(fixedHeaderStack)
        view.addSubview(scrollView)
        scrollView.addSubview(contentView)
        contentView.addSubview(contentStack)
        contentStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(UIEdgeInsets(top: 24, left: 24, bottom: 22, right: 24))
        }
        closeButton.snp.makeConstraints { make in
            make.width.height.equalTo(44)
        }
        previousYearPageButton.snp.makeConstraints { make in
            make.width.height.equalTo(44)
        }
        nextYearPageButton.snp.makeConstraints { make in
            make.width.height.equalTo(44)
        }
        cancelButton.snp.makeConstraints { make in
            make.height.greaterThanOrEqualTo(44)
        }
    }

    override func makeConstraints() {
        super.makeConstraints()
        grabberView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.centerX.equalToSuperview()
            make.width.equalTo(44)
            make.height.equalTo(5)
        }
        fixedHeaderStack.snp.makeConstraints { make in
            make.top.equalTo(grabberView.snp.bottom).offset(12)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
        }
        scrollView.snp.makeConstraints { make in
            make.top.equalTo(fixedHeaderStack.snp.bottom).offset(12)
            make.leading.trailing.bottom.equalTo(view.safeAreaLayoutGuide)
        }
        contentView.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide)
            make.width.equalTo(scrollView.frameLayoutGuide)
        }
    }

    override func bindViewModel() {
        super.bindViewModel()
        let dismissTapped = Observable.merge(
            closeButton.rx.tap.asObservable(),
            cancelButton.rx.tap.asObservable()
        )
        let output = viewModel.transform(input: .init(
            choiceSelected: choiceSelected.asObservable(),
            stepSelected: Observable.merge(
                yearPart.tap.map { BirthDatePickerStep.year },
                monthPart.tap.map { BirthDatePickerStep.month },
                dayPart.tap.map { BirthDatePickerStep.day }
            ),
            previousYearPageTapped: previousYearPageButton.rx.tap.asObservable(),
            nextYearPageTapped: nextYearPageButton.rx.tap.asObservable(),
            nextTapped: actionButton.rx.tap.asObservable(),
            cancelTapped: dismissTapped
        ))

        output.formattedDate.drive(formattedDateLabel.rx.text).disposed(by: disposeBag)
        output.yearText.drive(with: self) { owner, text in
            owner.yearPart.update(value: text)
        }.disposed(by: disposeBag)
        output.monthText.drive(with: self) { owner, text in
            owner.monthPart.update(value: text)
        }.disposed(by: disposeBag)
        output.dayText.drive(with: self) { owner, text in
            owner.dayPart.update(value: text)
        }.disposed(by: disposeBag)
        output.step.drive(with: self) { owner, step in
            owner.yearPart.update(active: step == .year)
            owner.monthPart.update(active: step == .month)
            owner.dayPart.update(active: step == .day)
            owner.pagerStack.isHidden = step != .year
        }.disposed(by: disposeBag)
        output.sectionTitle.drive(sectionTitleLabel.rx.text).disposed(by: disposeBag)
        output.gridState
            .drive(with: self) { owner, state in
                owner.updateGrid(with: state)
            }
            .disposed(by: disposeBag)
        output.yearRange.drive(yearRangeLabel.rx.text).disposed(by: disposeBag)
        output.canShowOlderYears.drive(previousYearPageButton.rx.isEnabled).disposed(by: disposeBag)
        output.canShowNewerYears.drive(nextYearPageButton.rx.isEnabled).disposed(by: disposeBag)
        Driver.combineLatest(output.actionTitle, output.step)
            .drive(with: self) { owner, value in
                let assetName = value.1 == .day
                    ? "action_checkmark"
                    : "profile_disclosure"
                owner.actionButton.update(
                    title: value.0,
                    icon: UIImage(named: assetName)?.withRenderingMode(.alwaysOriginal)
                )
            }
            .disposed(by: disposeBag)

        choiceGrid.selectedValue
            .bind(to: choiceSelected)
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in
                switch route {
                case .cancel:
                    owner.coordinator?.dismissDetail()
                case let .selected(date):
                    owner.coordinator?.dismissDetail()
                    owner.onSelect(date)
                }
            }
            .disposed(by: disposeBag)
    }

    private func updateGrid(with state: BirthDateGridState) {
        view.layoutIfNeeded()
        let previousActionOriginY = actionButton.convert(actionButton.bounds, to: view).minY

        choiceGrid.update(
            choices: state.choices,
            columnCount: state.columnCount,
            itemSpacing: CGFloat(state.itemSpacing)
        )
        view.layoutIfNeeded()

        guard hasDisplayedGrid else {
            hasDisplayedGrid = true
            return
        }

        let currentActionOriginY = actionButton.convert(actionButton.bounds, to: view).minY
        let offsetY = previousActionOriginY - currentActionOriginY
        guard abs(offsetY) > 0.5 else { return }

        let offsetTransform = CGAffineTransform(translationX: 0, y: offsetY)
        actionButton.transform = offsetTransform
        cancelButton.transform = offsetTransform
        UIView.animate(
            withDuration: 0.25,
            delay: 0,
            options: [.curveEaseInOut, .beginFromCurrentState, .allowUserInteraction],
            animations: { [weak self] in
                guard let self = self else { return }
                self.actionButton.transform = .identity
                self.cancelButton.transform = .identity
            }
        )
    }

    private static func makePagerButton(
        imageName: String,
        accessibilityLabel: String
    ) -> UIButton {
        let button = UIButton(type: .custom)
        button.setImage(UIImage(named: imageName), for: .normal)
        button.imageView?.contentMode = .center
        button.accessibilityLabel = accessibilityLabel
        return button
    }
}

private final class DatePartView: UIView {
    private let gradientLayer = CAGradientLayer()
    private let titleLabel = UILabel()
    private let valueLabel = UILabel()
    private let tapRelay = PublishRelay<Void>()

    var tap: Observable<Void> { tapRelay.asObservable() }

    init(title: String) {
        super.init(frame: .zero)
        titleLabel.text = title
        titleLabel.textAlignment = .center
        titleLabel.font = AppTheme.roundedFont(size: 15, weight: .regular)
        valueLabel.textAlignment = .center
        valueLabel.font = AppTheme.roundedFont(size: 21, weight: .bold)

        gradientLayer.colors = [AppTheme.gradientStart.cgColor, AppTheme.gradientEnd.cgColor]
        gradientLayer.startPoint = CGPoint(x: 0, y: 0.5)
        gradientLayer.endPoint = CGPoint(x: 1, y: 0.5)
        layer.insertSublayer(gradientLayer, at: 0)
        layer.cornerRadius = 16
        layer.masksToBounds = true

        let stack = UIStackView(arrangedSubviews: [titleLabel, valueLabel])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 4
        addSubview(stack)
        stack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(UIEdgeInsets(top: 12, left: 8, bottom: 12, right: 8))
        }
        let tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        addGestureRecognizer(tapGesture)
        isAccessibilityElement = true
        accessibilityLabel = title
        accessibilityTraits = .button
        update(active: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.frame = bounds
        CATransaction.commit()
    }

    func update(value: String) {
        valueLabel.text = value
        accessibilityValue = value
    }

    func update(active: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.isHidden = !active
        backgroundColor = active ? .clear : AppTheme.fieldBackground
        layer.borderWidth = active ? 0 : 1
        layer.borderColor = AppTheme.fieldBorder.cgColor
        CATransaction.commit()
        titleLabel.textColor = active ? .white : AppTheme.secondaryText
        valueLabel.textColor = .white
        accessibilityTraits = active ? [.button, .selected] : .button
    }

    @objc private func handleTap() {
        tapRelay.accept(())
    }
}

private final class BirthDateChoiceGridView: UIView {
    private let selectedRelay = PublishRelay<Int>()
    private var choices: [BirthDateChoice] = []
    private var columnCount = 3
    private var itemSpacing: CGFloat = 5

    private let collectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 5
        layout.minimumLineSpacing = 5
        let view = UICollectionView(frame: .zero, collectionViewLayout: layout)
        view.backgroundColor = .clear
        view.isScrollEnabled = false
        return view
    }()

    var selectedValue: Observable<Int> { selectedRelay.asObservable() }

    override init(frame: CGRect) {
        super.init(frame: frame)
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(
            BirthDateChoiceCell.self,
            forCellWithReuseIdentifier: BirthDateChoiceCell.reuseIdentifier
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
        let rows = Int(ceil(Double(choices.count) / Double(max(columnCount, 1))))
        let height = CGFloat(rows) * itemHeight + CGFloat(max(0, rows - 1)) * itemSpacing
        return CGSize(width: UIView.noIntrinsicMetric, height: height)
    }

    func update(
        choices: [BirthDateChoice],
        columnCount: Int,
        itemSpacing: CGFloat
    ) {
        let structureChanged = self.columnCount != columnCount
            || self.itemSpacing != itemSpacing
            || self.choices.count != choices.count
            || zip(self.choices, choices).contains {
                $0.value != $1.value || $0.title != $1.title
            }
        self.choices = choices
        self.columnCount = columnCount
        self.itemSpacing = itemSpacing

        guard structureChanged else {
            collectionView.indexPathsForVisibleItems.forEach { indexPath in
                guard let cell = collectionView.cellForItem(at: indexPath) as? BirthDateChoiceCell else {
                    return
                }
                cell.update(choice: choices[indexPath.item])
            }
            return
        }

        UIView.performWithoutAnimation {
            if let layout = collectionView.collectionViewLayout as? UICollectionViewFlowLayout {
                layout.minimumInteritemSpacing = itemSpacing
                layout.minimumLineSpacing = itemSpacing
            }
            collectionView.reloadData()
            collectionView.collectionViewLayout.invalidateLayout()
            collectionView.layoutIfNeeded()
            invalidateIntrinsicContentSize()
        }
    }

    private var itemHeight: CGFloat {
        let regularHeight = AppTheme.roundedFont(size: 18, weight: .regular).lineHeight
        let selectedHeight = AppTheme.roundedFont(size: 18, weight: .semibold).lineHeight
        return ceil(max(regularHeight, selectedHeight)) + 18
    }
}

extension BirthDateChoiceGridView: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    func collectionView(
        _ collectionView: UICollectionView,
        numberOfItemsInSection section: Int
    ) -> Int {
        choices.count
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: BirthDateChoiceCell.reuseIdentifier,
            for: indexPath
        ) as? BirthDateChoiceCell else {
            return UICollectionViewCell()
        }
        cell.update(choice: choices[indexPath.item])
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        selectedRelay.accept(choices[indexPath.item].value)
    }

    func collectionView(
        _ collectionView: UICollectionView,
        layout collectionViewLayout: UICollectionViewLayout,
        sizeForItemAt indexPath: IndexPath
    ) -> CGSize {
        let spacing = CGFloat(max(0, columnCount - 1)) * itemSpacing
        let width = floor((collectionView.bounds.width - spacing) / CGFloat(columnCount))
        return CGSize(width: max(0, width), height: itemHeight)
    }
}

private final class BirthDateChoiceCell: UICollectionViewCell {
    static let reuseIdentifier = "BirthDateChoiceCell"

    private let gradientLayer = CAGradientLayer()
    private let titleLabel = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = AppTheme.fieldBackground
        contentView.layer.borderColor = AppTheme.fieldBorder.cgColor
        contentView.layer.borderWidth = 1
        contentView.layer.cornerRadius = 13
        contentView.layer.masksToBounds = true
        gradientLayer.colors = [AppTheme.gradientStart.cgColor, AppTheme.gradientEnd.cgColor]
        gradientLayer.startPoint = CGPoint(x: 0, y: 0.5)
        gradientLayer.endPoint = CGPoint(x: 1, y: 0.5)
        contentView.layer.insertSublayer(gradientLayer, at: 0)

        titleLabel.textAlignment = .center
        titleLabel.font = AppTheme.roundedFont(size: 18, weight: .regular)
        contentView.addSubview(titleLabel)
        titleLabel.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(
                UIEdgeInsets(top: 9, left: 8, bottom: 9, right: 8)
            )
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.frame = contentView.bounds
        CATransaction.commit()
    }

    func update(choice: BirthDateChoice) {
        titleLabel.text = choice.title
        titleLabel.textColor = .white
        titleLabel.font = AppTheme.roundedFont(
            size: 18,
            weight: choice.isSelected ? .semibold : .regular
        )
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradientLayer.isHidden = !choice.isSelected
        contentView.layer.borderWidth = choice.isSelected ? 0 : 1
        CATransaction.commit()
        accessibilityLabel = choice.title
        accessibilityTraits = choice.isSelected ? [.button, .selected] : .button
    }
}
