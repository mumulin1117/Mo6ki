import RxCocoa
import RxSwift
import SnapKit
import UIKit

final class BlockedPeopleSheetViewController: BaseViewController<BlockedPeopleViewModel> {
    private let onClose: () -> Void
    private let header = SheetHeaderView(title: "Personas bloqueadas")
    private let contentStack = UIStackView()
    private let emptyStack = UIStackView()
    private let unblockRelay = PublishRelay<Int>()

    init(
        viewModel: BlockedPeopleViewModel,
        onClose: @escaping () -> Void
    ) {
        self.onClose = onClose
        super.init(viewModel: viewModel)
    }
    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }

    override func configureAppearance() { view.backgroundColor = AppTheme.fieldBackground }

    override func buildViewHierarchy() {
        contentStack.axis = .vertical
        contentStack.spacing = 0
        emptyStack.axis = .vertical
        emptyStack.alignment = .center
        emptyStack.spacing = 42
        let shieldIcon = UIImageView(
            image: UIImage(named: "safety_support_shield")?.withRenderingMode(.alwaysOriginal)
        )
        shieldIcon.contentMode = .scaleAspectFit
        shieldIcon.snp.makeConstraints { $0.width.height.equalTo(44) }
        let emptyLabel = UILabel()
        emptyLabel.text = "No hay personas bloqueadas."
        emptyLabel.textColor = AppTheme.secondaryText
        emptyLabel.font = AppTheme.roundedFont(size: 18, weight: .regular)
        emptyStack.addArrangedSubview(shieldIcon)
        emptyStack.addArrangedSubview(emptyLabel)
        view.addSubview(header)
        view.addSubview(contentStack)
        view.addSubview(emptyStack)
        header.snp.makeConstraints { make in
            make.top.leading.trailing.equalTo(view.safeAreaLayoutGuide)
        }
        contentStack.snp.makeConstraints { make in
            make.top.equalTo(header.snp.bottom).offset(28)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
            make.bottom.lessThanOrEqualTo(view.safeAreaLayoutGuide).inset(20)
        }
        emptyStack.snp.makeConstraints { make in
            make.top.equalTo(header.snp.bottom).offset(100)
            make.centerX.equalToSuperview()
        }
    }
    override func makeConstraints() {}

    override func bindViewModel() {
        header.closeButton.rx.tap.bind(onNext: onClose).disposed(by: disposeBag)
        let output = viewModel.transform(input: .init(unblockTapped: unblockRelay.asObservable()))
        output.people
            .drive(with: self) { owner, people in owner.render(people) }
            .disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in owner.showToast(message: message) }
            .disposed(by: disposeBag)
    }

    private func render(_ people: [BlockedPerson]) {
        contentStack.arrangedSubviews.forEach { view in
            contentStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
        emptyStack.isHidden = !people.isEmpty
        contentStack.isHidden = people.isEmpty
        people.forEach { person in
            let row = BlockedPersonRow(person: person)
            row.unblockTap
                .map { person.id }
                .bind(to: unblockRelay)
                .disposed(by: disposeBag)
            contentStack.addArrangedSubview(row)
            contentStack.addArrangedSubview(SettingsViewController.makeDivider())
        }
    }
}

private final class BlockedPersonRow: UIView {
    private let unblockButton: UIButton = {
        var configuration = UIButton.Configuration.plain()
        configuration.title = "Desbloquear"
        configuration.baseForegroundColor = .white
        configuration.contentInsets = NSDirectionalEdgeInsets(
            top: 10,
            leading: 14,
            bottom: 10,
            trailing: 14
        )
        let button = UIButton(configuration: configuration)
        button.titleLabel?.font = AppTheme.roundedFont(size: 15, weight: .medium)
        button.layer.cornerRadius = 18
        button.layer.borderWidth = 1
        button.layer.borderColor = AppTheme.fieldBorder.cgColor
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        return button
    }()

    var unblockTap: ControlEvent<Void> { unblockButton.rx.tap }

    init(person: BlockedPerson) {
        super.init(frame: .zero)
        let avatar = UIView()
        avatar.backgroundColor = UIColor(red: 0.30, green: 0.33, blue: 0.38, alpha: 1)
        avatar.layer.cornerRadius = 27
        let title = UILabel()
        title.text = person.name
        title.textColor = .white
        title.font = AppTheme.roundedFont(size: 19, weight: .regular)
        let subtitle = UILabel()
        subtitle.text = "Toca para desbloquear · La amistad no se restablece"
        subtitle.textColor = AppTheme.secondaryText
        subtitle.font = AppTheme.roundedFont(size: 15, weight: .regular)
        subtitle.numberOfLines = 0
        let labels = UIStackView(arrangedSubviews: [title, subtitle])
        labels.axis = .vertical
        labels.spacing = 8
        [avatar, labels, unblockButton].forEach(addSubview)
        avatar.snp.makeConstraints { make in
            make.leading.equalToSuperview()
            make.centerY.equalToSuperview()
            make.width.height.equalTo(54)
        }
        labels.snp.makeConstraints { make in
            make.leading.equalTo(avatar.snp.trailing).offset(16)
            make.top.bottom.equalToSuperview().inset(20)
            make.trailing.lessThanOrEqualTo(unblockButton.snp.leading).offset(-12)
        }
        unblockButton.snp.makeConstraints { make in
            make.trailing.equalToSuperview()
            make.centerY.equalToSuperview()
            make.height.greaterThanOrEqualTo(36)
        }
        snp.makeConstraints { $0.height.greaterThanOrEqualTo(96) }
    }
    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }
}
