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
                    // Degree marks
                    ForEach(0..<72, id: \.self) { i in
                        Rectangle()
                            .fill(Color.white.opacity(i % 6 == 0 ? 0.9 : 0.35))
                            .frame(width: 1, height: i % 6 == 0 ? 16 : 8)
                            .offset(y: -130)
                            .rotationEffect(.degrees(Double(i) * 5))
                    }

                    // Degree numbers
                    ForEach([0, 30, 60, 90, 120, 150, 180, 210, 240, 270, 300, 330], id: \.self) { deg in
                        Text("\(deg)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.7))
                            .offset(y: -155)
                            .rotationEffect(.degrees(Double(deg)))
                            .rotationEffect(.degrees(-Double(deg)))
                    }

                    // Cardinal letters (Turkish style)
                    Group {
                        Text("K").offset(y: -95)
                        Text("D").offset(x: 95)
                        Text("G").offset(y: 95)
                        Text("B").offset(x: -95)
                    }
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(.white)

                    // Center circle
                    Circle()
                        .fill(Color.white.opacity(0.12))
                        .frame(width: 70, height: 70)
                    Rectangle().fill(Color.white.opacity(0.4)).frame(width: 1, height: 50)
                    Rectangle().fill(Color.white.opacity(0.4)).frame(width: 50, height: 1)

                    // Red triangle (fixed)
                    Triangle()
                        .fill(Color.red)
                        .frame(width: 12, height: 16)
                        .offset(y: -125)
                }
                .rotationEffect(.degrees(-compass.heading))
                .padding(.bottom, 50)

                // Large heading
                Text("\(Int(compass.heading))° \(compass.cardinal)")
                    .font(.system(size: 56, weight: .thin))
                    .foregroundStyle(.white)

                Spacer()
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { compass.start() }
        .onChange(of: compass.heading) { newHeading in
            if !hasUnlocked && newHeading >= 68 && newHeading <= 72 {
                hasUnlocked = true
                onUnlock()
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
