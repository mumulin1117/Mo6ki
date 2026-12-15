import UIKit
import SnapKit
import RxSwift

class BaseViewController<ViewModel>: UIViewController {
    let viewModel: ViewModel
    let disposeBag = DisposeBag()
    private var visibleToast: AppToastView?
    private var toastDismissWorkItem: DispatchWorkItem?

    init(viewModel: ViewModel) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        configureAppearance()
        buildViewHierarchy()
        makeConstraints()
        bindViewModel()
    }

    func configureAppearance() {}
    func buildViewHierarchy() {}
    func makeConstraints() {}
    func bindViewModel() {}

    func showError(title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Aceptar", style: .default))
        present(alert, animated: true)
    }

    func showToast(message: String, duration: TimeInterval = 3) {
        toastDismissWorkItem?.cancel()
        visibleToast?.removeFromSuperview()

        let toast = AppToastView(message: message)
        visibleToast = toast
        view.addSubview(toast)
        toast.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(12)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
        }

        toast.alpha = 0
        toast.transform = CGAffineTransform(translationX: 0, y: -14)
            .scaledBy(x: 0.98, y: 0.98)
        view.layoutIfNeeded()
        UIView.animate(
            withDuration: 0.32,
            delay: 0,
            usingSpringWithDamping: 0.86,
            initialSpringVelocity: 0.35,
            options: [.curveEaseOut, .beginFromCurrentState, .allowUserInteraction]
        ) {
            toast.alpha = 1
            toast.transform = .identity
        }

        UIAccessibility.post(notification: .announcement, argument: message)

        let workItem = DispatchWorkItem { [weak self, weak toast] in
            guard let self = self, let toast = toast else { return }
            self.dismissToast(toast)
        }
        toastDismissWorkItem = workItem
        DispatchQueue.main.asyncAfter(
            deadline: .now() + max(duration, 0.5),
            execute: workItem
        )
    }

    private func dismissToast(_ toast: AppToastView) {
        guard visibleToast === toast else { return }

        UIView.animate(
            withDuration: 0.24,
            delay: 0,
            options: [.curveEaseIn, .beginFromCurrentState, .allowUserInteraction],
            animations: {
                toast.alpha = 0
                toast.transform = CGAffineTransform(translationX: 0, y: -10)
                    .scaledBy(x: 0.98, y: 0.98)
            },
            completion: { [weak self] _ in
                guard let self = self else { return }
                guard self.visibleToast === toast else { return }
                toast.removeFromSuperview()
                self.visibleToast = nil
                self.toastDismissWorkItem = nil
            }
        )
    }
}
