import RxCocoa
import RxSwift
import SnapKit
import UIKit

protocol ChatsCoordinating: AnyObject {
    func handleChatsRoute(_ route: ChatsRoute)
}

final class ChatsViewController: BaseViewController<ChatsViewModel>, NavigationBarHidden,
    UIGestureRecognizerDelegate {
    private weak var coordinator: ChatsCoordinating?
    private let imageLoader: RemoteImageLoading
    private let newMessageTap = PublishRelay<Void>()
    private let conversationTap = PublishRelay<ChatConversation>()
    private let deleteConversationTap = PublishRelay<ChatConversation>()
    private var conversations: [ChatConversation] = []
    private var emptyStateView: AppEmptyStateView?

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.text = "Mensajes."
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 42, weight: .bold)
        label.adjustsFontForContentSizeCategory = true
        return label
    }()
    private let subtitleLabel: UILabel = {
        let label = UILabel()
        label.text = "Retoma donde lo dejaste."
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 18, weight: .regular)
        label.adjustsFontForContentSizeCategory = true
        return label
    }()
    private let titleStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        return stack
    }()
    private let newMessageButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(
            UIImage(named: "chat_new_message")?.withRenderingMode(.alwaysOriginal),
            for: .normal
        )
        button.accessibilityLabel = "Nuevo mensaje"
        return button
    }()
    private let searchField = AppSearchTextField(
        placeholder: "Buscar conversaciones",
        accessibilityLabel: "Buscar conversaciones"
    )
    private let tableView: UITableView = {
        let tableView = UITableView(frame: .zero, style: .plain)
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.showsVerticalScrollIndicator = false
        tableView.keyboardDismissMode = .onDrag
        tableView.rowHeight = UITableView.automaticDimension
        tableView.estimatedRowHeight = 112
        return tableView
    }()
    private let stateContainer = UIView()
    private let dismissKeyboardTapGesture: UITapGestureRecognizer = {
        let gesture = UITapGestureRecognizer()
        gesture.cancelsTouchesInView = false
        return gesture
    }()

    init(
        viewModel: ChatsViewModel,
        imageLoader: RemoteImageLoading,
        coordinator: ChatsCoordinating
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
    }

    override func buildViewHierarchy() {
        titleStack.addArrangedSubview(titleLabel)
        titleStack.addArrangedSubview(subtitleLabel)
        [titleStack, newMessageButton, searchField, tableView, stateContainer]
            .forEach(view.addSubview)
        tableView.register(
            ChatConversationCell.self,
            forCellReuseIdentifier: ChatConversationCell.reuseID
        )
        tableView.dataSource = self
        tableView.delegate = self
        dismissKeyboardTapGesture.delegate = self
        tableView.addGestureRecognizer(dismissKeyboardTapGesture)
    }

    override func makeConstraints() {
        titleStack.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(30)
            make.leading.equalTo(view.safeAreaLayoutGuide).offset(24)
            make.trailing.lessThanOrEqualTo(newMessageButton.snp.leading).offset(-16)
        }
        newMessageButton.snp.makeConstraints { make in
            make.centerY.equalTo(titleStack)
            make.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
            make.width.height.equalTo(48)
        }
        searchField.snp.makeConstraints { make in
            make.top.equalTo(titleStack.snp.bottom).offset(24)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
        }
        tableView.snp.makeConstraints { make in
            make.top.equalTo(searchField.snp.bottom).offset(16)
            make.leading.trailing.bottom.equalTo(view.safeAreaLayoutGuide)
        }
        stateContainer.snp.makeConstraints { make in
            make.top.equalTo(searchField.snp.bottom).offset(72)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(40)
            make.bottom.lessThanOrEqualTo(view.safeAreaLayoutGuide).inset(32)
        }
    }

    override func bindViewModel() {
        newMessageButton.rx.tap.bind(to: newMessageTap).disposed(by: disposeBag)
        searchField.rx.controlEvent(.editingDidEndOnExit)
            .bind(with: self) { owner, _ in owner.searchField.resignFirstResponder() }
            .disposed(by: disposeBag)
        dismissKeyboardTapGesture.rx.event
            .subscribe(with: self) { owner, _ in owner.view.endEditing(true) }
            .disposed(by: disposeBag)

        let output = viewModel.transform(input: .init(
            load: .just(()),
            searchText: searchField.rx.text.orEmpty.asObservable(),
            newMessageTapped: newMessageTap.asObservable(),
            conversationTapped: conversationTap.asObservable(),
            deleteConversationTapped: deleteConversationTap.asObservable()
        ))
        output.content
            .drive(with: self) { owner, content in
                owner.conversations = content.conversations
                owner.tableView.reloadData()
                owner.renderEmptyState(content.emptyState)
            }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in
                owner.coordinator?.handleChatsRoute(route)
            }
            .disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in owner.showToast(message: message) }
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

    private func renderEmptyState(_ kind: AppEmptyStateKind?) {
        emptyStateView?.removeFromSuperview()
        emptyStateView = nil
        stateContainer.isHidden = kind == nil
        tableView.isHidden = kind != nil
        guard let kind else { return }
        let emptyView = AppEmptyStateView(
            kind: kind,
            onAction: kind == .chats ? { [weak self] in
                guard let self = self else { return }
                self.newMessageTap.accept(())
            } : nil
        )
        stateContainer.addSubview(emptyView)
        emptyView.snp.makeConstraints { $0.edges.equalToSuperview() }
        emptyStateView = emptyView
    }
}

