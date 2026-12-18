import UIKit

// MARK: - Design system (colors, drawn icons, style helpers)

enum LaneTheme {
    static let background = UIColor(white: 0.0, alpha: 1)
    static let surface = UIColor(white: 0.10, alpha: 1)
    static let surfaceHigh = UIColor(white: 0.17, alpha: 1)
    static let secondaryText = UIColor(white: 0.62, alpha: 1)

    private static func render(_ size: CGSize, _ draw: (CGContext) -> Void) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { context in
            draw(context.cgContext)
        }
    }

    // Icons are drawn in code (SF Symbols do not exist on iOS 12).
    private static func playGlyph(_ side: CGFloat) -> UIImage {
        let image = render(CGSize(width: side, height: side)) { ctx in
            let line = side * 0.12
            ctx.setFillColor(UIColor.black.cgColor)
            ctx.setStrokeColor(UIColor.black.cgColor)
            ctx.setLineWidth(line)
            ctx.setLineJoin(.round)
            ctx.move(to: CGPoint(x: side * 0.30, y: side * 0.20))
            ctx.addLine(to: CGPoint(x: side * 0.82, y: side * 0.50))
            ctx.addLine(to: CGPoint(x: side * 0.30, y: side * 0.80))
            ctx.closePath()
            ctx.drawPath(using: .fillStroke)
        }
        return image.withRenderingMode(.alwaysTemplate)
    }

    private static func pauseGlyph(_ side: CGFloat) -> UIImage {
        let image = render(CGSize(width: side, height: side)) { _ in
            UIColor.black.setFill()
            let barWidth = side * 0.22
            let barHeight = side * 0.62
            let top = (side - barHeight) / 2
            let leftBar = CGRect(x: side * 0.5 - barWidth - side * 0.07, y: top, width: barWidth, height: barHeight)
            let rightBar = CGRect(x: side * 0.5 + side * 0.07, y: top, width: barWidth, height: barHeight)
            UIBezierPath(roundedRect: leftBar, cornerRadius: barWidth * 0.3).fill()
            UIBezierPath(roundedRect: rightBar, cornerRadius: barWidth * 0.3).fill()
        }
        return image.withRenderingMode(.alwaysTemplate)
    }

    private static func skipGlyph(_ side: CGFloat, forward: Bool) -> UIImage {
        let image = render(CGSize(width: side, height: side)) { ctx in
            ctx.setFillColor(UIColor.black.cgColor)
            ctx.setStrokeColor(UIColor.black.cgColor)
            ctx.setLineWidth(side * 0.08)
            ctx.setLineJoin(.round)
            func x(_ value: CGFloat) -> CGFloat { return forward ? side * value : side * (1 - value) }
            ctx.move(to: CGPoint(x: x(0.14), y: side * 0.22))
            ctx.addLine(to: CGPoint(x: x(0.66), y: side * 0.50))
            ctx.addLine(to: CGPoint(x: x(0.14), y: side * 0.78))
            ctx.closePath()
            ctx.drawPath(using: .fillStroke)
            let bar = CGRect(x: forward ? side * 0.74 : side * 0.18, y: side * 0.22, width: side * 0.08, height: side * 0.56)
            UIBezierPath(roundedRect: bar, cornerRadius: side * 0.04).fill()
        }
        return image.withRenderingMode(.alwaysTemplate)
    }

    static let playSmall = LaneTheme.playGlyph(26)
    static let pauseSmall = LaneTheme.pauseGlyph(26)
    static let playLarge = LaneTheme.playGlyph(38)
    static let pauseLarge = LaneTheme.pauseGlyph(38)
    static let playBadge = LaneTheme.playGlyph(16)
    static let previousIcon = LaneTheme.skipGlyph(30, forward: false)
    static let nextIcon = LaneTheme.skipGlyph(30, forward: true)

    static let dotsIcon: UIImage = {
        let side: CGFloat = 26
        let image = LaneTheme.render(CGSize(width: side, height: side)) { _ in
            UIColor.black.setFill()
            for index in 0..<3 {
                let cx = side * (0.22 + 0.28 * CGFloat(index))
                UIBezierPath(ovalIn: CGRect(x: cx - 2.5, y: side / 2 - 2.5, width: 5, height: 5)).fill()
            }
        }
        return image.withRenderingMode(.alwaysTemplate)
    }()

    static let clockIcon: UIImage = {
        let side: CGFloat = 24
        let image = LaneTheme.render(CGSize(width: side, height: side)) { ctx in
            ctx.setStrokeColor(UIColor.black.cgColor)
            ctx.setLineWidth(1.8)
            ctx.setLineCap(.round)
            ctx.strokeEllipse(in: CGRect(x: 2.5, y: 2.5, width: side - 5, height: side - 5))
            ctx.move(to: CGPoint(x: side / 2, y: side * 0.3))
            ctx.addLine(to: CGPoint(x: side / 2, y: side / 2))
            ctx.addLine(to: CGPoint(x: side * 0.68, y: side * 0.6))
            ctx.strokePath()
        }
        return image.withRenderingMode(.alwaysTemplate)
    }()

    static func roundedImage(color: UIColor, height: CGFloat, radius: CGFloat) -> UIImage {
        let size = CGSize(width: radius * 2 + 2, height: height)
        let image = render(size) { _ in
            color.setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: radius).fill()
        }
        return image.resizableImage(withCapInsets: UIEdgeInsets(top: 0, left: radius, bottom: 0, right: radius),
                                    resizingMode: .stretch)
    }

    static func styleSlider(_ slider: UISlider) {
        slider.setMinimumTrackImage(roundedImage(color: .white, height: 4, radius: 2), for: .normal)
        slider.setMaximumTrackImage(roundedImage(color: UIColor(white: 1, alpha: 0.22), height: 4, radius: 2), for: .normal)
        let thumb = render(CGSize(width: 16, height: 16)) { _ in
            UIColor.white.setFill()
            UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: 16, height: 16)).fill()
        }
        slider.setThumbImage(thumb, for: .normal)
        slider.setThumbImage(thumb, for: .highlighted)
        slider.minimumTrackTintColor = .white
        slider.maximumTrackTintColor = UIColor(white: 1, alpha: 0.22)
    }

    static func stylePlayButton(_ button: UIButton, diameter: CGFloat) {
        button.backgroundColor = .white
        button.tintColor = .black
        button.layer.cornerRadius = diameter / 2
        button.clipsToBounds = true
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: diameter).isActive = true
        button.heightAnchor.constraint(equalToConstant: diameter).isActive = true
    }

    static func setPlaying(_ button: UIButton, playing: Bool, large: Bool) {
        let icon: UIImage
        if large {
            icon = playing ? pauseLarge : playLarge
        } else {
            icon = playing ? pauseSmall : playSmall
        }
        button.setTitle(nil, for: .normal)
        button.setImage(icon, for: .normal)
    }
}

