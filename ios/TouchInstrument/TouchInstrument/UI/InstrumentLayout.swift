import UIKit

struct PadArea {
    let pad: NotePad
    let center: CGPoint
    let radius: CGFloat
}

struct KeyArea {
    let key: MusicKey
    let rect: CGRect
}

struct InstrumentArea {
    let instrument: InstrumentPreset
    let rect: CGRect
}

struct InstrumentLayout {
    let padAreas: [PadArea]
    let keyAreas: [KeyArea]
    let instrumentAreas: [InstrumentArea]
    let sustainArea: CGRect?

    static let empty = InstrumentLayout(
        padAreas: [],
        keyAreas: [],
        instrumentAreas: [],
        sustainArea: nil
    )

    static func build(size: CGSize, state: InstrumentSurfaceState) -> InstrumentLayout {
        guard size.width > 0, size.height > 0 else { return .empty }
        return InstrumentLayout(
            padAreas: buildPadLayout(size: size, pads: state.pads),
            keyAreas: buildKeySelectorLayout(size: size, keys: state.keys),
            instrumentAreas: buildInstrumentSelectorLayout(size: size, instruments: state.instruments),
            sustainArea: buildSustainLayout(size: size)
        )
    }

    func hitTestPad(at point: CGPoint) -> PadArea? {
        var closest: PadArea?
        var closestDistanceSquared = CGFloat.greatestFiniteMagnitude

        for area in padAreas {
            let dx = point.x - area.center.x
            let dy = point.y - area.center.y
            let distanceSquared = dx * dx + dy * dy
            let hitRadius = max(area.radius * 1.35, area.radius + 24)

            if distanceSquared <= hitRadius * hitRadius,
               distanceSquared < closestDistanceSquared {
                closest = area
                closestDistanceSquared = distanceSquared
            }
        }

        return closest
    }

    func hitTestKey(at point: CGPoint) -> KeyArea? {
        keyAreas.first { $0.rect.contains(point) }
    }

    func hitTestInstrument(at point: CGPoint) -> InstrumentArea? {
        instrumentAreas.first { $0.rect.contains(point) }
    }

    func hitTestSustain(at point: CGPoint) -> Bool {
        sustainArea?.contains(point) == true
    }

    private static func buildPadLayout(size: CGSize, pads: [NotePad]) -> [PadArea] {
        let radius = min(size.height * 0.105, size.width / 18).clamped(to: 48...110)
        let leftGutter = max(size.width * 0.067 + radius * 1.68 + 18, radius + 18)
        let rightPadding = radius + 18
        let gridWidth = size.width - leftGutter - rightPadding
        let columnStep = gridWidth / 6
        let rowYs = [size.height * 0.40, size.height * 0.63, size.height * 0.84]

        return pads.map { pad in
            PadArea(
                pad: pad,
                center: CGPoint(
                    x: leftGutter + columnStep * CGFloat(pad.columnIndex),
                    y: rowYs[pad.rowIndex]
                ),
                radius: radius
            )
        }
    }

    private static func buildKeySelectorLayout(size: CGSize, keys: [MusicKey]) -> [KeyArea] {
        let totalWidth = (size.width * 0.52).clamped(to: 420...820)
        let height = (size.height * 0.047).clamped(to: 34...46)
        let gap = (size.width * 0.006).clamped(to: 6...12)
        let buttonWidth = (totalWidth - gap * CGFloat(keys.count - 1)) / CGFloat(keys.count)
        let left = size.width - size.width * 0.055 - totalWidth
        let top = size.height * 0.064

        return keys.enumerated().map { index, key in
            let x = left + CGFloat(index) * (buttonWidth + gap)
            return KeyArea(
                key: key,
                rect: CGRect(x: x, y: top, width: buttonWidth, height: height)
            )
        }
    }

    private static func buildInstrumentSelectorLayout(
        size: CGSize,
        instruments: [InstrumentPreset]
    ) -> [InstrumentArea] {
        let columns = 4
        let totalWidth = (size.width * 0.52).clamped(to: 420...820)
        let height = (size.height * 0.045).clamped(to: 32...44)
        let gapX = (size.width * 0.008).clamped(to: 8...14)
        let gapY = (size.height * 0.010).clamped(to: 6...10)
        let buttonWidth = (totalWidth - gapX * CGFloat(columns - 1)) / CGFloat(columns)
        let left = size.width - size.width * 0.055 - totalWidth
        let top = size.height * 0.135

        return instruments.enumerated().map { index, instrument in
            let row = index / columns
            let column = index % columns
            let x = left + CGFloat(column) * (buttonWidth + gapX)
            let y = top + CGFloat(row) * (height + gapY)
            return InstrumentArea(
                instrument: instrument,
                rect: CGRect(x: x, y: y, width: buttonWidth, height: height)
            )
        }
    }

    private static func buildSustainLayout(size: CGSize) -> CGRect {
        let width = (size.width * 0.115).clamped(to: 120...190)
        let height = (size.height * 0.058).clamped(to: 40...56)
        return CGRect(
            x: size.width * 0.055,
            y: size.height * 0.195,
            width: width,
            height: height
        )
    }
}

private extension CGFloat {
    func clamped(to range: ClosedRange<CGFloat>) -> CGFloat {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
