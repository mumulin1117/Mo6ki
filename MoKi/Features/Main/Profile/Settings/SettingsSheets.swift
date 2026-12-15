import RxCocoa
import RxSwift
import SnapKit
import UIKit

final class SheetHeaderView: UIView {
    let closeButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(
            UIImage(named: "close_circle_icon")?.withRenderingMode(.alwaysOriginal),
            for: .normal
        )
        button.accessibilityLabel = "Cerrar"
        return button
    }()
    private let grabber = UIView()
    private let titleLabel = UILabel()

    init(title: String) {
        super.init(frame: .zero)
        grabber.backgroundColor = UIColor.white.withAlphaComponent(0.32)
        grabber.layer.cornerRadius = 2.5
        titleLabel.text = title
        titleLabel.textColor = .white
        titleLabel.font = AppTheme.roundedFont(size: 28, weight: .bold)
        titleLabel.numberOfLines = 0
        [grabber, titleLabel, closeButton].forEach(addSubview)
        grabber.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.centerX.equalToSuperview()
            make.width.equalTo(44)
            make.height.equalTo(5)
        }
        titleLabel.snp.makeConstraints { make in
            make.top.equalTo(grabber.snp.bottom).offset(12)
            make.leading.equalToSuperview().offset(24)
            make.bottom.equalToSuperview()
        }
        closeButton.snp.makeConstraints { make in
            make.leading.greaterThanOrEqualTo(titleLabel.snp.trailing).offset(12)
            make.trailing.equalToSuperview().inset(24)
            make.centerY.equalTo(titleLabel)
            make.width.height.equalTo(44)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }
}

final class ContactSupportSheetViewController: BaseViewController<ContactSupportViewModel> {
    private let onRoute: (ContactSupportRoute) -> Void
    private let header = SheetHeaderView(title: "Nota de ayuda")
    private let promptLabel = SettingsSheetUI.label(
        "¿Qué sucedió?", size: 17, weight: .regular, color: AppTheme.secondaryText
    )
    private let textView = FormTextView(placeholder: "")
    private let noteLabel = SettingsSheetUI.label(
        "Esta nota privada permanece en este dispositivo y no se envía al equipo de soporte.",
        size: 15, weight: .regular, color: AppTheme.secondaryText
    )
    private let saveButton = GradientButton(title: "Guardar nota")

    init(viewModel: ContactSupportViewModel, onRoute: @escaping (ContactSupportRoute) -> Void) {
        self.onRoute = onRoute
        super.init(viewModel: viewModel)
    }
    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }

    override func configureAppearance() { view.backgroundColor = AppTheme.fieldBackground }

    override func buildViewHierarchy() {
        let stack = UIStackView(arrangedSubviews: [header, promptLabel, textView, noteLabel, saveButton])
        stack.axis = .vertical
        stack.spacing = 18
        stack.setCustomSpacing(42, after: header)
        stack.setCustomSpacing(12, after: promptLabel)
        stack.setCustomSpacing(28, after: textView)
        view.addSubview(stack)
        stack.snp.makeConstraints { make in
            make.top.leading.trailing.equalTo(view.safeAreaLayoutGuide)
            make.bottom.lessThanOrEqualTo(view.safeAreaLayoutGuide).inset(20)
        }
        promptLabel.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview().inset(24)
        }
        textView.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview().inset(24)
            make.height.equalTo(140)
        }
        noteLabel.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview().inset(24)
        }
        saveButton.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview().inset(24)
            make.height.equalTo(58)
        }
    }
    override func makeConstraints() {}

    override func bindViewModel() {
        let output = viewModel.transform(input: .init(
            text: textView.rx.text.orEmpty.asObservable(),
            saveTapped: saveButton.rx.tap.asObservable(),
            closeTapped: header.closeButton.rx.tap.asObservable()
        ))
        output.isSaveEnabled.drive(saveButton.rx.isEnabled).disposed(by: disposeBag)
        output.route.emit(onNext: onRoute).disposed(by: disposeBag)
    }
}

final class ReportConcernSheetViewController: BaseViewController<ReportConcernViewModel> {
    private let onRoute: (ReportConcernRoute) -> Void
    private let header = SheetHeaderView(title: "Reportar un problema")
    private let categoryRelay = PublishRelay<ReportConcernViewModel.Category>()
    private let promptLabel = SettingsSheetUI.label(
        "", size: 19, weight: .regular, color: AppTheme.secondaryText
    )
    private let detailsLabel = SettingsSheetUI.label(
        "Detalles (opcional)", size: 17, weight: .regular,
        color: AppTheme.secondaryText
    )
    private let detailsView = FormTextView(placeholder: "")
    private let noticeLabel = SettingsSheetUI.label(
        "", size: 15, weight: .regular, color: AppTheme.secondaryText
    )
    private let saveButton = GradientButton(
        title: "Guardar denuncia", icon: UIImage(named: "right_arrow_icon")?.withRenderingMode(.alwaysOriginal),
        iconPlacement: .trailing
    )
    private let categoryButtons: [ReportConcernViewModel.Category: UIButton]

