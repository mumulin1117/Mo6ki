import SnapKit
import UIKit

final class SettingsDocumentViewModel {
    struct Section {
        let title: String
        let paragraphs: [String]
    }

    struct Content {
        let title: String
        let eyebrow: String
        let introduction: String
        let summary: [String]
        let sections: [Section]
    }

    struct Input {}
    struct Output { let content: Content }

    let document: SettingsDocument

    init(document: SettingsDocument) { self.document = document }

    func transform(input: Input) -> Output {
        let content: Content
        switch document {
        case .communityGuidelines:
            content = Self.communityGuidelines
        case .privacy:
            content = Content(
                title: "Privacidad",
                eyebrow: "TUS DATOS, EXPLICADOS",
                introduction: "La Política de privacidad vigente está disponible en el sitio web oficial de Mo6ki.",
                summary: [],
                sections: []
            )
        case .terms:
            content = Content(
                title: "Términos",
                eyebrow: "LAS REGLAS DE LA MESA",
                introduction: "Los Términos de uso vigentes están disponibles en el sitio web oficial de Mo6ki.",
                summary: [],
                sections: []
            )
        }
        return Output(content: content)
    }

    private static let communityGuidelines = Content(
        title: "Normas de la comunidad",
        eyebrow: "LA BUENA COMPAÑÍA EMPIEZA CON RESPETO",
        introduction: "Mo6ki reúne a las personas mediante planes compartidos y encuentros reales. Estas normas explican la conducta que esperamos en todo Mo6ki, incluidos perfiles, planes, publicaciones, mensajes, regalos e interacciones en persona relacionadas con la app.",
        summary: [
            "Trata a todas las personas con dignidad y respeta sus límites.",
            "Sé honesto sobre quién eres y lo que implica tu plan.",
            "Procura que los encuentros sean legales, públicos y seguros.",
            "Denuncia conductas dañinas y bloquea contactos no deseados."
        ],
        sections: [
            Section(
                title: "1. Respeto, consentimiento e inclusión",
                paragraphs: [
                    "Sé amable y comunícate con respeto. No se permiten el acoso, la intimidación, las amenazas, la persecución, la humillación ni la atención sexual no deseada.",
                    "Respeta un no claro, un cambio de opinión y una petición de espacio. Nunca presiones a alguien para reunirse, compartir información personal, beber alcohol, gastar dinero, enviar un regalo, continuar una conversación o trasladar una interacción a un lugar privado.",
                    "No ataques ni excluyas a personas por su raza, origen étnico, nacionalidad, religión, discapacidad, sexo, identidad de género, orientación sexual, edad u otra característica protegida."
                ]
            ),
            Section(
                title: "2. Autenticidad y confianza",
                paragraphs: [
                    "Usa tu propia identidad y proporciona información real de cuenta y perfil. No suplantes a otra persona, organización o representante de Mo6ki ni engañes sobre tu edad, intenciones, estado de relación o afiliación.",
                    "Describe los planes con honestidad, incluido el lugar, la hora, los costos previstos, el cupo y los cambios importantes. Se prohíben las estafas, los enlaces engañosos, los planes falsos, solicitar dinero, manipular regalos e intentar obtener contraseñas o códigos de verificación."
                ]
            ),
            Section(
                title: "3. Planes y seguridad en persona",
                paragraphs: [
                    "Crea y únete solo a planes legales en lugares públicos adecuados. Quienes organizan deben administrar el cupo con justicia, comunicar cambios importantes y no presentar una dirección privada como lugar de encuentro público.",
                    "Antes de reunirte, confirma el lugar y la hora en la app. Organiza tu transporte, avisa a alguien de confianza, protege tu información sensible y retírate si te sientes incómodo.",
                    "Respeta al personal del lugar, las indicaciones de quien organiza, las alergias y los límites personales. No se permiten armas, sustancias controladas, violencia, retos peligrosos ni actividades ilegales. Mo6ki no es un servicio de emergencia; contacta a los servicios locales si alguien está en peligro inmediato."
                ]
            ),
            Section(
                title: "4. Contenido y comunicación",
                paragraphs: [
                    "No publiques ni envíes discursos de odio, explotación sexual, contenido íntimo sin consentimiento, violencia gráfica, instrucciones para delitos graves, contenido que fomente autolesiones ni material que sexualice o explote a menores.",
                    "No envíes spam, no contactes repetidamente a quien te pidió detenerte, no anuncies sin permiso, no difundas software malicioso, no manipules la interacción ni uses herramientas automatizadas para extraer datos de miembros o contenido.",
                    "Comparte solo contenido que tengas derecho a usar. No publiques fotos, mensajes privados, ubicación ni información personal de otra persona sin permiso."
                ]
            ),
            Section(
                title: "5. Privacidad y límites personales",
                paragraphs: [
                    "Protege la dirección de tu casa, información financiera, documentos de identidad, contraseñas y códigos de verificación. Ten cuidado al mover conversaciones fuera de Mo6ki o abrir enlaces de personas que no conoces.",
                    "Nunca recopiles, expongas, amenaces con exponer ni uses indebidamente información privada de otra persona. Debes respetar los bloqueos y no eludirlos mediante otra cuenta o persona."
                ]
            ),
            Section(
                title: "6. Monedas, regalos y dinero",
                paragraphs: [
                    "Las monedas y los regalos virtuales son funciones opcionales. Un regalo nunca crea una deuda, obligación romántica, derecho a recibir atención ni derecho a conocer a alguien.",
                    "No cambies artículos virtuales por dinero, no los uses para apostar, no presiones a otros miembros para comprarlos ni prometas dinero, servicios o beneficios a cambio de regalos."
                ]
            ),
            Section(
                title: "7. Denuncias y bloqueos",
                paragraphs: [
                    "Usa Denunciar cuando un perfil, plan, publicación, mensaje o interacción real pueda infringir estas normas. Incluye la categoría pertinente y detalles suficientes para una revisión justa. Aceptamos denuncias de buena fe; las denuncias deliberadamente falsas, por represalia o coordinadas también pueden infringir estas normas.",
                    "Usa Bloquear para detener contactos no deseados. No se informa a la persona denunciada quién presentó la denuncia, aunque Mo6ki puede compartir información limitada cuando la ley lo exija o sea necesario para un proceso de seguridad justo."
                ]
            ),
            Section(
                title: "8. Revisión, medidas y apelaciones",
                paragraphs: [
                    "Mo6ki puede revisar denuncias, contenido relacionado, historial de la cuenta y registros de seguridad pertinentes. Consideramos la gravedad, el contexto, las pruebas creíbles, la conducta reiterada y el riesgo para los miembros.",
                    "Según la situación, podemos emitir una advertencia, eliminar contenido, cancelar un plan, limitar el descubrimiento o los mensajes, restringir funciones, suspender una cuenta o eliminarla permanentemente. Un daño grave o urgente puede requerir medidas inmediatas.",
                    "Si crees que una medida sobre tu cuenta fue incorrecta, presenta una apelación en Seguridad y ayuda con los detalles de la decisión y el contexto relevante. Las apelaciones se revisan por separado cuando es posible, pero presentarla no garantiza que la medida cambie."
                ]
            ),
            Section(
                title: "9. Preguntas y actualizaciones",
                paragraphs: [
                    "Estas normas complementan los Términos de uso y la Política de privacidad. Podemos actualizarlas cuando cambien Mo6ki, los riesgos de la comunidad o los requisitos legales. Los cambios importantes se comunicarán mediante la app u otro canal apropiado.",
                    "Para preguntas de seguridad no urgentes, abre Perfil → Seguridad y ayuda. Si existe un peligro inmediato, contacta primero a los servicios de emergencia locales."
                ]
            )
        ]
    )
}

