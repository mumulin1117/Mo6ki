import RxCocoa
import RxSwift
import SnapKit
import PhotosUI
import UIKit

protocol EditProfileCoordinating: AnyObject {
    func handleEditProfileRoute(_ route: EditProfileRoute)
}

final class EditProfileViewController: BaseViewController<EditProfileViewModel> {
    private let imageLoader: RemoteImageLoading
    private weak var coordinator: EditProfileCoordinating?
    private let loadRelay = PublishRelay<Void>()
    private let avatarPickerTappedRelay = PublishRelay<Void>()
    private let avatarSelectedRelay = PublishRelay<Data>()
    private let avatarSelectionFailedRelay = PublishRelay<String>()
    private var avatarDisposeBag = DisposeBag()
    private var didApplyInitialUser = false

    private let scrollView: UIScrollView = {
        let view = UIScrollView()
        view.alwaysBounceVertical = true
        view.showsVerticalScrollIndicator = false
        view.keyboardDismissMode = .interactive
        return view
    }()
    private let contentStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0
        return stack
    }()
    private let headlineLabel: UILabel = {
        let label = UILabel()
        label.text = "Un poco\nsobre ti."
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 36, weight: .bold)
        label.numberOfLines = 0
        return label
    }()
    private let avatarView: UIImageView = {
        let view = UIImageView()
        view.backgroundColor = UIColor(red: 0.24, green: 0.28, blue: 0.32, alpha: 1)
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.layer.cornerRadius = 45
        return view
    }()
    private let avatarContainer = UIView()
    private let nameLabel = EditProfileViewController.makeFieldLabel("Nombre para mostrar")
    private let nameField: FormTextField = {
        let field = FormTextField(placeholder: "Ingresa tu nombre para mostrar")
        field.textContentType = .name
        field.autocapitalizationType = .words
        field.returnKeyType = .next
        field.accessibilityLabel = "Nombre para mostrar"
        return field
    }()
    private let bioLabel = EditProfileViewController.makeFieldLabel("Tu biografía")
    private let bioView: FormTextView = {
        let view = FormTextView(placeholder: "Cuéntanos un poco sobre ti")
        view.accessibilityLabel = "Tu biografía"
        return view
    }()
    private let interestsTitleLabel: UILabel = {
        let label = UILabel()
        label.text = "Intereses"
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 18, weight: .bold)
        return label
    }()
    private let interestCountLabel: UILabel = {
        let label = UILabel()
        label.text = "0/5"
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 16, weight: .regular)
        return label
    }()
    private let interestCaptionLabel: UILabel = {
        let label = UILabel()
        label.text = "Elige hasta 5. Aparecerán en tu perfil."
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 14, weight: .regular)
        label.numberOfLines = 0
        return label
    }()
    private let interestTagsView: InterestTagCollectionView
    private let footnoteLabel: UILabel = {
        let label = UILabel()
        label.text = "Sé amable. Nunca compartas públicamente tu teléfono ni tu ubicación exacta."
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 14, weight: .regular)
        label.numberOfLines = 0
        label.setLineSpacing(7)
        return label
    }()
    private let saveButton = GradientButton(
        title: "Guardar cambios",
        icon: UIImage(named: "action_checkmark")?.withRenderingMode(.alwaysOriginal),
        iconPlacement: .trailing
    )
    private let loadingIndicator: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .large)
        view.color = AppTheme.primaryText
        view.hidesWhenStopped = true
        return view
    }()

    init(
        viewModel: EditProfileViewModel,
        imageLoader: RemoteImageLoading,
        coordinator: EditProfileCoordinating
    ) {
        self.imageLoader = imageLoader
        self.coordinator = coordinator
        interestTagsView = InterestTagCollectionView(imageLoader: imageLoader)
        super.init(viewModel: viewModel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func configureAppearance() {
        super.configureAppearance()
        view.backgroundColor = AppTheme.background
        navigationItem.title = "Editar perfil"
        navigationItem.largeTitleDisplayMode = .never
    }

    override func buildViewHierarchy() {
        super.buildViewHierarchy()
        avatarContainer.addSubview(avatarView)
        avatarView.isUserInteractionEnabled = true
        avatarView.accessibilityLabel = "Cambiar foto de perfil"
        avatarView.accessibilityTraits = .button
        let avatarTap = UITapGestureRecognizer(target: self, action: #selector(requestAvatarPicker))
        avatarView.addGestureRecognizer(avatarTap)
        let nameSection = makeFieldSection(label: nameLabel, field: nameField)
        let bioSection = makeFieldSection(label: bioLabel, field: bioView)
        let interestHeader = UIStackView(arrangedSubviews: [
            interestsTitleLabel,
            UIView(),
            interestCountLabel
        ])
        interestHeader.axis = .horizontal
        interestHeader.alignment = .center
        interestHeader.spacing = 12

        [
            headlineLabel,
            avatarContainer,
            nameSection,
            bioSection,
            interestHeader,
            interestCaptionLabel,
            interestTagsView,
            footnoteLabel,
            saveButton
        ].forEach(contentStack.addArrangedSubview)
        contentStack.setCustomSpacing(22, after: headlineLabel)
        contentStack.setCustomSpacing(28, after: avatarContainer)
        contentStack.setCustomSpacing(24, after: nameSection)
        contentStack.setCustomSpacing(26, after: bioSection)
        contentStack.setCustomSpacing(12, after: interestHeader)
        contentStack.setCustomSpacing(18, after: interestCaptionLabel)
        contentStack.setCustomSpacing(28, after: interestTagsView)
        contentStack.setCustomSpacing(20, after: footnoteLabel)

        view.addSubview(scrollView)
        scrollView.addSubview(contentStack)
        view.addSubview(loadingIndicator)
        nameField.rx.controlEvent(.editingDidEndOnExit)
            .subscribe(with: bioView, onNext: { textView, _ in
                textView.becomeFirstResponder()
            })
            .disposed(by: disposeBag)
    }

    override func makeConstraints() {
        super.makeConstraints()
        scrollView.snp.makeConstraints { make in
            make.edges.equalTo(view.safeAreaLayoutGuide)
        }
        contentStack.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide).inset(
                UIEdgeInsets(top: 24, left: 24, bottom: 28, right: 24)
            )
            make.width.equalTo(scrollView.frameLayoutGuide).inset(24)
        }
        avatarView.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview()
            make.leading.equalToSuperview()
            make.trailing.lessThanOrEqualToSuperview()
            make.width.height.equalTo(90)
        }
        bioView.snp.makeConstraints { make in
            make.height.greaterThanOrEqualTo(122)
        }
        saveButton.snp.makeConstraints { make in
            make.height.greaterThanOrEqualTo(56)
        }
        loadingIndicator.snp.makeConstraints { make in
            make.center.equalTo(view.safeAreaLayoutGuide)
        }
    }

    override func bindViewModel() {
        super.bindViewModel()
        let output = viewModel.transform(input: .init(
            load: loadRelay.asObservable(),
            name: nameField.rx.text.orEmpty.asObservable(),
            bio: bioView.rx.text.orEmpty.asObservable(),
            interestTapped: interestTagsView.tappedCode,
            avatarPickerTapped: avatarPickerTappedRelay.asObservable(),
            avatarSelected: avatarSelectedRelay.asObservable(),
            avatarSelectionFailed: avatarSelectionFailedRelay.asObservable(),
            saveTapped: saveButton.rx.tap.asObservable()
        ))
        output.user
            .compactMap { $0 }
            .drive(with: self) { owner, user in
                owner.applyInitialUser(user)
            }
            .disposed(by: disposeBag)
        Driver.combineLatest(output.interests, output.selectedCodes)
            .drive(with: self) { owner, value in
                owner.interestTagsView.update(
                    items: value.0.map {
                        InterestTagCollectionView.Item(
                            code: $0.code,
                            name: $0.name,
                            iconURL: $0.iconUrl
                        )
                    },
                    selectedCodes: value.1
                )
            }
            .disposed(by: disposeBag)
        output.selectionCount.drive(interestCountLabel.rx.text).disposed(by: disposeBag)
        output.avatarData
            .compactMap { $0 }
            .drive(with: avatarView) { imageView, data in
                imageView.image = UIImage(data: data)
            }
            .disposed(by: disposeBag)
        output.canSave
            .drive(with: saveButton) { button, canSave in
                button.isEnabled = canSave
            }
            .disposed(by: disposeBag)
        Driver.combineLatest(output.isLoading, output.isSaving)
            .drive(with: self) { owner, state in
                state.0 || state.1
                    ? owner.loadingIndicator.startAnimating()
                    : owner.loadingIndicator.stopAnimating()
            }
            .disposed(by: disposeBag)
        output.isSaving
            .drive(with: saveButton) { button, isSaving in
                button.update(
                    title: isSaving ? "Guardando…" : "Guardar cambios",
                    icon: isSaving
                        ? nil
                        : UIImage(named: "action_checkmark")?.withRenderingMode(.alwaysOriginal)
                )
            }
            .disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in
                owner.showError(title: "No se pudo actualizar tu perfil", message: message)
            }
            .disposed(by: disposeBag)
        output.showAvatarPicker
            .emit(with: self) { owner, _ in owner.showAvatarPicker() }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in
                owner.coordinator?.handleEditProfileRoute(route)
            }
            .disposed(by: disposeBag)
        loadRelay.accept(())
    }

    private func applyInitialUser(_ user: AuthenticatedUser) {
        guard !didApplyInitialUser else { return }
        didApplyInitialUser = true
        nameField.text = user.name
        bioView.text = user.bio
        bioView.sendActionsForTextChange()
        loadAvatar(from: user.avatarUrl.flatMap(URL.init(string:)))
    }

    private func loadAvatar(from url: URL?) {
        avatarDisposeBag = DisposeBag()
        avatarView.image = nil
        guard let url else { return }
        imageLoader.loadImage(from: url)
            .observe(on: MainScheduler.instance)
            .subscribe(with: avatarView, onSuccess: { imageView, image in
                imageView.image = image
            })
            .disposed(by: avatarDisposeBag)
    }

    @objc private func requestAvatarPicker() {
        avatarPickerTappedRelay.accept(())
    }

    private func showAvatarPicker() {
        var configuration = PHPickerConfiguration(photoLibrary: .shared())
        configuration.filter = .images
        configuration.selectionLimit = 1
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        showDetailViewController(picker, sender: self)
    }

    private func makeFieldSection(label: UILabel, field: UIView) -> UIStackView {
        let stack = UIStackView(arrangedSubviews: [label, field])
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 10
        return stack
    }

    private static func makeFieldLabel(_ title: String) -> UILabel {
        let label = UILabel()
        label.text = title
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 16, weight: .regular)
        return label
    }
}

extension EditProfileViewController: PHPickerViewControllerDelegate {
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider else { return }
        guard provider.canLoadObject(ofClass: UIImage.self) else {
            avatarSelectionFailedRelay.accept("No se pudo abrir esa foto. Elige otra.")
            return
        }
        provider.loadObject(ofClass: UIImage.self) { [weak self] object, _ in
            guard let self = self else { return }
            guard
                let image = object as? UIImage,
                let data = image.jpegData(compressionQuality: 0.86),
                data.count <= 5 * 1_024 * 1_024
            else {
                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }
                    self.avatarSelectionFailedRelay.accept(
                        "Elige una foto de menos de 5 MB."
                    )
                }
                return
            }
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.avatarSelectedRelay.accept(data)
            }
        }
    }
}

private extension UITextView {
    func sendActionsForTextChange() {
        NotificationCenter.default.post(
            name: UITextView.textDidChangeNotification,
            object: self
        )
    }
}
