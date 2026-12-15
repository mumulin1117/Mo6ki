import UIKit
import SnapKit
import RxCocoa
import RxSwift

final class SessionViewController: BaseViewController<SessionViewModel> {
    private weak var coordinator: AuthCoordinating?

    private let statusLabel: UILabel = {
        let label = UILabel()
        label.text = "Iniciaste sesión."
        label.font = .preferredFont(forTextStyle: .title1)
        label.textAlignment = .center
        return label
    }()

    private let logoutButton: UIButton = {
        var configuration = UIButton.Configuration.filled()
        configuration.title = "Cerrar sesión"
        return UIButton(configuration: configuration)
    }()

    init(viewModel: SessionViewModel, coordinator: AuthCoordinating) {
        self.coordinator = coordinator
        super.init(viewModel: viewModel)
    }

    override func configureAppearance() {
        super.configureAppearance()
        view.backgroundColor = .systemBackground
    }

    override func buildViewHierarchy() {
        super.buildViewHierarchy()
        view.addSubview(statusLabel)
        view.addSubview(logoutButton)
    }

    override func makeConstraints() {
        super.makeConstraints()
        statusLabel.snp.makeConstraints { make in
            make.centerX.equalToSuperview()
            make.centerY.equalToSuperview().offset(-30)
        }
        logoutButton.snp.makeConstraints { make in
            make.top.equalTo(statusLabel.snp.bottom).offset(24)
            make.centerX.equalToSuperview()
        }
    }

    override func bindViewModel() {
        super.bindViewModel()
        let output = viewModel.transform(input: .init(logoutTapped: logoutButton.rx.tap.asObservable()))
        output.isLoading.map(!).drive(logoutButton.rx.isEnabled).disposed(by: disposeBag)
        output.errorMessage
            .emit(with: self) { owner, message in
                owner.showError(title: "No se pudo cerrar la sesión", message: message)
            }
            .disposed(by: disposeBag)
        output.route
            .emit(with: self) { owner, route in
                switch route {
                case .loggedOut:
                    owner.coordinator?.showWelcome()
                }
            }
            .disposed(by: disposeBag)
    }
}
