import SwiftUI
import CoreLocation

struct FakeCompassView: View {

    var onUnlock: () -> Void

    @StateObject private var compass = FakeCompassManager()
    @Environment(\.scenePhase) private var scenePhase

    @State private var hasUnlocked = false
    @State private var unlockTask: Task<Void, Never>?

    var body: some View {

        GeometryReader { geo in

            let width = geo.size.width
            let height = geo.size.height
            let scale = min(width / 591, height / 1280)

            ZStack {

                Color.black

                // Bússola principal
                CompassDial(
                    heading: compass.heading ?? 0,
                    scale: scale
                )
                .frame(
                    width: 550 * scale,
                    height: 550 * scale
                )
                .position(
                    x: width / 2,
                    y: height * 0.395
                )

                // Graus inferiores — sempre fixos
                Text(compass.headingText)
                    .font(
                        .system(
                            size: 100 * scale,
                            weight: .ultraLight
                        )
                    )
                    .foregroundStyle(.white)
                    .monospacedDigit()
                    .position(
                        x: width / 2,
                        y: height * 0.785
                    )
            }
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)

        .onAppear {
            compass.start()
        }

        .onDisappear {
            cancelUnlock()
            compass.stop()
        }

        .onChange(of: compass.displayHeading) { value in
            checkUnlock(value)
        }

        .onChange(of: scenePhase) { phase in
            if phase == .active {
                compass.start()
            } else {
                cancelUnlock()
                compass.stop()
            }
        }
    }

    // MARK: - Desbloqueio

    private func checkUnlock(_ heading: Int?) {

        guard !hasUnlocked else { return }

        guard heading == 70, scenePhase == .active else {
            cancelUnlock()
            return
        }

        guard unlockTask == nil else { return }

        unlockTask = Task { @MainActor in

            do {
                try await Task.sleep(
                    nanoseconds: 4_000_000_000
                )
            } catch {
                return
            }

            guard !Task.isCancelled,
                  compass.displayHeading == 70,
                  scenePhase == .active,
                  !hasUnlocked else {
                return
            }

            hasUnlocked = true
            unlockTask = nil

            compass.stop()
            onUnlock()
        }
    }

    private func cancelUnlock() {
        unlockTask?.cancel()
        unlockTask = nil
    }
}

// MARK: - Interface da bússola

private struct CompassDial: View {

    let heading: Double
    let scale: CGFloat

    private var side: CGFloat {
        550 * scale
    }

    private var center: CGPoint {
        CGPoint(x: side / 2, y: side / 2)
    }

    private func point(
        angle: Double,
        radius: CGFloat
    ) -> CGPoint {

        let radians = angle * .pi / 180

        return CGPoint(
            x: center.x + CGFloat(sin(radians)) * radius * scale,
            y: center.y - CGFloat(cos(radians)) * radius * scale
        )
    }

