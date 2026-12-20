import SwiftUI
import PencilKit

/// 手写日记：手指或 Apple Pencil 都可以写，系统画笔盘提供多种笔和颜色。
struct DrawingView: View {
    var onSave: (PKDrawing, UIImage) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var drawing: PKDrawing
    @State private var controller = CanvasController()
    @State private var sheet: SheetStyle = .lines
    @State private var paper: Paper

    init(initial: PKDrawing = PKDrawing(), paper: Paper = .cream, onSave: @escaping (PKDrawing, UIImage) -> Void) {
        self.onSave = onSave
        _drawing = State(initialValue: initial)
        _paper = State(initialValue: paper)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                paper.color
                SheetPattern(style: sheet)
                CanvasView(drawing: $drawing, controller: controller)
            }
            .ignoresSafeArea(edges: .bottom)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("关闭")
                }
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 4) {
                        ForEach(SheetStyle.allCases) { s in
                            Button { sheet = s } label: {
                                Image(systemName: s.symbol)
                                    .font(.system(size: 14, weight: .bold))
                                    .frame(width: 32, height: 32)
                                    .background(Circle().fill(sheet == s ? Theme.butter : .clear))
                            }
                        }
                        Button {
                            let all = Paper.allCases
                            let i = all.firstIndex(of: paper) ?? 0
                            withAnimation { paper = all[(i + 1) % all.count] }
                        } label: {
                            Circle().fill(paper.color)
                                .overlay(Circle().stroke(Theme.cocoa, lineWidth: 1.5))
                                .frame(width: 24, height: 24)
                                .frame(width: 32, height: 32)
                        }
                        .accessibilityLabel("换纸张颜色")
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { controller.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                        .accessibilityLabel("撤销")
                    Button { controller.clear() } label: { Image(systemName: "trash") }
                        .accessibilityLabel("清空")
                    Button { save() } label: { Image(systemName: "checkmark.circle.fill").font(.system(size: 22)) }
                        .accessibilityLabel("完成")
                }
            }
            .toolbarBackground(Theme.paper, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
        }
        .tint(Theme.cocoa)
    }

    private func save() {
        guard !drawing.strokes.isEmpty else {
            dismiss()
            return
        }
        let rect = controller.canvas?.bounds ?? drawing.bounds
        let strokes = drawing.image(from: rect, scale: 2)
        let background = UIColor(paper.color)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        let image = UIGraphicsImageRenderer(size: rect.size, format: format).image { ctx in
            background.setFill()
            ctx.fill(CGRect(origin: .zero, size: rect.size))
            strokes.draw(in: CGRect(origin: .zero, size: rect.size))
        }
        onSave(drawing, image)
        dismiss()
    }
}

final class CanvasController {
    weak var canvas: PKCanvasView?

    func undo() { canvas?.undoManager?.undo() }

    func clear() {
        guard let canvas else { return }
        canvas.drawing = PKDrawing()
    }
}

struct CanvasView: UIViewRepresentable {
    @Binding var drawing: PKDrawing
    let controller: CanvasController

    func makeCoordinator() -> Coordinator { Coordinator(drawing: $drawing) }

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.drawing = drawing
        canvas.delegate = context.coordinator
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.drawingPolicy = .anyInput
        canvas.alwaysBounceVertical = true
        canvas.tool = PKInkingTool(.pen, color: UIColor(Theme.cocoa), width: 4)
        controller.canvas = canvas

        let picker = context.coordinator.toolPicker
        picker.setVisible(true, forFirstResponder: canvas)
        picker.addObserver(canvas)
        DispatchQueue.main.async { canvas.becomeFirstResponder() }
        return canvas
    }

    func updateUIView(_ uiView: PKCanvasView, context: Context) {}

    static func dismantleUIView(_ uiView: PKCanvasView, coordinator: Coordinator) {
        coordinator.toolPicker.setVisible(false, forFirstResponder: uiView)
        coordinator.toolPicker.removeObserver(uiView)
    }

    @MainActor
    final class Coordinator: NSObject, PKCanvasViewDelegate {
        var drawing: Binding<PKDrawing>
        let toolPicker = PKToolPicker()

        init(drawing: Binding<PKDrawing>) {
            self.drawing = drawing
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            drawing.wrappedValue = canvasView.drawing
        }
    }
}

/// 纸张底纹：横线、方格、点阵。
struct SheetPattern: View {
    var style: SheetStyle
    var spacing: CGFloat = 32

    var body: some View {
        Canvas { ctx, size in
            let color = Theme.cocoa.opacity(0.14)
            switch style {
            case .blank:
                break
            case .lines:
                var y = spacing * 2
                while y < size.height {
                    var p = Path()
                    p.move(to: CGPoint(x: 0, y: y))
                    p.addLine(to: CGPoint(x: size.width, y: y))
                    ctx.stroke(p, with: .color(color), lineWidth: 1)
                    y += spacing
                }
            case .grid:
                var p = Path()
                var x: CGFloat = 0
                while x < size.width { p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: size.height)); x += spacing }
                var y: CGFloat = 0
                while y < size.height { p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: size.width, y: y)); y += spacing }
                ctx.stroke(p, with: .color(color), lineWidth: 1)
            case .dots:
                var y = spacing
                while y < size.height {
                    var x = spacing
                    while x < size.width {
                        ctx.fill(Path(ellipseIn: CGRect(x: x - 1.5, y: y - 1.5, width: 3, height: 3)), with: .color(Theme.cocoa.opacity(0.28)))
                        x += spacing
                    }
                    y += spacing
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
