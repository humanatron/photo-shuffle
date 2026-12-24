import StoreKit
import SwiftUI

/// "Buy me a coffee": optional tips through Apple in-app purchase. No pop-ups; it lives in Settings > Help.
enum TipJar {
    /// Off for 1.0 (launching free). Turn on once the tips exist in App Store Connect.
    static let enabled = false

    /// Created in App Store Connect as consumable in-app purchases.
    static let productIDs = [
        "com.humanatron.photoshuffle.tip.small",
        "com.humanatron.photoshuffle.tip.medium",
        "com.humanatron.photoshuffle.tip.large",
    ]

    static func name(for id: String) -> (title: String, symbol: String) {
        switch id {
        case productIDs[0]: return ("Coffee", "cup.and.saucer.fill")
        case productIDs[1]: return ("Big coffee", "mug.fill")
        default: return ("Coffee and a treat", "birthday.cake.fill")
        }
    }

    /// Finishes any tip that went through while the app was closed.
    static func listenForTransactions() {
        Task.detached {
            for await update in Transaction.updates {
                if case .verified(let transaction) = update { await transaction.finish() }
            }
        }
    }
}

struct TipJarSection: View {
    @State private var products: [Product] = []
    @State private var loaded = false
    @State private var buying: String?
    @State private var thanks = false

    var body: some View {
        Section {
            if products.isEmpty {
                Text(loaded ? "Tips aren't available yet." : "Loading…")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(products, id: \.id) { product in
                    let info = TipJar.name(for: product.id)
                    Button {
                        Task { await buy(product) }
                    } label: {
                        HStack {
                            Label(info.title, systemImage: info.symbol)
                                .foregroundStyle(.primary)
                            Spacer()
                            if buying == product.id {
                                ProgressView()
                            } else {
                                Text(product.displayPrice)
                                    .bold()
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 5)
                                    .background(.tint.opacity(0.15), in: Capsule())
                            }
                        }
                    }
                    .disabled(buying != nil)
                }
            }
        } header: {
            Text("Buy me a coffee")
        } footer: {
            Text("Photo Shuffle is free, with no ads. If it's useful to you, a tip helps keep it going. Tips don't unlock anything.")
        }
        .task {
            products = ((try? await Product.products(for: TipJar.productIDs)) ?? []).sorted { $0.price < $1.price }
            loaded = true
        }
        .alert("Thank you!", isPresented: $thanks) {
            Button("You're welcome") {}
        } message: {
            Text("Your tip means a lot. Enjoy your photos.")
        }
    }

    private func buy(_ product: Product) async {
        buying = product.id
        defer { buying = nil }
        guard let result = try? await product.purchase() else { return }
        if case .success(let verification) = result, case .verified(let transaction) = verification {
            await transaction.finish()
            thanks = true
        }
    }
}
