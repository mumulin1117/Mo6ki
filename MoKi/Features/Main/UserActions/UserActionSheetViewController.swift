import RxCocoa
import RxSwift
import SnapKit
import UIKit

final class UserActionSheetViewController: BaseViewController<UserActionSheetViewModel> {
    private enum Layout {
        static let horizontalInset: CGFloat = 24
        static let topInset: CGFloat = 12
        static let grabberHeight: CGFloat = 5
        static let grabberToHeaderSpacing: CGFloat = 12
        static let headerToActionsSpacing: CGFloat = 24
        static let bottomInset: CGFloat = 16
    }

    private let onResult: (UserActionSheetResult) -> Void
    private let actionRelay = PublishRelay<UserActionSheetViewModel.Action>()
    private let grabberView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.white.withAlphaComponent(0.32)
        view.layer.cornerRadius = 2.5
        return view
    }()
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 28, weight: .bold)
        return label
    }()
    private let closeButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(
            UIImage(named: "close_circle_icon")?.withRenderingMode(.alwaysOriginal),
            for: .normal
        )
        button.accessibilityLabel = "Cerrar acciones de usuario"
        return button
    }()
    private let reportRow = UserActionRow(title: "Denunciar", assetName: "user_action_report")
    private let removeFriendRow = UserActionRow(
        title: "Eliminar amistad",
        assetName: "user_action_remove_friend"
    )
    
    private let blockRow = UserActionRow(
        title: "Bloquear persona",
        assetName: "user_action_block",
        titleColor: AppTheme.accent
    )
    private let activityIndicator: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .medium)
        view.color = AppTheme.primaryText
        view.hidesWhenStopped = true
        return view
    }()
    private let header = UIStackView()
    private let actionsStack = UIStackView()

    init(
        viewModel: UserActionSheetViewModel,
        onResult: @escaping (UserActionSheetResult) -> Void
    ) {
        self.onResult = onResult
        super.init(viewModel: viewModel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }

    override func configureAppearance() {
        view.backgroundColor = AppTheme.fieldBackground
        view.layer.borderWidth = 1
        view.layer.borderColor = UIColor.white.withAlphaComponent(0.12).cgColor
    }

    override func buildViewHierarchy() {
        header.addArrangedSubview(titleLabel)
        header.addArrangedSubview(closeButton)
        header.axis = .horizontal
        header.alignment = .center
        header.spacing = 12
        actionsStack.axis = .vertical
        actionsStack.alignment = .fill
        actionsStack.addArrangedSubview(reportRow)
        actionsStack.addArrangedSubview(makeDivider())
        actionsStack.addArrangedSubview(removeFriendRow)
        actionsStack.addArrangedSubview(makeDivider())
        actionsStack.addArrangedSubview(blockRow)
        [grabberView, header, actionsStack, activityIndicator].forEach(view.addSubview)
        grabberView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(Layout.topInset)
            make.centerX.equalToSuperview()
            make.width.equalTo(44)
            make.height.equalTo(Layout.grabberHeight)
        }
        header.snp.makeConstraints { make in
            make.top.equalTo(grabberView.snp.bottom).offset(Layout.grabberToHeaderSpacing)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(Layout.horizontalInset)
        }
        closeButton.snp.makeConstraints { $0.width.height.equalTo(44) }
        actionsStack.snp.makeConstraints { make in
            make.top.equalTo(header.snp.bottom).offset(Layout.headerToActionsSpacing)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(Layout.horizontalInset)
            make.bottom.lessThanOrEqualToSuperview().inset(Layout.bottomInset)
        }
        activityIndicator.snp.makeConstraints { $0.center.equalTo(actionsStack) }
        bind(reportRow, action: .report)
        bind(removeFriendRow, action: .removeFriend)
        bind(blockRow, action: .block)
    }

    override func makeConstraints() {}

    func preferredSheetHeight(fittingWidth width: CGFloat) -> CGFloat {
        loadViewIfNeeded()
        let contentWidth = max(0, width - Layout.horizontalInset * 2)
        let fittingSize = CGSize(
            width: contentWidth,
            height: UIView.layoutFittingCompressedSize.height
        )
        let headerHeight = header.systemLayoutSizeFitting(
            fittingSize,
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height
        let actionsHeight = actionsStack.systemLayoutSizeFitting(
            fittingSize,
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height
        return ceil(
            Layout.topInset
                + Layout.grabberHeight
                + Layout.grabberToHeaderSpacing
                + headerHeight
                + Layout.headerToActionsSpacing
                + actionsHeight
                + Layout.bottomInset
        )
    }

    override func bindViewModel() {
        let output = viewModel.transform(input: .init(
            closeTapped: closeButton.rx.tap.asObservable(),
            actionTapped: actionRelay.asObservable()
        ))
        output.subject
            .drive(with: self) { owner, subject in
                owner.titleLabel.text = subject.name
                owner.removeFriendRow.isHidden = !subject.isFriend
            }
            .disposed(by: disposeBag)
        output.isLoading
            .drive(with: self) { owner, isLoading in
                isLoading ? owner.activityIndicator.startAnimating()
                    : owner.activityIndicator.stopAnimating()
                owner.actionsStack.isUserInteractionEnabled = !isLoading
                owner.actionsStack.alpha = isLoading ? 0.45 : 1
            }
            .disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in owner.showToast(message: message) }
            .disposed(by: disposeBag)
        output.result
            .emit(with: self) { owner, result in owner.onResult(result) }
            .disposed(by: disposeBag)
    }

    private func bind(_ row: UIControl, action: UserActionSheetViewModel.Action) {
        row.rx.controlEvent(.touchUpInside)
            .map { action }
            .bind(to: actionRelay)
            .disposed(by: disposeBag)
    }

    private func makeDivider() -> UIView {
        let view = UIView()
        view.backgroundColor = AppTheme.fieldBorder.withAlphaComponent(0.75)
        view.snp.makeConstraints { $0.height.equalTo(1) }
        return view
    }
}

private final class UserActionRow: UIControl {
    init(title: String, assetName: String, titleColor: UIColor = AppTheme.primaryText) {
        super.init(frame: .zero)
        accessibilityLabel = title
        let iconView = UIImageView(
            image: UIImage(named: assetName)?.withRenderingMode(.alwaysOriginal)
        )
        iconView.contentMode = .scaleAspectFit
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.textColor = titleColor
        titleLabel.font = AppTheme.roundedFont(size: 20, weight: .regular)
        let disclosure = UIImageView(
            image: UIImage(named: "profile_disclosure")?.withRenderingMode(.alwaysOriginal)
        )
        disclosure.contentMode = .scaleAspectFit
        let stack = UIStackView(arrangedSubviews: [iconView, titleLabel, UIView(), disclosure])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 18
        stack.isUserInteractionEnabled = false
        addSubview(stack)
        stack.snp.makeConstraints { $0.edges.equalToSuperview().inset(4) }
        iconView.snp.makeConstraints { $0.width.height.equalTo(28) }
        disclosure.snp.makeConstraints { $0.width.height.equalTo(20) }
        snp.makeConstraints { $0.height.greaterThanOrEqualTo(88) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }
}
