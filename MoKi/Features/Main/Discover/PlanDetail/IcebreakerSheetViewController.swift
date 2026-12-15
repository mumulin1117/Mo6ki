import RxCocoa
import RxSwift
import SnapKit
import UIKit

final class IcebreakerSheetViewController: BaseViewController<IcebreakerSheetViewModel> {
    private let onClose: () -> Void
    private let grabberView: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.white.withAlphaComponent(0.32)
        view.layer.cornerRadius = 2.5
        return view
    }()
    private let titleLabel: UILabel = {
        let label = UILabel()
        label.text = "Un buen punto de partida"
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 28, weight: .bold)
        return label
    }()
    private let closeButton: UIButton = {
        let button = UIButton(type: .custom)
        button.setImage(
            UIImage(named: "close_circle_icon")?.withRenderingMode(.alwaysOriginal),
            for: .normal
        )
        button.accessibilityLabel = "Cerrar preguntas para romper el hielo"
        return button
    }()
    private let eyebrowLabel: UILabel = {
        let label = UILabel()
        label.text = "EN TU MESA"
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 15, weight: .bold)
        label.attributedText = NSAttributedString(
            string: "EN TU MESA",
            attributes: [.kern: 3.0]
        )
        return label
    }()
    private let questionLabel: UILabel = {
        let label = UILabel()
        label.textColor = AppTheme.primaryText
        label.font = AppTheme.roundedFont(size: 34, weight: .bold)
        label.numberOfLines = 0
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.82
        return label
    }()
    private let anotherButton: UIButton = {
        var configuration = UIButton.Configuration.plain()
        configuration.title = "Otra pregunta"
        configuration.image = UIImage(named: "icebreaker_question")?
            .withRenderingMode(.alwaysOriginal)
        configuration.imagePlacement = .trailing
        configuration.imagePadding = 12
        configuration.baseForegroundColor = AppTheme.primaryText
        let button = UIButton(configuration: configuration)
        button.titleLabel?.font = AppTheme.roundedFont(size: 18, weight: .regular)
        button.layer.borderWidth = 1
        button.layer.borderColor = UIColor.white.withAlphaComponent(0.22).cgColor
        button.layer.cornerRadius = 28
        button.accessibilityLabel = "Mostrar otra pregunta"
        return button
    }()

    init(viewModel: IcebreakerSheetViewModel, onClose: @escaping () -> Void) {
        self.onClose = onClose
        super.init(viewModel: viewModel)
    }

    override func configureAppearance() {
        view.backgroundColor = AppTheme.fieldBackground
        view.layer.borderWidth = 1
        view.layer.borderColor = UIColor.white.withAlphaComponent(0.12).cgColor
    }

    override func buildViewHierarchy() {
        let header = UIStackView(arrangedSubviews: [titleLabel, closeButton])
        header.axis = .horizontal
        header.alignment = .center
        header.spacing = 12
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        closeButton.setContentHuggingPriority(.required, for: .horizontal)

        let contentStack = UIStackView(arrangedSubviews: [header, eyebrowLabel, questionLabel, anotherButton])
        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 0
        contentStack.setCustomSpacing(30, after: header)
        contentStack.setCustomSpacing(24, after: eyebrowLabel)
        contentStack.setCustomSpacing(28, after: questionLabel)

        view.addSubview(grabberView)
        view.addSubview(contentStack)
        contentStack.snp.makeConstraints { make in
            make.top.equalTo(grabberView.snp.bottom).offset(12)
            make.leading.trailing.equalTo(view.safeAreaLayoutGuide).inset(24)
            make.bottom.lessThanOrEqualTo(view.safeAreaLayoutGuide).inset(20)
        }
        closeButton.snp.makeConstraints { make in
            make.width.height.equalTo(44)
        }
        anotherButton.snp.makeConstraints { make in
            make.height.equalTo(56)
        }
    }

    override func makeConstraints() {
        grabberView.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(12)
            make.centerX.equalToSuperview()
            make.width.equalTo(44)
            make.height.equalTo(5)
        }
    }

    override func bindViewModel() {
        let output = viewModel.transform(input: .init(
            anotherTapped: anotherButton.rx.tap.asObservable(),
            closeTapped: closeButton.rx.tap.asObservable()
        ))
        output.question.drive(questionLabel.rx.text).disposed(by: disposeBag)
        output.close
            .emit(with: self, onNext: { owner, _ in owner.onClose() })
            .disposed(by: disposeBag)
    }
}
