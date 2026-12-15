import RxCocoa
import RxSwift
import SnapKit
import UIKit

protocol GiftPickerCoordinating: AnyObject {
    func handleGiftPickerRoute(_ route: GiftPickerRoute, context: ChatDetailContext)
}

final class GiftPickerViewController: BaseViewController<GiftPickerViewModel> {
    private weak var coordinator: GiftPickerCoordinating?
    private let imageLoader: RemoteImageLoading
    private let closeTap = PublishRelay<Void>()
    private let giftTap = PublishRelay<VirtualGift>()
    private let continueTap = PublishRelay<Void>()
    private var content: GiftPickerContent?

    private let grabber: UIView = {
        let view = UIView()
        view.backgroundColor = AppTheme.secondaryText.withAlphaComponent(0.6)
        view.layer.cornerRadius = 2.5
        return view
    }()
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.text = "Un pequeño agradecimiento"
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 28, weight: .bold)
        return label
    }()
    private let subtitleLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 17, weight: .regular)
        return label
    }()
    private let closeButton: UIButton = {
        let button = UIButton(type: .system)
        button.backgroundColor = AppTheme.fieldBorder.withAlphaComponent(0.65)
        button.tintColor = .white
        button.setImage(UIImage(systemName: "xmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 22, weight: .regular)), for: .normal)
        button.layer.cornerRadius = 26
        button.accessibilityLabel = "Cerrar"
        return button
    }()
    private let collectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 12
        layout.minimumLineSpacing = 12
        let view = UICollectionView(frame: .zero, collectionViewLayout: layout)
        view.backgroundColor = .clear
        view.alwaysBounceVertical = true
        view.showsVerticalScrollIndicator = false
        view.contentInset = UIEdgeInsets(top: 8, left: 0, bottom: 8, right: 0)
        return view
    }()
    private let coinImageView: UIImageView = {
        let view = UIImageView(image: UIImage(named: "gift_coin")?.withRenderingMode(.alwaysOriginal))
        view.contentMode = .scaleAspectFit
        return view
    }()
    private let balanceLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 17, weight: .regular)
        return label
    }()
    private let continueButton = GradientButton(
        title: "Continuar",
        icon: UIImage(systemName: "arrow.right"),
        iconPlacement: .trailing
    )
    private let disclaimerLabel: UILabel = {
        let label = UILabel()
        label.text = "Solo regalos virtuales. Sin valor en efectivo. Tu amistad recibe un mensaje de regalo, no monedas."
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 13, weight: .regular)
        label.numberOfLines = 0
        return label
    }()

    init(
        viewModel: GiftPickerViewModel,
        imageLoader: RemoteImageLoading,
        coordinator: GiftPickerCoordinating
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
        view.backgroundColor = UIColor(red: 0.16, green: 0.16, blue: 0.18, alpha: 1)
        subtitleLabel.text = "Para \(viewModel.context.subject.name)"
        continueButton.layer.cornerRadius = 28
    }

    override func buildViewHierarchy() {
        collectionView.register(GiftCollectionCell.self, forCellWithReuseIdentifier: GiftCollectionCell.reuseID)
        collectionView.dataSource = self
        collectionView.delegate = self
        [grabber, titleLabel, subtitleLabel, closeButton, collectionView, coinImageView,
         balanceLabel, continueButton, disclaimerLabel].forEach(view.addSubview)
    }

    override func makeConstraints() {
        grabber.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.centerX.equalToSuperview()
            make.width.equalTo(44)
            make.height.equalTo(5)
        }
        titleLabel.snp.makeConstraints { make in
            make.top.equalTo(grabber.snp.bottom).offset(12)
            make.leading.equalTo(view.safeAreaLayoutGuide).offset(24)
            make.trailing.lessThanOrEqualTo(closeButton.snp.leading).offset(-12)
        }
        subtitleLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(8)
            make.leading.equalTo(titleLabel)
        }
        closeButton.snp.makeConstraints { make in
            make.top.equalTo(grabber.snp.bottom).offset(10)
            make.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
            make.width.height.equalTo(52)
        }
        collectionView.snp.makeConstraints { make in
            make.top.equalTo(subtitleLabel.snp.bottom).offset(16)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
            make.bottom.equalTo(balanceLabel.snp.top).offset(-12)
        }
        coinImageView.snp.makeConstraints { make in
            make.leading.equalTo(view.safeAreaLayoutGuide).offset(24)
            make.centerY.equalTo(balanceLabel)
            make.width.height.equalTo(22)
        }
        balanceLabel.snp.makeConstraints { make in
            make.leading.equalTo(coinImageView.snp.trailing).offset(10)
            make.bottom.equalTo(continueButton.snp.top).offset(-18)
        }
        continueButton.snp.makeConstraints { make in
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
            make.bottom.equalTo(disclaimerLabel.snp.top).offset(-14)
            make.height.equalTo(56)
        }
        disclaimerLabel.snp.makeConstraints { make in
            make.leading.trailing.equalTo(continueButton)
            make.bottom.equalTo(view.safeAreaLayoutGuide).inset(18)
        }
    }

    override func bindViewModel() {
        closeButton.rx.tap.bind(to: closeTap).disposed(by: disposeBag)
        continueButton.rx.tap.bind(to: continueTap).disposed(by: disposeBag)
        let output = viewModel.transform(input: .init(
            load: .just(()),
            closeTapped: closeTap.asObservable(),
            giftTapped: giftTap.asObservable(),
            continueTapped: continueTap.asObservable()
        ))
        output.content
            .drive(with: self) { owner, content in
                owner.content = content
                owner.balanceLabel.text = "\(content.balanceCoins) monedas"
                let price = content.gifts.first(where: { $0.id == content.selectedGiftID })?.priceCoins
                owner.continueButton.update(
                    title: price.map { "Continuar · \($0) monedas" } ?? "Continuar",
                    icon: UIImage(systemName: "arrow.right")
                )
                owner.collectionView.reloadData()
            }
            .disposed(by: disposeBag)
        output.isContinueEnabled.drive(continueButton.rx.isEnabled).disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in owner.showToast(message: message) }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in
                owner.coordinator?.handleGiftPickerRoute(route, context: owner.viewModel.context)
            }
            .disposed(by: disposeBag)
    }
}

