import SwiftUI
import RegistrationKit

// Placeholder: replaced in a later task.
struct RegistrationView: View {
    @EnvironmentObject var store: RegistrationStore
    var onFinished: () -> Void = {}

    var body: some View {
        VStack(spacing: 16) {
            Text("Registration")
            Button("スキップ") {
                store.skip()
                onFinished()
            }
        }
    }
}