extension ChatsViewController: UITableViewDataSource, UITableViewDelegate {
    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        conversations.count
    }

    func tableView(
        _ tableView: UITableView,
        cellForRowAt indexPath: IndexPath
    ) -> UITableViewCell {
        guard let cell = tableView.dequeueReusableCell(
            withIdentifier: ChatConversationCell.reuseID,
            for: indexPath
        ) as? ChatConversationCell else { return UITableViewCell() }
        cell.configure(with: conversations[indexPath.row], imageLoader: imageLoader)
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        conversationTap.accept(conversations[indexPath.row])
    }

    func tableView(
        _ tableView: UITableView,
        trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath
    ) -> UISwipeActionsConfiguration? {
        let conversation = conversations[indexPath.row]
        let delete = UIContextualAction(style: .destructive, title: "Eliminar") {
            [weak self] _, _, completion in
            guard let self = self else {
                completion(false)
                return
            }
            self.deleteConversationTap.accept(conversation)
            completion(true)
        }
        delete.backgroundColor = AppTheme.gradientStart
        delete.image = UIImage(systemName: "trash.fill")
        let configuration = UISwipeActionsConfiguration(actions: [delete])
        configuration.performsFirstActionWithFullSwipe = true
        return configuration
    }
}

private final class ChatConversationCell: UITableViewCell {
    static let reuseID = "ChatConversationCell"

    private var imageDisposeBag = DisposeBag()
    private var representedAvatarURL: URL?
    private let avatarView: UIImageView = {
        let view = UIImageView()
        view.backgroundColor = AppTheme.fieldBackground
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.layer.cornerRadius = 28
        return view
    }()
    private let nameLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 18, weight: .bold)
        return label
    }()
    private let messageLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 17, weight: .regular)
        label.numberOfLines = 1
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }()
    private let unreadLabel = UnreadBadgeLabel()
    private let separatorView: UIView = {
        let view = UIView()
        view.backgroundColor = AppTheme.fieldBorder.withAlphaComponent(0.5)
        return view
    }()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none
        let textStack = UIStackView(arrangedSubviews: [nameLabel, messageLabel])
        textStack.axis = .vertical
        textStack.alignment = .fill
        textStack.spacing = 8
        textStack.setContentHuggingPriority(.defaultLow, for: .horizontal)
        textStack.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let contentStack = UIStackView(arrangedSubviews: [avatarView, textStack, unreadLabel])
        contentStack.axis = .horizontal
        contentStack.alignment = .center
        contentStack.spacing = 16
        contentStack.setCustomSpacing(12, after: textStack)

        contentView.addSubview(contentStack)
        contentView.addSubview(separatorView)
        avatarView.snp.makeConstraints { make in
            make.width.height.equalTo(56)
        }
        contentStack.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview().inset(28)
            make.leading.trailing.equalToSuperview().inset(24)
        }
        unreadLabel.snp.makeConstraints { make in
            make.height.equalTo(28)
            make.width.greaterThanOrEqualTo(28)
        }
        unreadLabel.setContentHuggingPriority(.required, for: .horizontal)
        unreadLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        separatorView.snp.makeConstraints { make in
            make.leading.trailing.equalToSuperview().inset(24)
            make.bottom.equalToSuperview()
            make.height.equalTo(1)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageDisposeBag = DisposeBag()
        representedAvatarURL = nil
        avatarView.image = nil
    }

    func configure(with conversation: ChatConversation, imageLoader: RemoteImageLoading) {
        nameLabel.text = conversation.name
        messageLabel.text = conversation.lastMessage
        unreadLabel.text = conversation.unreadCount > 99
            ? "99+"
            : String(conversation.unreadCount)
        unreadLabel.isHidden = conversation.unreadCount == 0
        accessibilityLabel = "\(conversation.name), \(conversation.lastMessage)"
        accessibilityValue = conversation.unreadCount > 0
            ? "\(conversation.unreadCount) mensajes sin leer"
            : nil
        representedAvatarURL = conversation.avatarURL
        avatarView.image = nil
        guard let avatarURL = conversation.avatarURL else { return }
        imageLoader.loadImage(from: avatarURL)
            .subscribe(with: self, onSuccess: { owner, image in
                guard owner.representedAvatarURL == avatarURL else { return }
                owner.avatarView.image = image
            })
            .disposed(by: imageDisposeBag)
    }
}

private final class UnreadBadgeLabel: UILabel {
    private let horizontalPadding: CGFloat = 8

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = AppTheme.gradientStart
        textColor = .white
        font = AppTheme.roundedFont(size: 14, weight: .bold)
        textAlignment = .center
        layer.cornerRadius = 14
        clipsToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: size.width + horizontalPadding * 2, height: size.height)
    }
}
