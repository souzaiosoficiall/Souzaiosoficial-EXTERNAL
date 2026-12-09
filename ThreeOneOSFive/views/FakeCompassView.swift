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
                    // Compass ring
                    Circle()
                        .stroke(Color.white.opacity(0.3), lineWidth: 1)
                        .frame(width: 260, height: 260)

                    // Degree marks
                    ForEach(0..<36, id: \.self) { i in
                        Rectangle()
                            .fill(Color.white.opacity(i % 3 == 0 ? 0.8 : 0.3))
                            .frame(width: 1, height: i % 3 == 0 ? 14 : 8)
                            .offset(y: -122)
                            .rotationEffect(.degrees(Double(i) * 10))
                    }

                    // Cardinal letters
                    Group {
                        Text("N").offset(y: -90)
                        Text("L").offset(x: 90)
                        Text("S").offset(y: 90)
                        Text("O").offset(x: -90)
                    }
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.white)

                    // Center cross
                    Circle()
                        .fill(Color.white.opacity(0.15))
                        .frame(width: 60, height: 60)
                    Rectangle().fill(Color.white.opacity(0.5)).frame(width: 1, height: 40)
                    Rectangle().fill(Color.white.opacity(0.5)).frame(width: 40, height: 1)

                    // Red needle (fixed at top)
                    Triangle()
                        .fill(Color.red)
                        .frame(width: 10, height: 14)
                        .offset(y: -118)
                }
                .rotationEffect(.degrees(-compass.heading))
                .padding(.bottom, 40)

                // Heading display
                Text("\(Int(compass.heading))° \(compass.cardinal)")
                    .font(.system(size: 48, weight: .thin))
                    .foregroundStyle(.white)
                    .padding(.bottom, 8)

                Text(compass.coordinateText)
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.6))

                Text("Elevação: \(Int(compass.altitude)) m")
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.top, 4)

                Spacer()
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { compass.start() }
        .onChange(of: compass.heading) { newHeading in
            // Unlock when pointing to ~67° S (south is 180°, so 67° S ≈ 180 + 67 = 247°)
            // User said "67 S", so around 247°
            if !hasUnlocked && newHeading >= 240 && newHeading <= 254 {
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
    @Published var altitude: Double = 0
    @Published var coordinateText = "—"

    private let manager = CLLocationManager()

    var cardinal: String {
        let dirs = ["N", "NE", "L", "SE", "S", "SW", "O", "NW"]
        let idx = Int((heading + 22.5) / 45) % 8
        return dirs[idx]
    }

    func start() {
        manager.delegate = self
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingHeading()
        manager.startUpdatingLocation()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        heading = newHeading.magneticHeading
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        altitude = loc.altitude
        let lat = loc.coordinate.latitude
        let lon = loc.coordinate.longitude
        coordinateText = String(format: "%.0f° %.0f' %.0f\" %@",
                                abs(lat), abs(lat.truncatingRemainder(dividingBy: 1) * 60),
                                abs(lat.truncatingRemainder(dividingBy: 1) * 3600).truncatingRemainder(dividingBy: 60),
                                lat >= 0 ? "N" : "S") +
                         " " +
                         String(format: "%.0f° %.0f' %.0f\" %@",
                                abs(lon), abs(lon.truncatingRemainder(dividingBy: 1) * 60),
                                abs(lon.truncatingRemainder(dividingBy: 1) * 3600).truncatingRemainder(dividingBy: 60),
                                lon >= 0 ? "L" : "O")
    }
}
