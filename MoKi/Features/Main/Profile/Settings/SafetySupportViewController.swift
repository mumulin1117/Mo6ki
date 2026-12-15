import RxCocoa
import RxSwift
import SnapKit
import UIKit

protocol SafetySupportCoordinating: AnyObject {
    func handleSafetySupportRoute(_ route: SafetySupportRoute)
}

final class SafetySupportViewController: BaseViewController<SafetySupportViewModel> {
    private weak var coordinator: SafetySupportCoordinating?
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let contactButton: UIButton = {
        var configuration = UIButton.Configuration.plain()
        configuration.title = "Escribir una nota de ayuda"
        configuration.image = UIImage(named: "email_icon")?.withRenderingMode(.alwaysOriginal)
        configuration.imagePadding = 12
        configuration.baseForegroundColor = .white
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 15, leading: 20, bottom: 15, trailing: 20)
        let button = UIButton(configuration: configuration)
        button.titleLabel?.font = AppTheme.roundedFont(size: 18, weight: .regular)
        button.layer.cornerRadius = 26
        button.layer.borderWidth = 1
        button.layer.borderColor = AppTheme.fieldBorder.cgColor
        return button
    }()
    private let savedRow = SettingsMenuRow(
        assetName: "clock_icon_white", placeholderColor: nil, title: "Notas guardadas"
    )

    init(viewModel: SafetySupportViewModel, coordinator: SafetySupportCoordinating) {
        self.coordinator = coordinator
        super.init(viewModel: viewModel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }

    override func configureAppearance() {
        view.backgroundColor = AppTheme.background
        navigationItem.title = "Seguridad y ayuda"
    }

    override func buildViewHierarchy() {
        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 0
        view.addSubview(scrollView)
        scrollView.addSubview(contentStack)

        let shieldIcon = UIImageView(
            image: UIImage(named: "safety_support_shield")?.withRenderingMode(.alwaysOriginal)
        )
        shieldIcon.contentMode = .scaleAspectFit
        shieldIcon.snp.makeConstraints { $0.width.height.equalTo(40) }
        contentStack.addArrangedSubview(shieldIcon)
        shieldIcon.snp.makeConstraints { $0.width.equalTo(40) }
        contentStack.setCustomSpacing(24, after: shieldIcon)
        contentStack.addArrangedSubview(makeLabel(
            "Buena compañía.\nLímites claros.", size: 36, weight: .bold, color: .white
        ))
        contentStack.setCustomSpacing(28, after: contentStack.arrangedSubviews.last!)
        addSection(
            title: "Reúnete en público",
            body: "Permanece en el restaurante acordado. Organiza tu transporte y mantén informada a una persona de confianza."
        )
        addSection(
            title: "Tú tienes el control",
            body: "Solo las amistades aceptadas pueden enviar mensajes o regalos. Denuncia conductas preocupantes desde el menú de opciones. Bloquear impide nuevos contactos."
        )
        addSection(
            title: "¿Necesitas ayuda urgente?",
            body: "Contacta a los servicios de emergencia locales si estás en peligro inmediato. Esta app no es un servicio de emergencia."
        )
        contentStack.addArrangedSubview(contactButton)
        contentStack.setCustomSpacing(20, after: contactButton)
        contentStack.addArrangedSubview(savedRow)
        contentStack.addArrangedSubview(SettingsViewController.makeDivider())
        let note = makeLabel(
            "Las denuncias de cenas se envían a moderación. Las notas de ayuda permanecen en este dispositivo y no se envían al equipo de soporte.",
            size: 14, weight: .regular, color: AppTheme.secondaryText
        )
        note.setLineSpacing(6)
        contentStack.addArrangedSubview(note)
        contentStack.setCustomSpacing(14, after: savedRow)
    }

    override func makeConstraints() {
        scrollView.snp.makeConstraints { $0.edges.equalTo(view.safeAreaLayoutGuide) }
        contentStack.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide).inset(
                UIEdgeInsets(top: 34, left: 24, bottom: 30, right: 24)
            )
            make.width.equalTo(scrollView.frameLayoutGuide).inset(24)
        }
        contactButton.snp.makeConstraints { $0.height.greaterThanOrEqualTo(54) }
    }

    override func bindViewModel() {
        let output = viewModel.transform(input: .init(
            contactSupportTapped: contactButton.rx.tap.asObservable(),
            savedRequestsTapped: savedRow.rx.controlEvent(.touchUpInside).asObservable()
        ))
        output.route
            .emit(with: self) { owner, route in owner.coordinator?.handleSafetySupportRoute(route) }
            .disposed(by: disposeBag)
    }

    private func addSection(title: String, body: String) {
        let section = UIStackView(arrangedSubviews: [
            makeLabel(title, size: 18, weight: .bold, color: .white),
            makeLabel(body, size: 16, weight: .regular, color: AppTheme.secondaryText)
        ])
        section.axis = .vertical
        section.spacing = 14
        contentStack.addArrangedSubview(section)
        contentStack.setCustomSpacing(26, after: section)
    }

    private func makeLabel(
        _ text: String, size: CGFloat, weight: UIFont.Weight, color: UIColor
    ) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = color
        label.font = AppTheme.roundedFont(size: size, weight: weight)
        label.numberOfLines = 0
        label.setLineSpacing(size > 20 ? 2 : 7)
        return label
    }
}
