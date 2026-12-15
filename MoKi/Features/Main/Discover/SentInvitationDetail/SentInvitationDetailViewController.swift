import SnapKit
import RxCocoa
import RxSwift
import UIKit

final class SentInvitationDetailViewController: BaseViewController<SentInvitationDetailViewModel> {
    private let scrollView: UIScrollView = {
        let view = UIScrollView()
        view.alwaysBounceVertical = true
        return view
    }()
    private let contentStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0
        return stack
    }()
    private let stateLabel: UILabel = {
        let label = UILabel()
        label.text = "Invitación enviada"
        label.textAlignment = .center
        label.textColor = UIColor(red: 1, green: 0.49, blue: 0.69, alpha: 1)
        label.font = AppTheme.roundedFont(size: 15, weight: .semibold)
        label.backgroundColor = UIColor(red: 0.30, green: 0.20, blue: 0.25, alpha: 1)
        label.layer.cornerRadius = 22
        label.clipsToBounds = true
        return label
    }()
    private let titleLabel = SentInvitationDetailViewController.makeLabel(
        size: 38,
        weight: .bold,
        color: AppTheme.primaryText
    )
    private let summaryLabel = SentInvitationDetailViewController.makeLabel(
        size: 17,
        weight: .regular,
        color: AppTheme.secondaryText
    )
    private let sectionLabel = SentInvitationDetailViewController.makeLabel(
        size: 22,
        weight: .bold,
        color: AppTheme.primaryText
    )
    private let peopleStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0
        return stack
    }()
    private let loadingIndicator = UIActivityIndicatorView(style: .medium)

    override func configureAppearance() {
        super.configureAppearance()
        view.backgroundColor = AppTheme.background
        navigationItem.title = "Invitación enviada"
        navigationItem.largeTitleDisplayMode = .never
        sectionLabel.text = "Amistades invitadas"
    }

    override func buildViewHierarchy() {
        super.buildViewHierarchy()
        view.addSubview(scrollView)
        scrollView.addSubview(contentStack)
        view.addSubview(loadingIndicator)
        [stateLabel, titleLabel, summaryLabel, sectionLabel, peopleStack].forEach {
            contentStack.addArrangedSubview($0)
        }
        contentStack.setCustomSpacing(28, after: stateLabel)
        contentStack.setCustomSpacing(14, after: titleLabel)
        contentStack.setCustomSpacing(44, after: summaryLabel)
        contentStack.setCustomSpacing(16, after: sectionLabel)
    }

    override func makeConstraints() {
        super.makeConstraints()
        scrollView.snp.makeConstraints { $0.edges.equalTo(view.safeAreaLayoutGuide) }
        contentStack.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide).inset(
                UIEdgeInsets(top: 28, left: 24, bottom: 32, right: 24)
            )
            make.width.equalTo(scrollView.frameLayoutGuide).offset(-48)
        }
        stateLabel.snp.makeConstraints { make in
            make.height.equalTo(44)
            make.width.lessThanOrEqualTo(180)
        }
        loadingIndicator.snp.makeConstraints { $0.center.equalToSuperview() }
    }

    override func bindViewModel() {
        super.bindViewModel()
        let output = viewModel.transform(
            input: .init(viewWillAppear: .just(()))
        )
        output.content
            .compactMap { $0 }
            .drive(with: self) { owner, content in
                owner.render(content)
            }
            .disposed(by: disposeBag)
        output.isLoading
            .drive(loadingIndicator.rx.isAnimating)
            .disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in
                owner.showToast(message: message)
            }
            .disposed(by: disposeBag)
    }

    private func render(_ content: SentInvitationDetailContent) {
        titleLabel.text = content.title
        summaryLabel.text = content.summary
        peopleStack.arrangedSubviews.forEach {
            peopleStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        content.people.forEach { person in
            let row = SentInvitationPersonRow()
            row.update(person)
            peopleStack.addArrangedSubview(row)
        }
    }

    fileprivate static func makeLabel(
        size: CGFloat,
        weight: UIFont.Weight,
        color: UIColor
    ) -> UILabel {
        let label = UILabel()
        label.font = AppTheme.roundedFont(size: size, weight: weight)
        label.textColor = color
        label.numberOfLines = 0
        return label
    }
}

private final class SentInvitationPersonRow: UIView {
    private let avatarView: UIView = {
        let view = UIView()
        view.backgroundColor = AppTheme.fieldBackground
        view.layer.cornerRadius = 24
        return view
    }()
    private let nameLabel = SentInvitationDetailViewController.makeLabel(
        size: 17,
        weight: .semibold,
        color: AppTheme.primaryText
    )
    private let statusLabel = SentInvitationDetailViewController.makeLabel(
        size: 14,
        weight: .regular,
        color: AppTheme.secondaryText
    )

    override init(frame: CGRect) {
        super.init(frame: frame)
        let textStack = UIStackView(arrangedSubviews: [nameLabel, statusLabel])
        textStack.axis = .vertical
        textStack.spacing = 4
        let row = UIStackView(arrangedSubviews: [avatarView, textStack])
        row.axis = .horizontal
        row.alignment = .center
        row.spacing = 14
        addSubview(row)
        row.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview().inset(12)
            make.leading.trailing.equalToSuperview()
        }
        avatarView.snp.makeConstraints { $0.size.equalTo(48) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    func update(_ content: SentInvitationPersonContent) {
        nameLabel.text = content.name
        statusLabel.text = content.status
    }
}
