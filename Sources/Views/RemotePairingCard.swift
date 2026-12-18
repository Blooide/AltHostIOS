import SwiftUI

struct RemotePairingCard: View {
    @Environment(RemotePairingManager.self) private var manager

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.spacing16) {
            HStack {
                Label("iOS Remote Pairing", systemImage: "iphone.and.arrow.right.inward")
                    .font(Theme.headline).foregroundStyle(Theme.primaryText)
                Spacer()
                if manager.isActive {
                    Text("ACTIVE").font(Theme.caption.weight(.bold)).foregroundStyle(Theme.brand)
                }
            }
            switch manager.state {
            case .idle:
                Text("Pair this iPad from Settings → Privacy & Security → Developer Mode.")
                    .font(Theme.body).foregroundStyle(Theme.secondaryText)
                Button { manager.start() } label: {
                    Label("Pair Device", systemImage: "link")
                }.buttonStyle(PrimaryActionButtonStyle(tint: Theme.brand))
            case .preparing:
                ProgressView("Preparing secure pairing host…").font(Theme.body).tint(Theme.brand)
                Button("Cancel", role: .cancel) { manager.cancel() }
            case .advertising:
                Label("Visible in Developer Mode settings", systemImage: "dot.radiowaves.left.and.right")
                    .font(Theme.body).foregroundStyle(Theme.brand)
                Text("Open Settings → Privacy & Security → Developer Mode, then select Pair with this iPad.")
                    .font(Theme.body).foregroundStyle(Theme.secondaryText)
                Button("Cancel pairing", role: .cancel) { manager.cancel() }
            case .showingCode:
                Text("Enter this code in Apple's pairing prompt").font(Theme.body).foregroundStyle(Theme.secondaryText)
                Text(manager.pin ?? "------")
                    .font(.system(size: 34, weight: .bold, design: .monospaced))
                    .tracking(7).foregroundStyle(Theme.primaryText)
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
                Button("Cancel pairing", role: .cancel) { manager.cancel() }
            case .paired(let name, let model, let udid):
                Label("Paired successfully", systemImage: "checkmark.circle.fill")
                    .font(Theme.body.weight(.semibold)).foregroundStyle(Theme.brand)
                Text("\(name) · \(model)").font(Theme.body).foregroundStyle(Theme.primaryText)
                Text(udid).font(.system(.caption, design: .monospaced)).foregroundStyle(Theme.secondaryText)
                Button("Pair another device") { manager.resetStatus() }
            case .failed(let message):
                Label("Pairing failed", systemImage: "exclamationmark.triangle.fill")
                    .font(Theme.body.weight(.semibold)).foregroundStyle(Theme.warning)
                Text(message).font(Theme.caption).foregroundStyle(Theme.secondaryText)
                Button("Try again") { manager.resetStatus(); manager.start() }
            }
        }.cardStyle()
    }
}
