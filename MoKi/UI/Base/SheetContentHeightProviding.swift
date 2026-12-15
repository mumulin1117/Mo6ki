import UIKit

protocol SheetContentHeightProviding: AnyObject {
    func preferredSheetHeight(fittingWidth width: CGFloat) -> CGFloat
}

extension SheetContentHeightProviding where Self: UIViewController {
    func preferredSheetHeight(fittingWidth width: CGFloat) -> CGFloat {
        loadViewIfNeeded()
        view.bounds.size.width = width
        view.setNeedsLayout()
        view.layoutIfNeeded()
        return ceil(view.systemLayoutSizeFitting(
            CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height)
    }
}
