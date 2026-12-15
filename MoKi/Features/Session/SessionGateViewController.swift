import UIKit
import SnapKit
import RxCocoa
import RxSwift

final class SessionGateViewController: BaseViewController<SessionGateViewModel> {
    private weak var coordinator: AuthCoordinating?

    private let activityIndicator: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .large)
        view.color = AppTheme.accent
        view.hidesWhenStopped = true
        return view
    }()

    private let statusLabel: UILabel = {
        let label = UILabel()
        label.text = "Cargando tu perfil…"
        label.textColor = AppTheme.secondaryText
        label.font = AppTheme.roundedFont(size: 16, weight: .medium)
        label.textAlignment = .center
        return label
    }()

    private let retryButton: UIButton = {
        var configuration = UIButton.Configuration.plain()
        configuration.title = "Reintentar"
        configuration.baseForegroundColor = AppTheme.accent
        let button = UIButton(configuration: configuration)
        button.isHidden = true
        return button
    }()

    init(viewModel: SessionGateViewModel, coordinator: AuthCoordinating) {
        self.coordinator = coordinator
        super.init(viewModel: viewModel)
    }

    override func configureAppearance() {
        super.configureAppearance()
        view.backgroundColor = AppTheme.background
    }

    override func buildViewHierarchy() {
        super.buildViewHierarchy()
        let stack = UIStackView(arrangedSubviews: [activityIndicator, statusLabel, retryButton])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 16
        view.addSubview(stack)
        stack.snp.makeConstraints { make in
            make.center.equalTo(view.safeAreaLayoutGuide)
            make.leading.greaterThanOrEqualTo(view.safeAreaLayoutGuide).offset(24)
            make.trailing.lessThanOrEqualTo(view.safeAreaLayoutGuide).inset(24)
        }
    }

    override func bindViewModel() {
        super.bindViewModel()
        let output = viewModel.transform(input: .init(
            load: .just(()),
            retryTapped: retryButton.rx.tap.asObservable()
        ))
        output.isLoading
            .drive(with: self) { owner, loading in
                loading ? owner.activityIndicator.startAnimating() : owner.activityIndicator.stopAnimating()
            }
            .disposed(by: disposeBag)
        output.canRetry.map(!).drive(retryButton.rx.isHidden).disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in
                owner.showError(title: "No se pudo cargar tu perfil", message: message)
            }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in
                switch route {
                case .authenticated:
                    owner.coordinator?.showAuthenticated()
                case .profileSetup:
                    owner.coordinator?.showProfileSetup(allowsBack: false)
                case .signedOut:
                    owner.coordinator?.showWelcome()
                }
            }
            .disposed(by: disposeBag)
    }
}
