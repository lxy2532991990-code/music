import UIKit

final class InstrumentSurfaceView: UIView {
    private var state: InstrumentSurfaceState?
    private var layout = InstrumentLayout.empty
    private var onEvent: ((InstrumentSurfaceEvent) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    func configure(
        state: InstrumentSurfaceState,
        onEvent: @escaping (InstrumentSurfaceEvent) -> Void
    ) {
        self.state = state
        self.onEvent = onEvent
        rebuildLayout()
        setNeedsDisplay()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        rebuildLayout()
    }

    override func draw(_ rect: CGRect) {
        guard let state else { return }
        drawBoard(state: state, layout: layout)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        touches.forEach { touch in
            handleTouch(touch, phase: .began)
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        touches.forEach { touch in
            handleTouch(touch, phase: .moved)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        touches.forEach { touch in
            onEvent?(.touchEnded(touchID: ObjectIdentifier(touch)))
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touches.forEach { touch in
            onEvent?(.touchEnded(touchID: ObjectIdentifier(touch)))
        }
    }

    private func commonInit() {
        isOpaque = true
        isMultipleTouchEnabled = true
        backgroundColor = UIColor(red: 0.043, green: 0.067, blue: 0.094, alpha: 1)
    }

    private func rebuildLayout() {
        guard let state else {
            layout = .empty
            return
        }
        layout = InstrumentLayout.build(size: bounds.size, state: state)
    }

    private enum TouchPhase {
        case began
        case moved
    }

    private func handleTouch(_ touch: UITouch, phase: TouchPhase) {
        let point = touch.location(in: self)
        let touchID = ObjectIdentifier(touch)
        let velocity = velocity(for: touch)

        switch phase {
        case .began:
            if layout.hitTestSustain(at: point) {
                onEvent?(.sustainTapped)
            } else if let key = layout.hitTestKey(at: point) {
                onEvent?(.keySelected(key.key))
            } else if let instrument = layout.hitTestInstrument(at: point) {
                onEvent?(.instrumentSelected(instrument.instrument))
            } else if let pad = layout.hitTestPad(at: point) {
                onEvent?(.padStarted(touchID: touchID, pad: pad.pad, velocity: velocity))
            }

        case .moved:
            let pad = layout.hitTestPad(at: point)?.pad
            onEvent?(.padMoved(touchID: touchID, pad: pad, velocity: velocity))
        }
    }

    private func velocity(for touch: UITouch) -> Float {
        let raw: CGFloat
        if touch.maximumPossibleForce > 0, touch.force > 0 {
            raw = touch.force / touch.maximumPossibleForce
        } else {
            raw = 0.6
        }
        return Float(min(max(raw, 0.35), 1.0))
    }
}

private extension InstrumentSurfaceView {
    func drawBoard(state: InstrumentSurfaceState, layout: InstrumentLayout) {
        drawBackground()
        drawHeader(state: state)
        drawKeySelector(layout.keyAreas, selectedKey: state.selectedKey, isReady: state.isReady)
        drawInstrumentSelector(
            layout.instrumentAreas,
            selectedInstrument: state.selectedInstrument,
            isReady: state.isReady
        )
        if let sustainArea = layout.sustainArea {
            drawSustainButton(rect: sustainArea, sustainOn: state.sustainOn)
        }
        drawRowLabels(layout.padAreas)
        layout.padAreas.forEach { area in
            drawPad(area, isActive: state.activePadIds.contains(area.pad.id))
        }
    }

    func drawBackground() {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [
                UIColor(red: 0.071, green: 0.098, blue: 0.149, alpha: 1).cgColor,
                UIColor(red: 0.110, green: 0.145, blue: 0.188, alpha: 1).cgColor,
                UIColor(red: 0.043, green: 0.067, blue: 0.094, alpha: 1).cgColor,
            ] as CFArray,
            locations: [0, 0.52, 1]
        )
        if let gradient {
            context.drawLinearGradient(
                gradient,
                start: CGPoint(x: bounds.midX, y: bounds.minY),
                end: CGPoint(x: bounds.midX, y: bounds.maxY),
                options: []
            )
        }

        let radial = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [
                UIColor(red: 0.251, green: 0.839, blue: 0.784, alpha: 0.32).cgColor,
                UIColor(red: 0.251, green: 0.839, blue: 0.784, alpha: 0).cgColor,
            ] as CFArray,
            locations: [0, 1]
        )
        if let radial {
            context.drawRadialGradient(
                radial,
                startCenter: CGPoint(x: bounds.width * 0.55, y: bounds.height * 0.38),
                startRadius: 0,
                endCenter: CGPoint(x: bounds.width * 0.55, y: bounds.height * 0.38),
                endRadius: bounds.width * 0.55,
                options: [.drawsAfterEndLocation]
            )
        }

        UIColor.white.withAlphaComponent(0.055).setStroke()
        let linePath = UIBezierPath()
        for index in 0..<7 {
            let y = bounds.height * (0.29 + CGFloat(index) * 0.085)
            linePath.move(to: CGPoint(x: bounds.width * 0.05, y: y))
            linePath.addLine(to: CGPoint(x: bounds.width * 0.96, y: y))
        }
        linePath.lineWidth = 1
        linePath.stroke()
    }

    func drawHeader(state: InstrumentSurfaceState) {
        drawText(
            "Touch Instrument",
            at: CGPoint(x: bounds.width * 0.055, y: bounds.height * 0.083),
            font: .systemFont(ofSize: (bounds.height * 0.045).clamped(to: 22...36), weight: .bold),
            color: .white,
            alignment: .left
        )
        drawText(
            state.statusText,
            at: CGPoint(x: bounds.width * 0.058, y: bounds.height * 0.142),
            font: .systemFont(ofSize: (bounds.height * 0.024).clamped(to: 13...20), weight: .semibold),
            color: UIColor.white.withAlphaComponent(0.72),
            alignment: .left
        )
    }

    func drawKeySelector(_ keyAreas: [KeyArea], selectedKey: MusicKey, isReady: Bool) {
        guard let first = keyAreas.first else { return }
        let keyFont = UIFont.systemFont(ofSize: (bounds.height * 0.024).clamped(to: 14...20), weight: .bold)
        let labelFont = UIFont.systemFont(ofSize: (bounds.height * 0.018).clamped(to: 10...14), weight: .regular)

        drawCenteredText(
            "Key",
            center: CGPoint(x: first.rect.minX - bounds.width * 0.024, y: first.rect.midY),
            font: labelFont,
            color: UIColor.white.withAlphaComponent(0.72)
        )

        keyAreas.forEach { area in
            let selected = area.key == selectedKey
            let fill: UIColor
            if selected {
                fill = UIColor(red: 0.251, green: 0.839, blue: 0.784, alpha: 1)
            } else if isReady {
                fill = UIColor.white.withAlphaComponent(0.12)
            } else {
                fill = UIColor.white.withAlphaComponent(0.06)
            }
            drawRoundedRect(
                area.rect,
                radius: area.rect.height * 0.42,
                fill: fill,
                stroke: selected ? UIColor.white.withAlphaComponent(0.45) : UIColor.white.withAlphaComponent(0.18)
            )
            drawCenteredText(area.key.label, center: area.rect.center, font: keyFont, color: .white)
        }
    }

    func drawInstrumentSelector(
        _ instrumentAreas: [InstrumentArea],
        selectedInstrument: InstrumentPreset,
        isReady: Bool
    ) {
        guard let first = instrumentAreas.first else { return }
        let voiceFont = UIFont.systemFont(ofSize: (bounds.height * 0.021).clamped(to: 12...17), weight: .bold)
        let labelFont = UIFont.systemFont(ofSize: (bounds.height * 0.018).clamped(to: 10...14), weight: .regular)

        drawCenteredText(
            "Voice",
            center: CGPoint(x: first.rect.minX - bounds.width * 0.026, y: first.rect.midY),
            font: labelFont,
            color: UIColor.white.withAlphaComponent(0.72)
        )

        instrumentAreas.forEach { area in
            let selected = area.instrument == selectedInstrument
            let fill: UIColor
            if selected {
                fill = UIColor(red: 0.878, green: 0.690, blue: 0.282, alpha: 1)
            } else if isReady {
                fill = UIColor.white.withAlphaComponent(0.11)
            } else {
                fill = UIColor.white.withAlphaComponent(0.055)
            }
            drawRoundedRect(
                area.rect,
                radius: area.rect.height * 0.38,
                fill: fill,
                stroke: selected ? UIColor.white.withAlphaComponent(0.42) : UIColor.white.withAlphaComponent(0.17)
            )
            drawCenteredText(area.instrument.label, center: area.rect.center, font: voiceFont, color: .white)
        }
    }

    func drawSustainButton(rect: CGRect, sustainOn: Bool) {
        drawRoundedRect(
            rect,
            radius: rect.height * 0.42,
            fill: sustainOn
                ? UIColor(red: 0.878, green: 0.690, blue: 0.282, alpha: 1)
                : UIColor.white.withAlphaComponent(0.10),
            stroke: sustainOn
                ? UIColor.white.withAlphaComponent(0.55)
                : UIColor.white.withAlphaComponent(0.22)
        )

        let dotRadius = rect.height * 0.18
        let dotCenter = CGPoint(x: rect.minX + rect.height * 0.58, y: rect.midY)
        drawCircle(
            center: dotCenter,
            radius: dotRadius,
            fill: sustainOn
                ? UIColor(red: 0.227, green: 0.141, blue: 0.000, alpha: 1)
                : UIColor.white.withAlphaComponent(0.45)
        )

        let textCenter = CGPoint(x: (dotCenter.x + rect.maxX) / 2 + dotRadius * 0.4, y: rect.midY)
        drawCenteredText(
            sustainOn ? "Hold ON" : "Hold",
            center: textCenter,
            font: .systemFont(ofSize: (rect.height * 0.42).clamped(to: 14...20), weight: .bold),
            color: sustainOn
                ? UIColor(red: 0.165, green: 0.102, blue: 0.000, alpha: 1)
                : UIColor.white.withAlphaComponent(0.80)
        )
    }

    func drawRowLabels(_ padAreas: [PadArea]) {
        let rows = Dictionary(grouping: padAreas, by: { $0.pad.rowIndex })
        let labelFont = UIFont.systemFont(ofSize: (bounds.height * 0.034).clamped(to: 18...28), weight: .bold)
        let octaveFont = UIFont.systemFont(ofSize: (bounds.height * 0.022).clamped(to: 12...18), weight: .semibold)

        rows.keys.sorted().forEach { rowIndex in
            guard let first = rows[rowIndex]?.first else { return }
            let center = CGPoint(x: bounds.width * 0.067, y: first.center.y)
            drawCircle(
                center: center,
                radius: first.radius * 0.68,
                fill: .clear,
                stroke: UIColor.white.withAlphaComponent(0.07),
                lineWidth: 2
            )
            drawCenteredText(
                first.pad.rowLabel,
                center: CGPoint(x: center.x, y: center.y - first.radius * 0.18),
                font: labelFont,
                color: UIColor.white.withAlphaComponent(0.88)
            )
            drawCenteredText(
                first.pad.noteName,
                center: CGPoint(x: center.x, y: center.y + first.radius * 0.39),
                font: octaveFont,
                color: UIColor.white.withAlphaComponent(0.57)
            )
        }
    }

    func drawPad(_ area: PadArea, isActive: Bool) {
        let radius = isActive ? area.radius * 1.08 : area.radius
        let center = area.center

        if isActive {
            drawCircle(
                center: center,
                radius: radius * 1.35,
                fill: UIColor(red: 0.251, green: 0.839, blue: 0.784, alpha: 0.40)
            )
        }

        drawCircle(
            center: center,
            radius: radius,
            fill: isActive
                ? UIColor(red: 0.914, green: 1.000, blue: 0.980, alpha: 1)
                : UIColor(red: 0.961, green: 0.965, blue: 0.933, alpha: 0.87),
            stroke: isActive
                ? UIColor(red: 0.251, green: 0.839, blue: 0.784, alpha: 1)
                : UIColor(red: 0.239, green: 0.839, blue: 0.780, alpha: 0.40),
            lineWidth: radius * 0.08
        )
        drawCircle(
            center: center,
            radius: radius * 0.72,
            fill: .clear,
            stroke: UIColor.white.withAlphaComponent(0.38),
            lineWidth: 1.5
        )

        let textColor = isActive
            ? UIColor(red: 0.090, green: 0.420, blue: 0.400, alpha: 1)
            : UIColor(red: 0.133, green: 0.486, blue: 0.475, alpha: 1)
        drawCenteredText(
            "\(area.pad.degree)",
            center: CGPoint(x: center.x, y: center.y - radius * 0.20),
            font: .systemFont(ofSize: radius * 0.78, weight: .bold),
            color: textColor
        )
        drawCenteredText(
            area.pad.solfege,
            center: CGPoint(x: center.x, y: center.y + radius * 0.28),
            font: .systemFont(ofSize: radius * 0.21, weight: .bold),
            color: textColor
        )
        drawCenteredText(
            area.pad.noteName,
            center: CGPoint(x: center.x, y: center.y + radius * 0.55),
            font: .systemFont(ofSize: radius * 0.19, weight: .regular),
            color: UIColor(red: 0.086, green: 0.145, blue: 0.141, alpha: 0.69)
        )
    }

    func drawRoundedRect(_ rect: CGRect, radius: CGFloat, fill: UIColor, stroke: UIColor, lineWidth: CGFloat = 1.5) {
        let path = UIBezierPath(roundedRect: rect, cornerRadius: radius)
        fill.setFill()
        path.fill()
        stroke.setStroke()
        path.lineWidth = lineWidth
        path.stroke()
    }

    func drawCircle(
        center: CGPoint,
        radius: CGFloat,
        fill: UIColor,
        stroke: UIColor? = nil,
        lineWidth: CGFloat = 1
    ) {
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        let path = UIBezierPath(ovalIn: rect)
        fill.setFill()
        path.fill()
        if let stroke {
            stroke.setStroke()
            path.lineWidth = lineWidth
            path.stroke()
        }
    }

    func drawText(
        _ text: String,
        at point: CGPoint,
        font: UIFont,
        color: UIColor,
        alignment: NSTextAlignment
    ) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = alignment
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: paragraph,
        ]
        let rect = CGRect(x: point.x, y: point.y, width: bounds.width - point.x, height: font.lineHeight * 1.3)
        (text as NSString).draw(in: rect, withAttributes: attributes)
    }

    func drawCenteredText(_ text: String, center: CGPoint, font: UIFont, color: UIColor) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
        ]
        let size = (text as NSString).size(withAttributes: attributes)
        let rect = CGRect(
            x: center.x - size.width / 2,
            y: center.y - size.height / 2,
            width: size.width,
            height: size.height
        )
        (text as NSString).draw(in: rect, withAttributes: attributes)
    }
}

private extension CGRect {
    var center: CGPoint {
        CGPoint(x: midX, y: midY)
    }
}

private extension CGFloat {
    func clamped(to range: ClosedRange<CGFloat>) -> CGFloat {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
