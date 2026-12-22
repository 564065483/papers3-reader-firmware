import SwiftUI
import SwiftData

/// 相册：所有日记里的照片和手写，按时间倒序。
struct GalleryView: View {
    var open: (DiaryEntry) -> Void

    @Query(sort: \Attachment.createdAt, order: .reverse) private var attachments: [Attachment]
    @State private var showDrawings = true
    @State private var showPhotos = true

    private var items: [Attachment] {
        attachments.filter { a in
            a.isAlive && a.entry != nil && ((a.kind == .photo && showPhotos) || (a.kind == .drawing && showDrawings))
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    toggle("photo.fill", color: Theme.sky, isOn: $showPhotos, label: "照片")
                    toggle("scribble.variable", color: Theme.mint, isOn: $showDrawings, label: "手写")
                    Spacer()
                    BearMascot(size: 64, animated: false)
                }
                .padding(.top, 8)

                if items.isEmpty {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.system(size: 54, weight: .bold))
                        .foregroundStyle(Theme.cocoaSoft.opacity(0.6))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 80)
                } else {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                        ForEach(items) { a in
                            Button {
                                if let e = a.entry { open(e) }
                            } label: {
                                ThumbImage(name: a.thumbName.isEmpty ? a.fileName : a.thumbName, corner: 16)
                                    .aspectRatio(1, contentMode: .fit)
                                    .overlay(alignment: .bottomTrailing) {
                                        if a.kind == .drawing {
                                            Image(systemName: "scribble")
                                                .font(.system(size: 11, weight: .heavy))
                                                .padding(5)
                                                .background(Circle().fill(Theme.mint))
                                                .padding(5)
                                        }
                                    }
                            }
                            .buttonStyle(BouncyButtonStyle())
                            .accessibilityLabel(a.createdAt.monthDay)
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 120)
        }
        .background(Theme.cream.ignoresSafeArea())
    }

    private func toggle(_ symbol: String, color: Color, isOn: Binding<Bool>, label: String) -> some View {
        Button {
            withAnimation { isOn.wrappedValue.toggle() }
        } label: {
            RoundIcon(systemName: symbol, color: isOn.wrappedValue ? color : Theme.paper, size: 46)
                .opacity(isOn.wrappedValue ? 1 : 0.6)
        }
        .buttonStyle(BouncyButtonStyle())
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
    }
}
