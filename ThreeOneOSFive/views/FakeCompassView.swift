import SwiftUI
import CoreLocation

struct FakeCompassView: View {
    var onUnlock: () -> Void

    @StateObject private var compass = CompassManager()
    @State private var hasUnlocked = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()

                ZStack {
                    // Outer ring with ticks
                    ForEach(0..<72, id: \.self) { i in
                        Rectangle()
                            .fill(Color.white.opacity(i % 6 == 0 ? 0.8 : 0.25))
                            .frame(width: 1, height: i % 6 == 0 ? 14 : 6)
                            .offset(y: -140)
                            .rotationEffect(.degrees(Double(i) * 5))
                    }

                    // Degree numbers (fixed position, counter-rotated)
                    ForEach([0, 30, 60, 90, 120, 150, 180, 210, 240, 270, 300, 330], id: \.self) { deg in
                        Text("\(deg)")
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(.white.opacity(0.6))
                            .offset(y: -165)
                            .rotationEffect(.degrees(Double(deg)))
                            .rotationEffect(.degrees(-compass.heading))
                            .rotationEffect(.degrees(-Double(deg)))
                    }

                    // Cardinal letters
                    Group {
                        Text("K").offset(y: -100)
                        Text("D").offset(x: 100)
                        Text("G").offset(y: 100)
                        Text("B").offset(x: -100)
                    }
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.white)

                    // Center
                    Circle()
                        .fill(Color.white.opacity(0.1))
                        .frame(width: 64, height: 64)
                    Rectangle().fill(Color.white.opacity(0.35)).frame(width: 1, height: 44)
                    Rectangle().fill(Color.white.opacity(0.35)).frame(width: 44, height: 1)

                    // Red needle (fixed at top)
                    Triangle()
                        .fill(Color.red)
                        .frame(width: 10, height: 14)
                        .offset(y: -132)
                }
                .frame(width: 320, height: 320)
                .rotationEffect(.degrees(-compass.heading))
                .padding(.bottom, 40)

                // Heading text (fixed, not rotating)
                Text("\(Int(compass.heading))° \(compass.cardinal)")
                    .font(.system(size: 52, weight: .thin))
                    .foregroundStyle(.white)
                    .rotationEffect(.degrees(compass.heading))

                Spacer()
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { compass.start() }
        .onChange(of: compass.heading) { newHeading in
            if !hasUnlocked && newHeading >= 68 && newHeading <= 72 {
                hasUnlocked = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                    onUnlock()
                }
            }
        }
    }
}

struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

class CompassManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var heading: Double = 0

    private let manager = CLLocationManager()

    var cardinal: String {
        let dirs = ["K", "KD", "D", "GD", "G", "GB", "B", "KB"]
        let idx = Int((heading + 22.5) / 45) % 8
        return dirs[idx]
    }

    func start() {
        manager.delegate = self
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingHeading()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        heading = newHeading.magneticHeading
    }
}
