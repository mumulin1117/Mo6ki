import RxCocoa
import RxSwift
import SnapKit
import UIKit

protocol ChatDetailCoordinating: AnyObject {
    func handleChatDetailRoute(_ route: ChatDetailRoute)
}

final class ChatDetailViewController: BaseViewController<ChatDetailViewModel> {
    private weak var coordinator: ChatDetailCoordinating?
    private let imageLoader: RemoteImageLoading
    private let sendRelay = PublishRelay<Void>()
    private let giftRelay = PublishRelay<Void>()
    private let videoRelay = PublishRelay<Void>()
    private let moreRelay = PublishRelay<Void>()
    private var avatarDisposeBag = DisposeBag()
    private var messages: [ChatDetailMessageItem] = []

    private let avatarView: UIImageView = {
        let view = UIImageView()
        view.backgroundColor = AppTheme.fieldBackground
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.layer.cornerRadius = 18
        return view
    }()
    private let nameLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 16, weight: .bold)
        return label
    }()
    private let relationshipLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 13, weight: .regular)
        label.text = "Amistad"
        return label
    }()
    private let moreButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(
            UIImage(named: "friend_profile_more")?.withRenderingMode(.alwaysOriginal),
            for: .normal
        )
        button.accessibilityLabel = "Más opciones"
        return button
    }()
    private let videoButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(
            UIImage(named: "friend_profile_video")?.withRenderingMode(.alwaysOriginal),
            for: .normal
        )
        button.accessibilityLabel = "Iniciar videollamada"
        return button
    }()
    private let tableView: UITableView = {
        let tableView = UITableView(frame: .zero, style: .plain)
        tableView.backgroundColor = AppTheme.background
        tableView.separatorStyle = .none
        tableView.showsVerticalScrollIndicator = false
        tableView.keyboardDismissMode = .interactive
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 72
        tableView.contentInset = UIEdgeInsets(top: 24, left: 0, bottom: 24, right: 0)
        return tableView
    }()
    private let composerView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor(red: 0.16, green: 0.16, blue: 0.17, alpha: 1)
        return view
    }()
    private let giftButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(
            UIImage(named: "friend_profile_gift")?.withRenderingMode(.alwaysOriginal),
            for: .normal
        )
        button.accessibilityLabel = "Enviar un regalo"
        return button
    }()
    private let messageField: UITextField = {
        let field = UITextField()
        field.backgroundColor = AppTheme.fieldBackground
        field.textColor = AppTheme.primaryText
        field.tintColor = AppTheme.accent
        field.font = AppTheme.roundedFont(size: 17, weight: .regular)
        field.attributedPlaceholder = NSAttributedString(
            string: "Mensaje",
            attributes: [.foregroundColor: AppTheme.secondaryText]
        )
        field.returnKeyType = .send
        field.clearButtonMode = .whileEditing
        field.layer.cornerRadius = 24
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 18, height: 1))
        field.leftViewMode = .always
        field.rightView = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 1))
        field.rightViewMode = .always
        field.accessibilityLabel = "Mensaje"
        return field
    }()
    private let sendButton = ChatSendButton()
    private let dismissKeyboardTap: UITapGestureRecognizer = {
        let gesture = UITapGestureRecognizer()
        gesture.cancelsTouchesInView = false
        return gesture
    }()

    init(
        viewModel: ChatDetailViewModel,
        imageLoader: RemoteImageLoading,
        coordinator: ChatDetailCoordinating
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
        view.backgroundColor = AppTheme.background
        navigationItem.largeTitleDisplayMode = .never

        let labels = UIStackView(arrangedSubviews: [nameLabel, relationshipLabel])
        labels.axis = .vertical
        labels.alignment = .leading
        labels.spacing = 2
        let titleView = UIStackView(arrangedSubviews: [avatarView, labels])
        titleView.axis = .horizontal
        titleView.alignment = .center
        titleView.spacing = 10
        avatarView.snp.makeConstraints { $0.width.height.equalTo(36) }
        navigationItem.titleView = titleView

        [videoButton, moreButton].forEach { button in
            button.snp.makeConstraints {
                $0.width.equalTo(44)
                $0.height.equalTo(36)
            }
        }
        navigationItem.rightBarButtonItems = [
            UIBarButtonItem(customView: moreButton),
            UIBarButtonItem(customView: videoButton)
        ]
    }

    override func buildViewHierarchy() {
        tableView.register(ChatMessageCell.self, forCellReuseIdentifier: ChatMessageCell.reuseID)
        tableView.dataSource = self
        tableView.addGestureRecognizer(dismissKeyboardTap)
        view.addSubview(tableView)
        view.addSubview(composerView)
        [giftButton, messageField, sendButton].forEach(composerView.addSubview)
    }

    override func makeConstraints() {
        composerView.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview()
        }
        composerView.bottomAnchor.constraint(
            equalTo: view.keyboardLayoutGuide.topAnchor
        ).isActive = true
        tableView.snp.makeConstraints { make in
            make.top.leading.trailing.equalTo(view.safeAreaLayoutGuide)
            make.bottom.equalTo(composerView.snp.top)
        }
        giftButton.snp.makeConstraints { make in
            make.leading.equalTo(view.safeAreaLayoutGuide).offset(16)
            make.top.bottom.equalToSuperview().inset(12)
            make.width.height.equalTo(48)
        }
        sendButton.snp.makeConstraints { make in
            make.trailing.equalTo(view.safeAreaLayoutGuide).inset(16)
            make.centerY.equalTo(giftButton)
            make.width.height.equalTo(44)
        }
        messageField.snp.makeConstraints { make in
            make.leading.equalTo(giftButton.snp.trailing).offset(12)
            make.trailing.equalTo(sendButton.snp.leading).offset(-12)
            make.centerY.equalTo(giftButton)
            make.height.equalTo(48)
        }
    }

    override func bindViewModel() {
        moreButton.rx.tap.bind(to: moreRelay).disposed(by: disposeBag)
        videoButton.rx.tap.bind(to: videoRelay).disposed(by: disposeBag)
        giftButton.rx.tap.bind(to: giftRelay).disposed(by: disposeBag)
        sendButton.rx.tap.bind(to: sendRelay).disposed(by: disposeBag)
        messageField.rx.controlEvent(.editingDidEndOnExit)
            .map { () }
            .bind(to: sendRelay)
            .disposed(by: disposeBag)
        dismissKeyboardTap.rx.event
            .subscribe(with: self) { owner, _ in owner.view.endEditing(true) }
            .disposed(by: disposeBag)

        let output = viewModel.transform(input: ChatDetailViewModel.Input(
            load: .just(()),
            messageText: messageField.rx.text.orEmpty.asObservable(),
            sendTapped: sendRelay.asObservable(),
            videoTapped: videoRelay.asObservable(),
            giftTapped: giftRelay.asObservable(),
            moreTapped: moreRelay.asObservable()
        ))
        output.subject
            .drive(with: self) { owner, subject in owner.update(subject) }
            .disposed(by: disposeBag)
        output.messages
            .drive(with: self) { owner, messages in owner.render(messages) }
            .disposed(by: disposeBag)
        output.isSendEnabled
            .drive(sendButton.rx.isEnabled)
            .disposed(by: disposeBag)
        output.clearMessage
            .emit(with: self) { owner, _ in
                owner.messageField.text = nil
                owner.messageField.sendActions(for: .editingChanged)
            }
            .disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in owner.showToast(message: message) }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in
                owner.coordinator?.handleChatDetailRoute(route)
            }
            .disposed(by: disposeBag)
    }

    private func update(_ subject: UserActionSubject) {
        nameLabel.text = subject.name
        relationshipLabel.isHidden = !subject.isFriend
        loadAvatar(subject.avatarURL)
    }

    private func render(_ messages: [ChatDetailMessageItem]) {
        let shouldScroll = messages.count > self.messages.count
        self.messages = messages
        tableView.reloadData()
        guard shouldScroll, !messages.isEmpty else { return }
        tableView.layoutIfNeeded()
        tableView.scrollToRow(
            at: IndexPath(row: messages.count - 1, section: 0),
            at: .bottom,
            animated: true
        )
    }

    private func loadAvatar(_ url: URL?) {
        avatarDisposeBag = DisposeBag()
        avatarView.image = nil
        guard let url else { return }
        imageLoader.loadImage(from: url)
            .observe(on: MainScheduler.instance)
            .subscribe(with: self, onSuccess: { owner, image in
                owner.avatarView.image = image
            })
            .disposed(by: avatarDisposeBag)
    }
}