final class SettingsDocumentViewController: BaseViewController<SettingsDocumentViewModel> {
    private var content: SettingsDocumentViewModel.Content {
        viewModel.transform(input: SettingsDocumentViewModel.Input()).content
    }

    override func configureAppearance() {
        view.backgroundColor = AppTheme.background
        navigationItem.title = content.title
    }

    override func buildViewHierarchy() {
        let content = self.content
        let scrollView = UIScrollView()
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 0
        let documentIcon = UIImageView(
            image: UIImage(named: "plan_help")?.withRenderingMode(.alwaysOriginal)
        )
        documentIcon.contentMode = .scaleAspectFit
        documentIcon.snp.makeConstraints { $0.width.height.equalTo(44) }
        let eyebrow = label(content.eyebrow, size: 12, weight: .bold, color: AppTheme.accent)
        let title = label(content.title, size: 36, weight: .bold, color: .white)
        let introduction = label(
            content.introduction,
            size: 17,
            weight: .regular,
            color: AppTheme.secondaryText
        )
        introduction.setLineSpacing(8)
        view.addSubview(scrollView)
        scrollView.addSubview(stack)
        stack.addArrangedSubview(documentIcon)
        documentIcon.snp.makeConstraints { $0.width.equalTo(44) }
        stack.setCustomSpacing(24, after: documentIcon)
        stack.addArrangedSubview(eyebrow)
        stack.setCustomSpacing(10, after: eyebrow)
        stack.addArrangedSubview(title)
        stack.setCustomSpacing(20, after: title)
        stack.addArrangedSubview(introduction)

        if !content.summary.isEmpty {
            stack.setCustomSpacing(28, after: introduction)
            stack.addArrangedSubview(makeSummaryView(items: content.summary))
        }

        content.sections.forEach { section in
            if let lastView = stack.arrangedSubviews.last {
                stack.setCustomSpacing(34, after: lastView)
            }
            stack.addArrangedSubview(makeSectionView(section))
        }

        scrollView.snp.makeConstraints { $0.edges.equalTo(view.safeAreaLayoutGuide) }
        stack.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide).inset(
                UIEdgeInsets(top: 34, left: 24, bottom: 30, right: 24)
            )
            make.width.equalTo(scrollView.frameLayoutGuide).inset(24)
        }
    }
    override func makeConstraints() {}

    private func makeSummaryView(items: [String]) -> UIView {
        let container = UIView()
        container.backgroundColor = AppTheme.fieldBackground
        container.layer.cornerRadius = 20

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 14
        container.addSubview(stack)
        stack.addArrangedSubview(label("En resumen", size: 20, weight: .bold, color: .white))
        items.forEach { item in
            let row = UIStackView()
            row.axis = .horizontal
            row.alignment = .top
            row.distribution = .fill
            row.spacing = 12
            let check = label("✓", size: 16, weight: .bold, color: AppTheme.accent)
            check.textAlignment = .center
            check.setContentHuggingPriority(.required, for: .horizontal)
            check.setContentCompressionResistancePriority(.required, for: .horizontal)
            check.snp.makeConstraints { $0.width.equalTo(20) }
            let text = label(item, size: 15, weight: .regular, color: AppTheme.secondaryText)
            text.setContentHuggingPriority(.defaultLow, for: .horizontal)
            text.setLineSpacing(4)
            row.addArrangedSubview(check)
            row.addArrangedSubview(text)
            stack.addArrangedSubview(row)
        }
        stack.snp.makeConstraints { $0.edges.equalToSuperview().inset(20) }
        return container
    }

    private func makeSectionView(_ section: SettingsDocumentViewModel.Section) -> UIStackView {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 14
        stack.addArrangedSubview(label(section.title, size: 24, weight: .bold, color: .white))
        section.paragraphs.forEach { paragraph in
            let body = label(paragraph, size: 16, weight: .regular, color: AppTheme.secondaryText)
            body.setLineSpacing(7)
            stack.addArrangedSubview(body)
        }
        return stack
    }

    private func label(
        _ text: String, size: CGFloat, weight: UIFont.Weight, color: UIColor
    ) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = color
        label.font = AppTheme.roundedFont(size: size, weight: weight)
        label.numberOfLines = 0
        return label
    }
}

