import SwiftUI

struct LoadingView: View {
    var body: some View {
        ZStack {
            DS.Color.bg.opacity(0.86)
                .ignoresSafeArea()
            BrandedLoadingView()
        }
    }
}

#Preview {
    LoadingView()
}