extension ChatDetailViewController: UITableViewDataSource {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        messages.count
    }

    func tableView(
        _ tableView: UITableView,
        cellForRowAt indexPath: IndexPath
    ) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(
            withIdentifier: ChatMessageCell.reuseID,
            for: indexPath
        ) as? ChatMessageCell else {
            return UITableViewCell()
        }
        cell.configure(with: messages[indexPath.row], imageLoader: imageLoader)
        return cell
    }
}

private final class ChatMessageCell: UITableViewCell {
    static let reuseID = "ChatMessageCell"

    private let bubbleView = UIView()
    private var imageDisposeBag = DisposeBag()
    private var representedGiftURL: URL?
    private let messageLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 17, weight: .regular)
        label.numberOfLines = 0
        label.setContentHuggingPriority(.required, for: .horizontal)
        return label
    }()
    private let giftImageContainer = UIView()
    private let giftImageView: UIImageView = {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        return view
    }()
    private let giftTitleLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 18, weight: .bold)
        label.textAlignment = .center
        return label
    }()
    private let giftSubtitleLabel: UILabel = {
        let label = UILabel()
        label.text = "Un pequeño agradecimiento de tu parte"
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 14, weight: .regular)
        label.textAlignment = .center
        return label
    }()
    private let callStatusView = UIView()
    private let callIconView: UIImageView = {
        let configuration = UIImage.SymbolConfiguration(pointSize: 21, weight: .semibold)
        let view = UIImageView(image: UIImage(
            systemName: "video.fill",
            withConfiguration: configuration
        ))
        view.tintColor = .white
        view.contentMode = .scaleAspectFit
        return view
    }()
    private let callTitleLabel: UILabel = {
        let label = UILabel()
        label.text = "Videollamada"
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 17, weight: .bold)
        return label
    }()
    private let callStatusLabel: UILabel = {
        let label = UILabel()
        label.textColor = UIColor.white.withAlphaComponent(0.72)
        label.font = AppTheme.roundedFont(size: 13, weight: .regular)
        return label
    }()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        bubbleView.layer.cornerRadius = 18
        contentView.addSubview(bubbleView)
        giftImageContainer.addSubview(giftImageView)
        giftImageView.snp.makeConstraints { make in
            make.center.equalToSuperview()
            make.width.height.equalTo(150)
        }
        giftImageContainer.snp.makeConstraints { $0.height.equalTo(150) }
        let callLabels = UIStackView(arrangedSubviews: [callTitleLabel, callStatusLabel])
        callLabels.axis = .vertical
        callLabels.alignment = .leading
        callLabels.spacing = 2
        let callStack = UIStackView(arrangedSubviews: [callIconView, callLabels])
        callStack.axis = .horizontal
        callStack.alignment = .center
        callStack.spacing = 12
        callStatusView.addSubview(callStack)
        callStack.snp.makeConstraints { $0.edges.equalToSuperview() }
        callIconView.snp.makeConstraints { $0.width.height.equalTo(28) }
        let contentStack = UIStackView(arrangedSubviews: [
            messageLabel,
            callStatusView,
            giftImageContainer,
            giftTitleLabel,
            giftSubtitleLabel,
        ])
        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 8
        bubbleView.addSubview(contentStack)
        contentStack.snp.makeConstraints { $0.edges.equalToSuperview().inset(16) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageDisposeBag = DisposeBag()
        representedGiftURL = nil
        giftImageView.image = nil
    }

    func configure(with message: ChatDetailMessageItem, imageLoader: RemoteImageLoading) {
        messageLabel.text = message.text
        messageLabel.invalidateIntrinsicContentSize()
        let gift = message.gift
        let isVideoCallRequest = message.kind == .videoCallRequest
        messageLabel.isHidden = gift != nil || isVideoCallRequest
        callStatusView.isHidden = !isVideoCallRequest
        callStatusLabel.text = message.isOutgoing
            ? "Solicitud de llamada enviada"
            : "Solicitud de llamada entrante"
        giftImageContainer.isHidden = gift == nil
        giftTitleLabel.isHidden = gift == nil
        giftSubtitleLabel.isHidden = gift == nil
        giftTitleLabel.text = gift?.name
        if let gift {
            representedGiftURL = gift.imageURL
            imageLoader.loadImage(from: gift.imageURL)
                .subscribe(with: self, onSuccess: { owner, image in
                    guard owner.representedGiftURL == gift.imageURL else { return }
                    owner.giftImageView.image = image
                })
                .disposed(by: imageDisposeBag)
        }
        bubbleView.backgroundColor = message.isOutgoing
            ? UIColor(red: 0.49, green: 0.19, blue: 0.32, alpha: 1)
            : UIColor(red: 0.23, green: 0.23, blue: 0.25, alpha: 1)
        bubbleView.snp.remakeConstraints { make in
            make.top.bottom.equalToSuperview().inset(7)
            make.width.lessThanOrEqualToSuperview().multipliedBy(0.78)
            if gift != nil {
                make.width.greaterThanOrEqualTo(220)
            } else if isVideoCallRequest {
                make.width.greaterThanOrEqualTo(210)
            }
            if message.isOutgoing {
                make.trailing.equalToSuperview().inset(24)
                make.leading.greaterThanOrEqualToSuperview().offset(72)
            } else {
                make.leading.equalToSuperview().offset(24)
                make.trailing.lessThanOrEqualToSuperview().inset(72)
            }
        }
    }
}

private final class ChatSendButton: UIButton {
    override init(frame: CGRect) {
        super.init(frame: frame)
        let image = UIImage(named: "chat_send_message")?.withRenderingMode(.alwaysOriginal)
        setImage(image, for: .normal)
        accessibilityLabel = "Enviar mensaje"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override var isEnabled: Bool {
        didSet { alpha = isEnabled ? 1 : 0.38 }
    }
}
