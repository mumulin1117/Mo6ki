import RxCocoa
import RxSwift
import SnapKit
import UIKit

protocol NewMessageCoordinating: AnyObject {
    func handleNewMessageRoute(_ route: NewMessageRoute)
}

final class NewMessageViewController: BaseViewController<NewMessageViewModel>,
    UIGestureRecognizerDelegate {
    private weak var coordinator: NewMessageCoordinating?
    private let imageLoader: RemoteImageLoading
    private let friendTap = PublishRelay<NewMessageFriend>()
    private let grabberView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.white.withAlphaComponent(0.32)
        view.layer.cornerRadius = 2.5
        return view
    }()
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.text = "Nuevo mensaje"
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 28, weight: .bold)
        label.adjustsFontForContentSizeCategory = true
        return label
    }()
    private let closeButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(
            UIImage(named: "close_circle_icon")?.withRenderingMode(.alwaysOriginal),
            for: .normal
        )
        button.accessibilityLabel = "Cerrar nuevo mensaje"
        return button
    }()
    private let subtitleLabel: UILabel = {
        let label = UILabel()
        label.text = "Elige una amistad. La conversación aparecerá en\nMensajes después del primer mensaje."
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 17, weight: .regular)
        label.numberOfLines = 0
        label.adjustsFontForContentSizeCategory = true
        return label
    }()
    private let searchField = AppSearchTextField(
        placeholder: "Buscar amistades",
        accessibilityLabel: "Buscar amistades"
    )
    private let scrollView: UIScrollView = {
        let view = UIScrollView()
        view.alwaysBounceVertical = true
        view.keyboardDismissMode = .onDrag
        view.showsVerticalScrollIndicator = false
        return view
    }()
    private let friendsStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0
        return stack
    }()
    private let emptyLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 17, weight: .regular)
        label.numberOfLines = 0
        return label
    }()
    private let dismissKeyboardTapGesture = UITapGestureRecognizer()

    init(
        viewModel: NewMessageViewModel,
        imageLoader: RemoteImageLoading,
        coordinator: NewMessageCoordinating
    ) {
        self.imageLoader = imageLoader
        self.coordinator = coordinator
        super.init(viewModel: viewModel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func configureAppearance() {
        view.backgroundColor = AppTheme.fieldBackground
        view.layer.borderWidth = 1
        view.layer.borderColor = UIColor.white.withAlphaComponent(0.12).cgColor
    }

    override func buildViewHierarchy() {
        [grabberView, titleLabel, closeButton, subtitleLabel, searchField, scrollView]
            .forEach(view.addSubview)
        scrollView.addSubview(friendsStack)
        scrollView.addSubview(emptyLabel)

        dismissKeyboardTapGesture.addTarget(self, action: #selector(dismissKeyboard))
        dismissKeyboardTapGesture.cancelsTouchesInView = false
        dismissKeyboardTapGesture.delegate = self
        scrollView.addGestureRecognizer(dismissKeyboardTapGesture)

        searchField.rx.controlEvent(.editingDidEndOnExit)
            .bind(with: self) { owner, _ in owner.searchField.resignFirstResponder() }
            .disposed(by: disposeBag)
    }

    override func makeConstraints() {
        grabberView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.centerX.equalToSuperview()
            make.width.equalTo(44)
            make.height.equalTo(5)
        }
        titleLabel.snp.makeConstraints { make in
            make.top.equalTo(grabberView.snp.bottom).offset(12)
            make.leading.equalTo(view.safeAreaLayoutGuide).offset(24)
            make.trailing.lessThanOrEqualTo(closeButton.snp.leading).offset(-16)
        }
        closeButton.snp.makeConstraints { make in
            make.centerY.equalTo(titleLabel)
            make.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
            make.width.height.equalTo(44)
        }
        subtitleLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(24)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
        }
        searchField.snp.makeConstraints { make in
            make.top.equalTo(subtitleLabel.snp.bottom).offset(24)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
        }
        scrollView.snp.makeConstraints { make in
            make.top.equalTo(searchField.snp.bottom).offset(16)
            make.leading.trailing.bottom.equalTo(view.safeAreaLayoutGuide)
        }
        friendsStack.snp.makeConstraints { make in
            make.top.bottom.equalTo(scrollView.contentLayoutGuide)
            make.leading.trailing.equalTo(scrollView.frameLayoutGuide).inset(24)
            make.width.equalTo(scrollView.frameLayoutGuide).offset(-48)
        }
        emptyLabel.snp.makeConstraints { make in
            make.top.equalTo(scrollView.contentLayoutGuide).offset(4)
            make.leading.trailing.equalTo(scrollView.frameLayoutGuide).inset(24)
        }
    }

    override func bindViewModel() {
        let output = viewModel.transform(input: .init(
            load: .just(()),
            searchText: searchField.rx.text.orEmpty.asObservable(),
            closeTapped: closeButton.rx.tap.asObservable(),
            friendTapped: friendTap.asObservable()
        ))
        output.content
            .drive(with: self) { owner, content in
                owner.render(content.friends)
                owner.emptyLabel.text = content.emptyMessage
                owner.emptyLabel.isHidden = content.emptyMessage == nil
                owner.friendsStack.isHidden = content.emptyMessage != nil
            }
            .disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in owner.showToast(message: message) }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in
                owner.coordinator?.handleNewMessageRoute(route)
            }
            .disposed(by: disposeBag)
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldReceive touch: UITouch
    ) -> Bool {
        var touchedView: UIView? = touch.view
        while let currentView = touchedView {
            if currentView is UIControl { return false }
            touchedView = currentView.superview
        }
        return true
    }

    private func render(_ friends: [NewMessageFriend]) {
        friendsStack.arrangedSubviews.forEach { arrangedSubview in
            friendsStack.removeArrangedSubview(arrangedSubview)
            arrangedSubview.removeFromSuperview()
        }
        friends.enumerated().forEach { index, friend in
            if index > 0 {
                friendsStack.addArrangedSubview(NewMessageSeparatorView())
            }
            let row = NewMessageFriendRow(imageLoader: imageLoader)
            row.configure(with: friend)
            row.rx.controlEvent(.touchUpInside)
                .map { friend }
                .bind(to: friendTap)
                .disposed(by: disposeBag)
            friendsStack.addArrangedSubview(row)
        }
    }

    @objc private func dismissKeyboard() {
        view.endEditing(true)
    }
}

