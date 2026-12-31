#if os(iOS)
import SwiftUI
import WatchTonightKit

/// A remote for Alex's Samsung Frame: D-pad with OK (tap or swipe the pad), Back / Home / Art, playback and
/// volume. Talks to the TV directly over the home Wi-Fi (`SamsungTVRemote`).
struct TVRemoteScreen: View {
    @Environment(SamsungTVRemote.self) private var remote
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var showsSetup = false
    @State private var paused = false
    @State private var taps = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 28) {
                StatusLine(state: remote.state, tvName: remote.tvName) {
                    Task { await remote.connect() }
                }
                Spacer(minLength: 0)
                HStack(spacing: 18) {
                    RemoteKey(.back, systemImage: "arrow.uturn.backward", title: "Back")
                    RemoteKey(.home, systemImage: "house.fill", title: "Home")
                    RemoteKey(.power, systemImage: "photo.artframe", title: "Art Mode")
                }
                DirectionPad()
                HStack(spacing: 18) {
                    RemoteKey(.rewind, systemImage: "backward.fill", title: "Rewind")
                    RemoteKey(paused ? .play : .pause, systemImage: "playpause.fill", title: "Play or Pause") {
                        paused.toggle()
                    }
                    RemoteKey(.fastForward, systemImage: "forward.fill", title: "Fast Forward")
                }
                HStack(spacing: 18) {
                    RemoteKey(.volumeDown, systemImage: "speaker.minus.fill", title: "Volume Down")
                    RemoteKey(.mute, systemImage: "speaker.slash.fill", title: "Mute")
                    RemoteKey(.volumeUp, systemImage: "speaker.plus.fill", title: "Volume Up")
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
            .frame(maxWidth: 440)
            .frame(maxWidth: .infinity)
            .navigationTitle("Remote")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("TV Settings", systemImage: "gearshape") { showsSetup = true }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showsSetup) { TVSetupScreen() }
        }
        .task { await remote.connect() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { remote.disconnect() }
            if phase == .active { Task { await remote.connect() } }
        }
        .onDisappear { remote.disconnect() }
    }
}

/// Connection state above the remote, with Try Again after a failure.
private struct StatusLine: View {
    let state: SamsungTVRemote.State
    let tvName: String?
    let retry: () -> Void

    var body: some View {
        Group {
            switch state {
            case .idle, .connecting:
                Label("Connecting to the TV…", systemImage: "wifi")
            case .awaitingApproval:
                Label("Choose Allow on the TV to finish connecting.", systemImage: "tv.badge.wifi")
            case .connected:
                Label(tvName ?? "Connected", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            case .failed(let message):
                VStack(spacing: 8) {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Button("Try Again", action: retry)
                        .buttonStyle(.bordered)
                }
            }
        }
        .font(.subheadline)
        .multilineTextAlignment(.center)
        .frame(minHeight: 44)
        .padding(.top, 8)
    }
}

/// The ring of arrows around OK. The pad also reads swipes (one arrow per swipe) like a trackpad.
private struct DirectionPad: View {
    @Environment(SamsungTVRemote.self) private var remote
    @State private var feedback = 0

    var body: some View {
        ZStack {
            Circle()
                .fill(.quaternary)
                .gesture(swipe)
            VStack(spacing: 0) {
                arrow(.up, "chevron.up")
                HStack(spacing: 0) {
                    arrow(.left, "chevron.left")
                    RemoteKey(.enter, systemImage: nil, title: "OK", size: 96)
                    arrow(.right, "chevron.right")
                }
                arrow(.down, "chevron.down")
            }
        }
        .frame(width: 280, height: 280)
        .sensoryFeedback(.selection, trigger: feedback)
    }

    private func arrow(_ key: SamsungTVKey, _ image: String) -> some View {
        RemoteKey(key, systemImage: image, title: key.accessibilityName, size: 92, plain: true)
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 24).onEnded { value in
            let dx = value.translation.width, dy = value.translation.height
            let key: SamsungTVKey = abs(dx) > abs(dy) ? (dx > 0 ? .right : .left) : (dy > 0 ? .down : .up)
            feedback += 1
            Task { await remote.press(key) }
        }
    }
}

