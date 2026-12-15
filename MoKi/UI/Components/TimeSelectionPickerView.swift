import UIKit
import SnapKit
import RxCocoa
import RxSwift

final class TimeSelectionPickerView: UIView {
    private let picker: UIDatePicker = {
        let picker = UIDatePicker()
        picker.datePickerMode = .time
        picker.preferredDatePickerStyle = .wheels
        picker.minuteInterval = 15
        picker.overrideUserInterfaceStyle = .dark
        picker.tintColor = .white
        picker.accessibilityLabel = "Hora de inicio"
        return picker
    }()

    var timeChanged: Observable<Date> { picker.rx.date.asObservable() }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = AppTheme.fieldBackground
        layer.cornerRadius = 20
        addSubview(picker)
        picker.snp.makeConstraints { make in
            make.edges.equalToSuperview().inset(12)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Storyboard initialization is not supported")
    }

    func update(time: Date) {
        picker.setDate(time, animated: false)
    }
}