final class AboutMo6kiViewModel {}

final class AboutMo6kiViewController: BaseViewController<AboutMo6kiViewModel> {
    override func configureAppearance() {
        view.backgroundColor = AppTheme.background
        navigationItem.title = "Acerca de Mo6ki"
    }

    override func buildViewHierarchy() {
        let scrollView = UIScrollView()
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 0
        view.addSubview(scrollView)
        scrollView.addSubview(stack)
        let title = label("Explora\nMo6ki.", size: 38, weight: .bold, color: .white)
        let intro = label(
            "Mo6ki ayuda a las personas a conocerse alrededor de una mesa, mantenerse en contacto y crear amistades reales.",
            size: 17, weight: .regular, color: AppTheme.secondaryText
        )
        intro.setLineSpacing(8)
        stack.addArrangedSubview(title)
        stack.setCustomSpacing(24, after: title)
        stack.addArrangedSubview(intro)
        stack.setCustomSpacing(26, after: intro)
        let rows: [(String, String, String)] = [
            ("plan_detail_table", "Planes de cena", "Descubre, únete y administra una mesa"),
            ("friend_profile_invite", "Amistades", "Mantente en contacto con tus compañeros de mesa"),
            ("friend_profile_message", "Mensajes", "Chatea en privado con amistades aceptadas"),
            ("friend_profile_gift", "Regalos virtuales", "Envía un detalle especial a una amistad")
        ]
        rows.enumerated().forEach { index, row in
            stack.addArrangedSubview(AboutFeatureRow(
                assetName: row.0, title: row.1, subtitle: row.2
            ))
            if index < rows.count - 1 { stack.addArrangedSubview(SettingsViewController.makeDivider()) }
        }
        stack.setCustomSpacing(28, after: stack.arrangedSubviews.last!)
        stack.addArrangedSubview(label("La seguridad es primero", size: 19, weight: .bold, color: .white))
        stack.setCustomSpacing(18, after: stack.arrangedSubviews.last!)
        let footer = label(
            "Reúnete en público, respeta los límites y usa las herramientas de denuncia o bloqueo cuando algo no se sienta bien.",
            size: 16, weight: .regular, color: AppTheme.secondaryText
        )
        footer.setLineSpacing(8)
        stack.addArrangedSubview(footer)
        scrollView.snp.makeConstraints { $0.edges.equalTo(view.safeAreaLayoutGuide) }
        stack.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide).inset(
                UIEdgeInsets(top: 34, left: 24, bottom: 30, right: 24)
            )
            make.width.equalTo(scrollView.frameLayoutGuide).inset(24)
        }
    }
    override func makeConstraints() {}

    private func label(
        _ text: String, size: CGFloat, weight: UIFont.Weight, color: UIColor
    ) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = color
        label.font = AppTheme.roundedFont(size: size, weight: weight)
        label.numberOfLines = 0
        return label
    }
}