extension GiftPickerViewController: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        content?.gifts.count ?? 0
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let gift = content?.gifts[indexPath.item],
              let cell = collectionView.dequeueReusableCell(
                withReuseIdentifier: GiftCollectionCell.reuseID,
                for: indexPath
              ) as? GiftCollectionCell else { return UICollectionViewCell() }
        cell.configure(
            gift: gift,
            selected: gift.id == content?.selectedGiftID,
            imageLoader: imageLoader
        )
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard let gift = content?.gifts[indexPath.item] else { return }
        giftTap.accept(gift)
    }

    func collectionView(
        _ collectionView: UICollectionView,
        layout collectionViewLayout: UICollectionViewLayout,
        sizeForItemAt indexPath: IndexPath
    ) -> CGSize {
        let width = floor((collectionView.bounds.width - 12) / 2)
        return CGSize(width: width, height: 188)
    }
}

private final class GiftCollectionCell: UICollectionViewCell {
    static let reuseID = "GiftCollectionCell"
    private var imageDisposeBag = DisposeBag()
    private var representedURL: URL?
    private let giftImageView: UIImageView = {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        return view
    }()
    private let nameLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 15, weight: .bold)
        label.textAlignment = .center
        label.numberOfLines = 2
        return label
    }()
    private let coinImageView = UIImageView(
        image: UIImage(named: "gift_coin")?.withRenderingMode(.alwaysOriginal)
    )
    private let priceLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 14, weight: .regular)
        return label
    }()
    private let checkView: UIImageView = {
        let view = UIImageView(image: UIImage(systemName: "checkmark.circle.fill"))
        view.tintColor = AppTheme.accent
        view.backgroundColor = AppTheme.fieldBackground
        view.layer.cornerRadius = 12
        return view
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = AppTheme.fieldBackground
        contentView.layer.cornerRadius = 18
        contentView.layer.borderWidth = 1
        let priceStack = UIStackView(arrangedSubviews: [coinImageView, priceLabel])
        priceStack.axis = .horizontal
        priceStack.alignment = .center
        priceStack.spacing = 6
        [giftImageView, nameLabel, priceStack, checkView].forEach(contentView.addSubview)
        giftImageView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(14)
            make.centerX.equalToSuperview()
            make.width.height.equalTo(104)
        }
        nameLabel.snp.makeConstraints { make in
            make.top.equalTo(giftImageView.snp.bottom).offset(6)
            make.leading.trailing.equalToSuperview().inset(8)
        }
        priceStack.snp.makeConstraints { make in
            make.top.equalTo(nameLabel.snp.bottom).offset(5)
            make.centerX.equalToSuperview()
            make.bottom.lessThanOrEqualToSuperview().inset(12)
        }
        coinImageView.snp.makeConstraints { $0.width.height.equalTo(18) }
        checkView.snp.makeConstraints { make in
            make.top.trailing.equalToSuperview().inset(10)
            make.width.height.equalTo(24)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }

    override func prepareForReuse() {
        super.prepareForReuse()
        imageDisposeBag = DisposeBag()
        representedURL = nil
        giftImageView.image = nil
    }

    func configure(gift: VirtualGift, selected: Bool, imageLoader: RemoteImageLoading) {
        nameLabel.text = gift.name
        priceLabel.text = "\(gift.priceCoins) monedas"
        checkView.isHidden = !selected
        contentView.layer.borderColor = (selected ? AppTheme.gradientStart : AppTheme.fieldBorder).cgColor
        representedURL = gift.imageURL
        imageLoader.loadImage(from: gift.imageURL)
            .subscribe(with: self, onSuccess: { owner, image in
                guard owner.representedURL == gift.imageURL else { return }
                owner.giftImageView.image = image
            })
            .disposed(by: imageDisposeBag)
    }
}
