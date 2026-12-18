import SwiftUI
import WidgetKit

@main
struct PhotoShuffleWidgetBundle: WidgetBundle {
    var body: some Widget {
        ShuffleWidget()
        TestAlbumWidget()
    }
}
