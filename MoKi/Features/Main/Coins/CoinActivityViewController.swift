import RxCocoa
import RxSwift
import SnapKit
import UIKit

final class CoinActivityViewController: BaseViewController<CoinActivityViewModel> {
    private let loadRelay = PublishRelay<Void>()

    private let scrollView: UIScrollView = {
        let view = UIScrollView()
        view.alwaysBounceVertical = true
        view.showsVerticalScrollIndicator = false
        return view
    }()
    private let contentStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 54
        return stack
    }()
    private let heroLabel: UILabel = {
        let label = UILabel()
        label.text = "Cada pequeño\ngesto."
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 38, weight: .bold)
        label.numberOfLines = 0
        return label
    }()
    private let recordsStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .fill
        stack.spacing = 0
        stack.isHidden = true
        return stack
    }()
    private let emptyStateStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 0
        return stack
    }()
    private let emptyIconView: UIImageView = {
        let image = UIImage(named: "gift_white")?.withRenderingMode(.alwaysTemplate)
        let view = UIImageView(image: image)
        view.tintColor = UIColor(red: 1, green: 0.39, blue: 0.58, alpha: 1)
        view.contentMode = .scaleAspectFit
        return view
    }()
    private let emptyTitleLabel: UILabel = {
        let label = UILabel()
        label.text = "Un nuevo comienzo."
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 25, weight: .bold)
        label.textAlignment = .center
        return label
    }()
    private let emptyMessageLabel: UILabel = {
        let label = UILabel()
        label.text = "Tus compras de monedas y regalos aparecerán\naquí."
        label.textColor = UIColor(white: 0.32, alpha: 1)
        label.font = AppTheme.roundedFont(size: 18, weight: .regular)
        label.textAlignment = .center
        label.numberOfLines = 0
        return label
    }()
    private let loadingIndicator: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .large)
        view.color = AppTheme.primaryText
        view.hidesWhenStopped = true
        return view
    }()

    override func configureAppearance() {
        super.configureAppearance()
        view.backgroundColor = AppTheme.background
        navigationItem.title = "Actividad de monedas"
        navigationItem.largeTitleDisplayMode = .never
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        loadRelay.accept(())
    }

    override func buildViewHierarchy() {
        super.buildViewHierarchy()
        view.addSubview(scrollView)
        scrollView.addSubview(contentStack)
        view.addSubview(loadingIndicator)

        emptyStateStack.addArrangedSubview(emptyIconView)
        emptyStateStack.addArrangedSubview(emptyTitleLabel)
        emptyStateStack.addArrangedSubview(emptyMessageLabel)
        emptyStateStack.setCustomSpacing(32, after: emptyIconView)
        emptyStateStack.setCustomSpacing(18, after: emptyTitleLabel)

        contentStack.addArrangedSubview(heroLabel)
        contentStack.addArrangedSubview(recordsStack)
        contentStack.addArrangedSubview(emptyStateStack)
    }

    override func makeConstraints() {
        super.makeConstraints()
        scrollView.snp.makeConstraints { make in
            make.edges.equalTo(view.safeAreaLayoutGuide)
        }
        contentStack.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide).inset(
                UIEdgeInsets(top: 54, left: 24, bottom: 40, right: 24)
            )
            make.width.equalTo(scrollView.frameLayoutGuide).inset(24)
        }
        emptyIconView.snp.makeConstraints { make in
            make.width.height.equalTo(48)
        }
        loadingIndicator.snp.makeConstraints { make in
            make.center.equalTo(view.safeAreaLayoutGuide)
        }
    }

    override func bindViewModel() {
        super.bindViewModel()
        let output = viewModel.transform(input: .init(load: loadRelay.asObservable()))
        output.state
            .drive(with: self) { owner, state in
                owner.apply(state)
            }
            .disposed(by: disposeBag)
        output.isLoading
            .drive(with: self) { owner, isLoading in
                isLoading
                    ? owner.loadingIndicator.startAnimating()
                    : owner.loadingIndicator.stopAnimating()
            }
            .disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in
                owner.showError(title: "No se pudo cargar la actividad de monedas", message: message)
            }
            .disposed(by: disposeBag)
    }

    private func apply(_ state: CoinActivityState) {
        recordsStack.arrangedSubviews.forEach { view in
            recordsStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        switch state {
        case .empty:
            recordsStack.isHidden = true
            emptyStateStack.isHidden = false
        case let .records(items):
            items.enumerated().forEach { index, item in
                recordsStack.addArrangedSubview(CoinActivityRowView(item: item))
                if index < items.count - 1 {
                    recordsStack.addArrangedSubview(Self.makeDivider())
                }
            }
            recordsStack.addArrangedSubview(Self.makeDivider())
            recordsStack.isHidden = false
            emptyStateStack.isHidden = true
        }
    }

    private static func makeDivider() -> UIView {
        let view = UIView()
        view.backgroundColor = UIColor(white: 0.27, alpha: 1)
        view.snp.makeConstraints { make in
            make.height.equalTo(1 / UIScreen.main.scale)
        }
        return view
    }
}

private final class CoinActivityRowView: UIView {
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 17, weight: .bold)
        label.numberOfLines = 0
        return label
    }()
    private let dateLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 15, weight: .regular)
        return label
    }()
    private let amountLabel: UILabel = {
        let label = UILabel()
        label.textAlignment = .right
        label.font = AppTheme.roundedFont(size: 18, weight: .regular)
        return label
    }()

    init(item: CoinActivityItem) {
        super.init(frame: .zero)
        titleLabel.text = item.title
        dateLabel.text = item.dateText
        amountLabel.text = item.amountText
        amountLabel.textColor = item.isCredit
            ? UIColor(red: 1, green: 0.39, blue: 0.58, alpha: 1)
            : AppTheme.primaryText

        let textStack = UIStackView(arrangedSubviews: [titleLabel, dateLabel])
        textStack.axis = .vertical
        textStack.alignment = .fill
        textStack.spacing = 10
        addSubview(textStack)
        addSubview(amountLabel)
        textStack.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview().inset(22)
            make.leading.equalToSuperview()
            make.trailing.lessThanOrEqualTo(amountLabel.snp.leading).offset(-16)
        }
        amountLabel.snp.makeConstraints { make in
            make.trailing.equalToSuperview()
            make.centerY.equalToSuperview()
        }
        amountLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