    var body: some View {

        ZStack {

            Canvas { context, size in

                // Círculo central
                let centerRadius = 66 * scale

                let centerRect = CGRect(
                    x: center.x - centerRadius,
                    y: center.y - centerRadius,
                    width: centerRadius * 2,
                    height: centerRadius * 2
                )

                context.fill(
                    Path(ellipseIn: centerRect),
                    with: .color(.white.opacity(0.11))
                )

                // Marcações externas
                for degree in stride(
                    from: 0,
                    to: 360,
                    by: 2
                ) {

                    let angle = Double(degree) - heading
                    let major = degree % 10 == 0

                    var tick = Path()

                    tick.move(
                        to: point(
                            angle: angle,
                            radius: major ? 169 : 175
                        )
                    )

                    tick.addLine(
                        to: point(
                            angle: angle,
                            radius: 199
                        )
                    )

                    context.stroke(
                        tick,
                        with: .color(
                            .white.opacity(major ? 1 : 0.9)
                        ),
                        lineWidth: (major ? 2.0 : 1.1) * scale
                    )
                }

                // Cruz central fixa
                var cross = Path()

                cross.move(
                    to: CGPoint(
                        x: center.x - 111 * scale,
                        y: center.y
                    )
                )

                cross.addLine(
                    to: CGPoint(
                        x: center.x + 111 * scale,
                        y: center.y
                    )
                )

                cross.move(
                    to: CGPoint(
                        x: center.x,
                        y: center.y - 111 * scale
                    )
                )

                cross.addLine(
                    to: CGPoint(
                        x: center.x,
                        y: center.y + 111 * scale
                    )
                )

                context.stroke(
                    cross,
                    with: .color(.white.opacity(0.45)),
                    lineWidth: 1 * scale
                )

                // Indicador vermelho do norte
                let northAngle = -heading

                var north = Path()

                north.move(
                    to: point(
                        angle: northAngle,
                        radius: 226
                    )
                )

                north.addLine(
                    to: point(
                        angle: northAngle - 2.8,
                        radius: 208
                    )
                )

                north.addLine(
                    to: point(
                        angle: northAngle + 2.8,
                        radius: 208
                    )
                )

                north.closeSubpath()

                context.fill(
                    north,
                    with: .color(.red)
                )

                // Indicador branco superior fixo
                var indicator = Path()

                indicator.move(
                    to: point(
                        angle: 0,
                        radius: 262
                    )
                )

                indicator.addLine(
                    to: point(
                        angle: 0,
                        radius: 172
                    )
                )

                context.stroke(
                    indicator,
                    with: .color(.white),
                    lineWidth: 5 * scale
                )
            }

            // Números externos, sem rotação do texto
            ForEach(0..<12, id: \.self) { index in

                let degree = index * 30

                Text("\(degree)")
                    .font(
                        .system(
                            size: 23 * scale,
                            weight: .regular
                        )
                    )
                    .foregroundStyle(.white)
                    .position(
                        point(
                            angle: Double(degree) - heading,
                            radius: 246
                        )
                    )
            }

            // Pontos cardeais
            ForEach(0..<4, id: \.self) { index in

                let letters = ["K", "D", "G", "B"]

                Text(letters[index])
                    .font(
                        .system(
                            size: 36 * scale,
                            weight: .regular
                        )
                    )
                    .foregroundStyle(.white)
                    .position(
                        point(
                            angle: Double(index * 90) - heading,
                            radius: 134
                        )
                    )
            }
        }
        .frame(width: side, height: side)
    }
}

// MARK: - Sensor real do iPhone

private final class FakeCompassManager:
    NSObject,
    ObservableObject,
    CLLocationManagerDelegate {

    @Published private(set) var heading: Double?

    private let manager = CLLocationManager()

    var displayHeading: Int? {

        guard let heading = heading else {
            return nil
        }

        return Int(heading.rounded()) % 360
    }

    var cardinal: String {

        guard let heading = heading else {
            return ""
        }

        let directions = [
            "K", "KD", "D", "GD",
            "G", "GB", "B", "KB"
        ]

        let index = Int(
            (heading + 22.5) / 45
        ) % 8

        return directions[index]
    }

    var headingText: String {

        guard let value = displayHeading else {
            return "—°"
        }

        return "\(value)° \(cardinal)"
    }

    func start() {

        guard CLLocationManager.headingAvailable() else {
            return
        }

        manager.delegate = self
        manager.headingOrientation = .portrait
        manager.headingFilter = kCLHeadingFilterNone
        manager.startUpdatingHeading()
    }

    func stop() {
        manager.stopUpdatingHeading()
        heading = nil
    }

    func locationManager(
        _ manager: CLLocationManager,
        didUpdateHeading newHeading: CLHeading
    ) {

        guard newHeading.headingAccuracy >= 0,
              newHeading.magneticHeading >= 0 else {
            heading = nil
            return
        }

        heading = newHeading.magneticHeading
    }
}
