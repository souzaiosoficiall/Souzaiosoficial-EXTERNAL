import SwiftUI

struct FakeVoiceMemosView: View {
    var onUnlock: () -> Void

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer()

                // Icon
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color(white: 0.12))
                        .frame(width: 80, height: 80)

                    Image(systemName: "waveform")
                        .font(.system(size: 36, weight: .medium))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [.red, .blue],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                }
                .padding(.bottom, 28)

                Text("Kaydediciye Hoş Geldiniz")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.bottom, 8)

                Text("Daha Fazla Bilgi'ye dokunarak\nverilerinizin nasıl kullanıldığını görebilir\nveya Kaydedici uygulamasını\nkullanmaya başlayabilirsiniz.")
                    .font(.system(size: 16))
                    .foregroundStyle(.white.opacity(0.6))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                    .padding(.bottom, 20)

                Button {
                    onUnlock()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "info.circle.fill")
                            .font(.system(size: 16))
                        Text("Daha Fazla Bilgi...")
                            .font(.system(size: 16, weight: .medium))
                    }
                    .foregroundStyle(.blue)
                }
                .padding(.bottom, 40)

                Spacer()

                VStack(spacing: 12) {
                    Button {
                        // Does nothing
                    } label: {
                        Text("Kabul Et ve Devam Et")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(Color.blue, in: Capsule())
                    }

                    Button {
                        // Does nothing
                    } label: {
                        Text("Kaydediciyi Kapat")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(Color(white: 0.15), in: Capsule())
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
            }
        }
        .preferredColorScheme(.dark)
    }
}
