import WidgetKit
import SwiftUI

@main
struct RiverWidgetBundle: WidgetBundle {
    var body: some Widget {
        FocusLiveActivity()
        CaptureWidget()
    }
}