private final class AboutFeatureRow: UIView {
    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()

    init(assetName: String, title: String, subtitle: String) {
        super.init(frame: .zero)
        iconView.image = UIImage(named: assetName)?.withRenderingMode(.alwaysOriginal)
        iconView.contentMode = .scaleAspectFit
        titleLabel.text = title
        titleLabel.textColor = .white
        titleLabel.font = AppTheme.roundedFont(size: 18, weight: .regular)
        titleLabel.numberOfLines = 0
        subtitleLabel.text = subtitle
        subtitleLabel.textColor = AppTheme.secondaryText
        subtitleLabel.font = AppTheme.roundedFont(size: 14, weight: .regular)
        subtitleLabel.numberOfLines = 0
        buildHierarchy()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Storyboard initialization is not supported") }

    private func buildHierarchy() {
        let labels = UIStackView(arrangedSubviews: [titleLabel, subtitleLabel])
        labels.axis = .vertical
        labels.spacing = 4

        let contentStack = UIStackView(arrangedSubviews: [iconView, labels])
        contentStack.axis = .horizontal
        contentStack.alignment = .center
        contentStack.spacing = 16
        contentStack.isLayoutMarginsRelativeArrangement = true
        contentStack.layoutMargins = UIEdgeInsets(top: 18, left: 2, bottom: 18, right: 5)

        addSubview(contentStack)
        iconView.snp.makeConstraints { $0.width.height.equalTo(28) }
        contentStack.snp.makeConstraints { $0.edges.equalToSuperview() }
    }
}
