import UIKit
import SnapKit
import RxCocoa
import RxSwift

final class LocationPickerViewController: BaseViewController<LocationPickerViewModel> {
    private let onRoute: (LocationPickerRoute) -> Void
    private let locationSelected = PublishRelay<DiscoverLocation>()

    private let grabberView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.white.withAlphaComponent(0.32)
        view.layer.cornerRadius = 2.5
        return view
    }()

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.text = "Tu ciudad"
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 28, weight: .bold)
        return label
    }()

    private let subtitleLabel: UILabel = {
        let label = UILabel()
        label.text = "Encuentra tu próxima mesa cerca de casa."
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 17, weight: .regular)
        label.numberOfLines = 0
        return label
    }()

    private let instructionLabel: UILabel = {
        let label = UILabel()
        label.text = "Elige manualmente. No necesitamos tu ubicación exacta."
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 15, weight: .regular)
        label.numberOfLines = 0
        return label
    }()

    private let closeButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(
            UIImage(named: "close_circle_icon")?.withRenderingMode(.alwaysOriginal),
            for: .normal
        )
        button.imageView?.contentMode = .scaleAspectFit
        button.accessibilityLabel = "Cerrar selector de ciudad"
        return button
    }()

    private let scrollView: UIScrollView = {
        let view = UIScrollView()
        view.alwaysBounceVertical = false
        return view
    }()

    private let contentView = UIView()
    private let optionStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 12
        return stack
    }()

    init(
        viewModel: LocationPickerViewModel,
        onRoute: @escaping (LocationPickerRoute) -> Void
    ) {
        self.onRoute = onRoute
        super.init(viewModel: viewModel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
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

        let headingStack = UIStackView(arrangedSubviews: [headerStack, subtitleLabel])
        headingStack.axis = .vertical
        headingStack.alignment = .fill
        headingStack.spacing = 8

        let contentStack = UIStackView(arrangedSubviews: [instructionLabel, optionStack])
        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 20

        view.addSubview(grabberView)
        view.addSubview(headingStack)
        view.addSubview(scrollView)
        scrollView.addSubview(contentView)
        contentView.addSubview(contentStack)

        grabberView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.centerX.equalToSuperview()
            make.width.equalTo(44)
            make.height.equalTo(5)
        }
        headingStack.snp.makeConstraints { make in
            make.top.equalTo(grabberView.snp.bottom).offset(12)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
        }
        closeButton.snp.makeConstraints { make in
            make.width.height.equalTo(44)
        }
        scrollView.snp.makeConstraints { make in
            make.top.equalTo(headingStack.snp.bottom).offset(28)
            make.leading.trailing.bottom.equalTo(view.safeAreaLayoutGuide)
        }
        contentView.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide)
            make.width.equalTo(scrollView.frameLayoutGuide)
        }
        contentStack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(
                UIEdgeInsets(top: 0, left: 24, bottom: 24, right: 24)
            )
        }
    }

    override func bindViewModel() {
        super.bindViewModel()
        let output = viewModel.transform(input: .init(
            locationSelected: locationSelected.asObservable(),
            closeTapped: closeButton.rx.tap.asObservable()
        ))

        output.options
            .drive(with: self) { owner, options in
                owner.updateOptions(options)
            }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in
                owner.onRoute(route)
            }
            .disposed(by: disposeBag)
    }

    private func updateOptions(_ options: [LocationPickerOption]) {
        optionStack.arrangedSubviews.forEach { view in
            optionStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        options.forEach { option in
            let control = LocationOptionControl(option: option)
            optionStack.addArrangedSubview(control)
            control.snp.makeConstraints { make in
                make.height.greaterThanOrEqualTo(86)
            }
            control.rx.controlEvent(.touchUpInside)
                .map { option.location }
                .bind(to: locationSelected)
                .disposed(by: disposeBag)
        }
    }
}

private final class LocationOptionControl: UIControl {
    init(option: LocationPickerOption) {
        super.init(frame: .zero)

        backgroundColor = option.isSelected
            ? AppTheme.accent.withAlphaComponent(0.16)
            : UIColor.white.withAlphaComponent(0.04)
        layer.cornerRadius = 20
        layer.borderWidth = 1.5
        layer.borderColor = (
            option.isSelected ? AppTheme.accent : AppTheme.fieldBorder
        ).cgColor

        let locationIcon = UIImageView(
            image: UIImage(
                named: option.isSelected
                    ? "location_option_symbol_selected"
                    : "location_option_symbol"
            )?.withRenderingMode(.alwaysOriginal)
        )
        locationIcon.contentMode = .scaleAspectFit

        let cityLabel = UILabel()
        cityLabel.text = option.location.city
        cityLabel.textColor = AppTheme.primaryText
        cityLabel.font = AppTheme.roundedFont(size: 20, weight: .semibold)

        let selectionIcon = UIImageView(
            image: UIImage(
                named: option.isSelected
                    ? "location_option_check_selected"
                    : "location_option_check"
            )?.withRenderingMode(.alwaysOriginal)
        )
        selectionIcon.contentMode = .scaleAspectFit

        let stack = UIStackView(arrangedSubviews: [locationIcon, cityLabel, selectionIcon])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 16
        stack.isUserInteractionEnabled = false
        addSubview(stack)
        stack.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(
                UIEdgeInsets(top: 18, left: 20, bottom: 18, right: 20)
            )
        }
        locationIcon.snp.makeConstraints { make in
            make.width.height.equalTo(42)
        }
        selectionIcon.snp.makeConstraints { make in
            make.width.height.equalTo(24)
        }

        accessibilityLabel = option.location.city
        accessibilityValue = option.isSelected ? "Seleccionada" : nil
        accessibilityTraits = option.isSelected ? [.button, .selected] : .button
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }
}