private final class NewMessageFriendRow: UIControl {
    private let imageLoader: RemoteImageLoading
    private let imageDisposeBag = DisposeBag()
    private var representedURL: URL?
    private let avatarView: UIImageView = {
        let view = UIImageView()
        view.backgroundColor = AppTheme.background
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.layer.cornerRadius = 22
        view.isAccessibilityElement = false
        return view
    }()
    private let nameLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 19, weight: .regular)
        return label
    }()
    private let disclosureView: UIImageView = {
        let view = UIImageView(
            image: UIImage(named: "profile_disclosure")?.withRenderingMode(.alwaysOriginal)
        )
        view.contentMode = .scaleAspectFit
        return view
    }()

    init(imageLoader: RemoteImageLoading) {
        self.imageLoader = imageLoader
        super.init(frame: .zero)
        let stack = UIStackView(arrangedSubviews: [avatarView, nameLabel, UIView(), disclosureView])
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 16
        stack.isUserInteractionEnabled = false
        addSubview(stack)
        stack.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }
        avatarView.snp.makeConstraints { make in
            make.width.height.equalTo(44)
        }
        disclosureView.snp.makeConstraints { make in
            make.width.height.equalTo(24)
        }
        snp.makeConstraints { make in
            make.height.greaterThanOrEqualTo(88)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    func configure(with friend: NewMessageFriend) {
        nameLabel.text = friend.name
        accessibilityLabel = "Enviar mensaje a \(friend.name)"
        representedURL = friend.avatarURL
        avatarView.image = nil
        guard let avatarURL = friend.avatarURL else { return }
        imageLoader.loadImage(from: avatarURL)
            .subscribe(with: self, onSuccess: { owner, image in
                guard owner.representedURL == avatarURL else { return }
                owner.avatarView.image = image
            })
            .disposed(by: imageDisposeBag)
    }
}

private final class NewMessageSeparatorView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = AppTheme.fieldBorder.withAlphaComponent(0.75)
        snp.makeConstraints { make in make.height.equalTo(1) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }
}