// MARK: - Track row

final class TrackCell: UITableViewCell {
    static let reuseId = "TrackCell"

    private let artView = UIImageView()
    private let titleLabel = UILabel()
    private let artistLabel = UILabel()
    private let playBadge = UIImageView()
    private var artworkURL: URL?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        artView.backgroundColor = LaneTheme.surfaceHigh
        artView.contentMode = .scaleAspectFill
        artView.clipsToBounds = true
        artView.layer.cornerRadius = 10
        artView.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        titleLabel.textColor = .white
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        artistLabel.font = UIFont.systemFont(ofSize: 13)
        artistLabel.textColor = LaneTheme.secondaryText
        artistLabel.translatesAutoresizingMaskIntoConstraints = false

        playBadge.image = LaneTheme.playBadge
        playBadge.tintColor = .white
        playBadge.contentMode = .center
        playBadge.backgroundColor = LaneTheme.surfaceHigh
        playBadge.layer.cornerRadius = 16
        playBadge.clipsToBounds = true
        playBadge.translatesAutoresizingMaskIntoConstraints = false

        backgroundColor = LaneTheme.background
        contentView.backgroundColor = LaneTheme.background
        selectedBackgroundView = UIView()
        selectedBackgroundView?.backgroundColor = LaneTheme.surface

        contentView.addSubview(artView)
        contentView.addSubview(titleLabel)
        contentView.addSubview(artistLabel)
        contentView.addSubview(playBadge)

        NSLayoutConstraint.activate([
            artView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            artView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            artView.widthAnchor.constraint(equalToConstant: 52),
            artView.heightAnchor.constraint(equalToConstant: 52),
            artView.topAnchor.constraint(greaterThanOrEqualTo: contentView.topAnchor, constant: 6),
            artView.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -6),

            playBadge.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            playBadge.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            playBadge.widthAnchor.constraint(equalToConstant: 32),
            playBadge.heightAnchor.constraint(equalToConstant: 32),

            titleLabel.leadingAnchor.constraint(equalTo: artView.trailingAnchor, constant: 14),
            titleLabel.trailingAnchor.constraint(equalTo: playBadge.leadingAnchor, constant: -12),
            titleLabel.bottomAnchor.constraint(equalTo: contentView.centerYAnchor, constant: -1),

            artistLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            artistLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            artistLabel.topAnchor.constraint(equalTo: contentView.centerYAnchor, constant: 2)
        ])
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        artView.image = nil
        artworkURL = nil
    }

    func configure(with track: Track, isCurrent: Bool) {
        titleLabel.text = track.title
        artistLabel.text = track.artist
        titleLabel.textColor = isCurrent ? .white : UIColor(white: 0.94, alpha: 1)

        artworkURL = track.artworkURL
        guard let url = track.artworkURL else { return }
        ImageLoader.shared.load(url) { [weak self] image in
            guard let self = self, self.artworkURL == url else { return }
            self.artView.image = image
        }
    }
}