    init(viewModel: ReportConcernViewModel, onRoute: @escaping (ReportConcernRoute) -> Void) {
        self.onRoute = onRoute
        categoryButtons = Dictionary(uniqueKeysWithValues: ReportConcernViewModel.Category.allCases.map {
            let button = UIButton(type: .custom)
            button.setTitle($0.rawValue, for: .normal)
            button.setTitleColor(AppTheme.secondaryText, for: .normal)
            button.titleLabel?.font = AppTheme.roundedFont(size: 17, weight: .regular)
            button.contentHorizontalAlignment = .leading
            button.contentEdgeInsets = UIEdgeInsets(top: 0, left: 20, bottom: 0, right: 20)
            button.layer.cornerRadius = 20
            button.layer.borderWidth = 1
            button.layer.borderColor = AppTheme.fieldBorder.cgColor
            return ($0, button)
        })
        super.init(viewModel: viewModel)
    }
    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }

    override func configureAppearance() { view.backgroundColor = AppTheme.fieldBackground }

    override func buildViewHierarchy() {
        let scrollView = UIScrollView()
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 12
        view.addSubview(scrollView)
        scrollView.addSubview(header)
        scrollView.addSubview(stack)
        stack.addArrangedSubview(promptLabel)
        stack.setCustomSpacing(24, after: stack.arrangedSubviews.last!)
        ReportConcernViewModel.Category.allCases.forEach { category in
            guard let button = categoryButtons[category] else { return }
            stack.addArrangedSubview(button)
            button.snp.makeConstraints { $0.height.equalTo(66) }
            button.rx.tap.map { category }.bind(to: categoryRelay).disposed(by: disposeBag)
        }
        stack.setCustomSpacing(28, after: stack.arrangedSubviews.last!)
        stack.addArrangedSubview(detailsLabel)
        stack.addArrangedSubview(detailsView)
        stack.setCustomSpacing(24, after: detailsView)
        stack.addArrangedSubview(noticeLabel)
        stack.setCustomSpacing(24, after: stack.arrangedSubviews.last!)
        stack.addArrangedSubview(saveButton)
        scrollView.snp.makeConstraints { $0.edges.equalTo(view.safeAreaLayoutGuide) }
        header.snp.makeConstraints { make in
            make.top.equalTo(scrollView.contentLayoutGuide)
            make.leading.trailing.equalTo(scrollView.frameLayoutGuide)
        }
        stack.snp.makeConstraints { make in
            make.top.equalTo(header.snp.bottom).offset(40)
            make.leading.trailing.equalTo(scrollView.frameLayoutGuide).inset(24)
            make.bottom.equalTo(scrollView.contentLayoutGuide).inset(20)
        }
        detailsView.snp.makeConstraints { $0.height.equalTo(138) }
        saveButton.snp.makeConstraints { $0.height.equalTo(58) }
    }
    override func makeConstraints() {}

    override func bindViewModel() {
        let output = viewModel.transform(input: .init(
            category: categoryRelay.asObservable(),
            details: detailsView.rx.text.orEmpty.asObservable(),
            saveTapped: saveButton.rx.tap.asObservable(),
            closeTapped: header.closeButton.rx.tap.asObservable()
        ))
        output.selectedCategory
            .drive(with: self) { owner, selected in owner.render(selected) }
            .disposed(by: disposeBag)
        output.promptText
            .drive(promptLabel.rx.text)
            .disposed(by: disposeBag)
        output.showsClassification
            .drive(with: self) { owner, showsClassification in
                owner.categoryButtons.values.forEach { $0.isHidden = !showsClassification }
                owner.detailsLabel.isHidden = !showsClassification
                owner.detailsView.isHidden = !showsClassification
            }
            .disposed(by: disposeBag)
        output.noticeText
            .drive(noticeLabel.rx.text)
            .disposed(by: disposeBag)
        output.isSubmitting
            .map(!)
            .drive(saveButton.rx.isEnabled)
            .disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in owner.showToast(message: message) }
            .disposed(by: disposeBag)
        output.route.emit(onNext: onRoute).disposed(by: disposeBag)
    }

    private func render(_ selected: ReportConcernViewModel.Category) {
        categoryButtons.forEach { category, button in
            button.setTitleColor(category == selected ? .white : AppTheme.secondaryText, for: .normal)
            button.layer.borderColor = (category == selected ? AppTheme.accent : AppTheme.fieldBorder).cgColor
            button.backgroundColor = category == selected ? AppTheme.accent.withAlphaComponent(0.10) : .clear
        }
    }
}