/// One remote button. Arrows, volume and seek repeat while held.
private struct RemoteKey: View {
    @Environment(SamsungTVRemote.self) private var remote
    let key: SamsungTVKey
    let systemImage: String?
    let title: String
    var size: CGFloat = 64
    var plain = false
    var onPress: (() -> Void)?

    @State private var repeater: Task<Void, Never>?
    @State private var isDown = false
    @State private var feedback = 0

    init(_ key: SamsungTVKey, systemImage: String?, title: String, size: CGFloat = 64, plain: Bool = false,
         onPress: (() -> Void)? = nil) {
        self.key = key
        self.systemImage = systemImage
        self.title = title
        self.size = size
        self.plain = plain
        self.onPress = onPress
    }

    var body: some View {
        ZStack {
            if !plain {
                Circle().fill(isDown ? AnyShapeStyle(.tint) : AnyShapeStyle(.thinMaterial))
            }
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: plain ? 26 : 22, weight: .semibold))
            } else {
                Text(title).font(.title3.weight(.bold))
            }
        }
        .foregroundStyle(isDown ? (plain ? AnyShapeStyle(.tint) : AnyShapeStyle(.white)) : AnyShapeStyle(.primary))
        .frame(width: size, height: size)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in if !isDown { down() } }
                .onEnded { _ in up() }
        )
        .sensoryFeedback(.impact(weight: .light), trigger: feedback)
        .accessibilityElement()
        .accessibilityLabel(Text(title))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { send() }
    }

    private func down() {
        isDown = true
        send()
        guard key.repeats else { return }
        repeater = Task {
            try? await Task.sleep(for: .milliseconds(450))
            while !Task.isCancelled {
                send()
                try? await Task.sleep(for: .milliseconds(160))
            }
        }
    }

    private func up() {
        isDown = false
        repeater?.cancel()
        repeater = nil
    }

    private func send() {
        feedback += 1
        onPress?()
        Task { await remote.press(key) }
    }
}

/// Which TV to talk to: the address (found automatically on the home network or typed), and Forget This TV.
struct TVSetupScreen: View {
    @Environment(SamsungTVRemote.self) private var remote
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var scanning = false
    @State private var found: [SamsungTVFinder.Found]?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("192.168.1.50", text: $address)
                        .keyboardType(.decimalPad)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onSubmit(save)
                } header: {
                    Text("TV Address")
                } footer: {
                    Text("The TV and this phone need to be on the same Wi-Fi. The first time, the TV asks you to allow Watch Tonight.")
                }
                Section {
                    Button {
                        Task { await scan() }
                    } label: {
                        HStack {
                            Label("Find TV on This Network", systemImage: "magnifyingglass")
                            Spacer()
                            if scanning { ProgressView() }
                        }
                    }
                    .disabled(scanning)
                    if let found {
                        if found.isEmpty {
                            Text("No Samsung TV answered on this network.").foregroundStyle(.secondary)
                        }
                        ForEach(found, id: \.self) { tv in
                            Button {
                                address = tv.host
                                save()
                            } label: {
                                LabeledContent(tv.name, value: tv.host)
                            }
                        }
                    }
                }
                Section {
                    Button("Forget This TV", role: .destructive) {
                        remote.forgetPairing()
                    }
                    .disabled(!remote.isPaired)
                } footer: {
                    Text("Watch Tonight connects again and the TV asks for permission once more.")
                }
            }
            .navigationTitle("TV")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        save()
                        dismiss()
                    }
                }
            }
            .onAppear { address = remote.host }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        let trimmed = address.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed != remote.host else { return }
        remote.host = trimmed
        Task { await remote.connect() }
    }

    private func scan() async {
        scanning = true
        found = await SamsungTVFinder.scan()
        scanning = false
    }
}

private extension SamsungTVKey {
    var accessibilityName: String {
        switch self {
        case .up: "Up"
        case .down: "Down"
        case .left: "Left"
        case .right: "Right"
        default: rawValue
        }
    }
}
#endif
