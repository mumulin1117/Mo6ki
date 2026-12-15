import UIKit
import SnapKit

class BaseAuthViewController<ViewModel>: BaseViewController<ViewModel> {
    let scrollView = UIScrollView()
    let contentView = UIView()

    override func configureAppearance() {
        super.configureAppearance()
        view.backgroundColor = AppTheme.background
        scrollView.alwaysBounceVertical = true
        scrollView.keyboardDismissMode = .interactive
        let tap = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)
    }

    override func buildViewHierarchy() {
        super.buildViewHierarchy()
        view.addSubview(scrollView)
        scrollView.addSubview(contentView)
    }

    override func makeConstraints() {
        super.makeConstraints()
        scrollView.snp.makeConstraints { $0.edges.equalToSuperview() }
        contentView.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide)
            make.width.equalTo(scrollView.frameLayoutGuide)
            make.height.greaterThanOrEqualTo(scrollView.frameLayoutGuide).priority(.low)
        }
    }

    @objc private func dismissKeyboard() { view.endEditing(true) }
}