final class AccountConfirmationSheetViewController:
    BaseViewController<AccountConfirmationViewModel>, SheetContentHeightProviding {
    private let onRoute: (AccountConfirmationRoute) -> Void
    private let header: SheetHeaderView
    private let bodyLabel: UILabel
    private let secondaryLabel: UILabel
    private let confirmButton: GradientButton
    private let keepButton = UIButton(type: .system)

    init(
        viewModel: AccountConfirmationViewModel,
        onRoute: @escaping (AccountConfirmationRoute) -> Void
    ) {
        self.onRoute = onRoute
        switch viewModel.kind {
        case .signOut:
            header = SheetHeaderView(title: "¿Cerrar sesión?")
            bodyLabel = SettingsSheetUI.label(
                "¿Cerrar esta sesión? Tu cuenta local y tus planes se conservarán para el próximo inicio de sesión.",
                size: 20, weight: .regular, color: AppTheme.secondaryText
            )
            secondaryLabel = SettingsSheetUI.label("", size: 15, weight: .regular, color: AppTheme.secondaryText)
            confirmButton = GradientButton(
                title: "Cerrar sesión", icon: UIImage(named: "right_arrow_icon")?.withRenderingMode(.alwaysOriginal),
                iconPlacement: .trailing
            )
            keepButton.isHidden = true
        case .deleteAccount:
            header = SheetHeaderView(title: "¿Eliminar tu cuenta?")
            bodyLabel = SettingsSheetUI.label(
                "¿Eliminar tu perfil, amistades, mensajes y actividad de monedas? Esta acción no se puede deshacer.",
                size: 20, weight: .regular, color: AppTheme.secondaryText
            )
            secondaryLabel = SettingsSheetUI.label(
                "Se revocarán tus identidades de inicio de sesión y sesiones. Los registros históricos que deban conservarse se anonimizarán.",
                size: 15, weight: .regular, color: AppTheme.secondaryText
            )
            confirmButton = GradientButton(
                title: "Eliminar cuenta", icon: UIImage(named: "right_arrow_icon")?.withRenderingMode(.alwaysOriginal),
                iconPlacement: .trailing
            )
            keepButton.setTitle("Conservar cuenta", for: .normal)
            keepButton.setTitleColor(.white, for: .normal)
            keepButton.titleLabel?.font = AppTheme.roundedFont(size: 17, weight: .regular)
        }
        super.init(viewModel: viewModel)
    }
    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }

    override func configureAppearance() { view.backgroundColor = AppTheme.fieldBackground }

    override func buildViewHierarchy() {
        let stack = UIStackView(arrangedSubviews: [
            header, bodyLabel, secondaryLabel, confirmButton, keepButton
        ])
        stack.axis = .vertical
        stack.spacing = 20
        stack.setCustomSpacing(42, after: header)
        stack.setCustomSpacing(28, after: bodyLabel)
        view.addSubview(stack)
        stack.snp.makeConstraints { make in
            make.top.leading.trailing.equalTo(view.safeAreaLayoutGuide)
            make.bottom.equalTo(view.safeAreaLayoutGuide).inset(18)
        }
        [bodyLabel, secondaryLabel, confirmButton, keepButton].forEach { item in
            item.snp.makeConstraints { make in make.leading.trailing.equalToSuperview().inset(24) }
        }
        confirmButton.snp.makeConstraints { $0.height.equalTo(58) }
        keepButton.snp.makeConstraints { $0.height.greaterThanOrEqualTo(44) }
    }
    override func makeConstraints() {}

    override func bindViewModel() {
        let close = Observable.merge(header.closeButton.rx.tap.asObservable(), keepButton.rx.tap.asObservable())
        let output = viewModel.transform(input: .init(
            closeTapped: close,
            confirmTapped: confirmButton.rx.tap.asObservable()
        ))
        output.isLoading.drive(with: self) { owner, loading in
            owner.confirmButton.isEnabled = !loading
        }.disposed(by: disposeBag)
        output.errorMessage.emit(with: self) { owner, message in
            owner.showToast(message: message)
        }.disposed(by: disposeBag)
        output.route.emit(onNext: onRoute).disposed(by: disposeBag)
    }
}

enum SettingsSheetUI {
    static func label(
        _ text: String, size: CGFloat, weight: UIFont.Weight, color: UIColor
    ) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = color
        label.font = AppTheme.roundedFont(size: size, weight: weight)
        label.numberOfLines = 0
        label.setLineSpacing(7)
        return label
    }
}
