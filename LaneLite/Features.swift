import UIKit

// MARK: - Haptics

enum Haptics {
    /// Light tap for buttons and rows.
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    /// Slightly stronger tap for toggles.
    static func firm() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    /// Selection tick for switching tabs.
    static func select() {
        UISelectionFeedbackGenerator().selectionChanged()
    }
}

// MARK: - Shuffle / repeat settings

final class PlaybackSettings {
    enum RepeatMode: Int {
        case off = 0
        case all = 1
        case one = 2
    }

    static let shared = PlaybackSettings()

    var shuffle: Bool {
        didSet { UserDefaults.standard.set(shuffle, forKey: "LaneLite.shuffle.v1") }
    }

    var repeatMode: RepeatMode {
        didSet { UserDefaults.standard.set(repeatMode.rawValue, forKey: "LaneLite.repeat.v1") }
    }

    private init() {
        shuffle = UserDefaults.standard.bool(forKey: "LaneLite.shuffle.v1")
        repeatMode = RepeatMode(rawValue: UserDefaults.standard.integer(forKey: "LaneLite.repeat.v1")) ?? .off
    }

    func cycleRepeat() {
        switch repeatMode {
        case .off: repeatMode = .all
        case .all: repeatMode = .one
        case .one: repeatMode = .off
        }
    }
}

// MARK: - Recently played

final class RecentStore {
    private let key = "LaneLite.recent.v1"
    private let limit = 50

    func all() -> [Track] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let tracks = try? JSONDecoder().decode([Track].self, from: data) else { return [] }
        return tracks
    }

    func add(_ track: Track) {
        var tracks = all()
        tracks.removeAll { $0.id == track.id }
        tracks.insert(track, at: 0)
        if tracks.count > limit {
            tracks = Array(tracks.prefix(limit))
        }
        if let data = try? JSONEncoder().encode(tracks) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

// MARK: - Extra icons

extension LaneTheme {
    static func tabIcon(_ index: Int, active: Bool) -> UIImage {
        let side: CGFloat = 26
        let image = LaneTheme.render(CGSize(width: side, height: side)) { ctx in
            ctx.setStrokeColor(UIColor.black.cgColor)
            ctx.setFillColor(UIColor.black.cgColor)
            ctx.setLineWidth(active ? 2.8 : 2.0)
            ctx.setLineJoin(.round)
            ctx.setLineCap(.round)
            switch index {
            case 0:
                ctx.move(to: CGPoint(x: side * 0.5, y: side * 0.12))
                ctx.addLine(to: CGPoint(x: side * 0.88, y: side * 0.46))
                ctx.addLine(to: CGPoint(x: side * 0.78, y: side * 0.46))
                ctx.addLine(to: CGPoint(x: side * 0.78, y: side * 0.86))
                ctx.addLine(to: CGPoint(x: side * 0.22, y: side * 0.86))
                ctx.addLine(to: CGPoint(x: side * 0.22, y: side * 0.46))
                ctx.addLine(to: CGPoint(x: side * 0.12, y: side * 0.46))
                ctx.closePath()
                ctx.drawPath(using: active ? .fillStroke : .stroke)
            case 1:
                ctx.strokeEllipse(in: CGRect(x: side * 0.14, y: side * 0.14, width: side * 0.5, height: side * 0.5))
                ctx.move(to: CGPoint(x: side * 0.58, y: side * 0.58))
                ctx.addLine(to: CGPoint(x: side * 0.86, y: side * 0.86))
                ctx.strokePath()
            case 2:
                ctx.move(to: CGPoint(x: side * 0.5, y: side * 0.86))
                ctx.addCurve(to: CGPoint(x: side * 0.10, y: side * 0.38),
                             control1: CGPoint(x: side * 0.18, y: side * 0.68),
                             control2: CGPoint(x: side * 0.04, y: side * 0.52))
                ctx.addCurve(to: CGPoint(x: side * 0.5, y: side * 0.28),
                             control1: CGPoint(x: side * 0.16, y: side * 0.12),
                             control2: CGPoint(x: side * 0.42, y: side * 0.12))
                ctx.addCurve(to: CGPoint(x: side * 0.90, y: side * 0.38),
                             control1: CGPoint(x: side * 0.58, y: side * 0.12),
                             control2: CGPoint(x: side * 0.84, y: side * 0.12))
                ctx.addCurve(to: CGPoint(x: side * 0.5, y: side * 0.86),
                             control1: CGPoint(x: side * 0.96, y: side * 0.52),
                             control2: CGPoint(x: side * 0.82, y: side * 0.68))
                ctx.closePath()
                ctx.drawPath(using: active ? .fillStroke : .stroke)
            default:
                ctx.strokeEllipse(in: CGRect(x: side * 0.12, y: side * 0.12, width: side * 0.76, height: side * 0.76))
                ctx.move(to: CGPoint(x: side * 0.5, y: side * 0.28))
                ctx.addLine(to: CGPoint(x: side * 0.5, y: side * 0.5))
                ctx.addLine(to: CGPoint(x: side * 0.66, y: side * 0.6))
                ctx.strokePath()
            }
        }
        return image.withRenderingMode(.alwaysTemplate)
    }

    static let tabIcons: [[UIImage]] = [0, 1, 2, 3].map { index in
        return [LaneTheme.tabIcon(index, active: false), LaneTheme.tabIcon(index, active: true)]
    }

    static let globeIcon: UIImage = {
        let side: CGFloat = 26
        let image = LaneTheme.render(CGSize(width: side, height: side)) { ctx in
            ctx.setStrokeColor(UIColor.black.cgColor)
            ctx.setLineWidth(1.8)
            ctx.setLineCap(.round)
            ctx.strokeEllipse(in: CGRect(x: 3, y: 3, width: side - 6, height: side - 6))
            ctx.strokeEllipse(in: CGRect(x: side * 0.34, y: 3, width: side * 0.32, height: side - 6))
            ctx.move(to: CGPoint(x: 3, y: side / 2))
            ctx.addLine(to: CGPoint(x: side - 3, y: side / 2))
            ctx.strokePath()
        }
        return image.withRenderingMode(.alwaysTemplate)
    }()

    static let shuffleIcon: UIImage = {
        let side: CGFloat = 28
        let image = LaneTheme.render(CGSize(width: side, height: side)) { ctx in
            ctx.setStrokeColor(UIColor.black.cgColor)
            ctx.setFillColor(UIColor.black.cgColor)
            ctx.setLineWidth(2.2)
            ctx.setLineJoin(.round)
            ctx.setLineCap(.round)

            ctx.move(to: CGPoint(x: side * 0.10, y: side * 0.72))
            ctx.addLine(to: CGPoint(x: side * 0.32, y: side * 0.72))
            ctx.addCurve(to: CGPoint(x: side * 0.68, y: side * 0.28),
                         control1: CGPoint(x: side * 0.50, y: side * 0.72),
                         control2: CGPoint(x: side * 0.50, y: side * 0.28))
            ctx.addLine(to: CGPoint(x: side * 0.80, y: side * 0.28))
            ctx.strokePath()

            ctx.move(to: CGPoint(x: side * 0.10, y: side * 0.28))
            ctx.addLine(to: CGPoint(x: side * 0.32, y: side * 0.28))
            ctx.addCurve(to: CGPoint(x: side * 0.68, y: side * 0.72),
                         control1: CGPoint(x: side * 0.50, y: side * 0.28),
                         control2: CGPoint(x: side * 0.50, y: side * 0.72))
            ctx.addLine(to: CGPoint(x: side * 0.80, y: side * 0.72))
            ctx.strokePath()

            ctx.move(to: CGPoint(x: side * 0.78, y: side * 0.16))
            ctx.addLine(to: CGPoint(x: side * 0.94, y: side * 0.28))
            ctx.addLine(to: CGPoint(x: side * 0.78, y: side * 0.40))
            ctx.closePath()
            ctx.fillPath()

            ctx.move(to: CGPoint(x: side * 0.78, y: side * 0.60))
            ctx.addLine(to: CGPoint(x: side * 0.94, y: side * 0.72))
            ctx.addLine(to: CGPoint(x: side * 0.78, y: side * 0.84))
            ctx.closePath()
            ctx.fillPath()
        }
        return image.withRenderingMode(.alwaysTemplate)
    }()

    private static func repeatGlyph(showOne: Bool) -> UIImage {
        let side: CGFloat = 28
        let image = LaneTheme.render(CGSize(width: side, height: side)) { ctx in
            ctx.setStrokeColor(UIColor.black.cgColor)
            ctx.setFillColor(UIColor.black.cgColor)
            ctx.setLineWidth(2.2)
            ctx.setLineJoin(.round)
            ctx.setLineCap(.round)

            ctx.move(to: CGPoint(x: side * 0.14, y: side * 0.54))
            ctx.addLine(to: CGPoint(x: side * 0.14, y: side * 0.44))
            ctx.addQuadCurve(to: CGPoint(x: side * 0.24, y: side * 0.32),
                             control: CGPoint(x: side * 0.14, y: side * 0.32))
            ctx.addLine(to: CGPoint(x: side * 0.72, y: side * 0.32))
            ctx.strokePath()

            ctx.move(to: CGPoint(x: side * 0.70, y: side * 0.20))
            ctx.addLine(to: CGPoint(x: side * 0.90, y: side * 0.32))
            ctx.addLine(to: CGPoint(x: side * 0.70, y: side * 0.44))
            ctx.closePath()
            ctx.fillPath()

            ctx.move(to: CGPoint(x: side * 0.86, y: side * 0.46))
            ctx.addLine(to: CGPoint(x: side * 0.86, y: side * 0.56))
            ctx.addQuadCurve(to: CGPoint(x: side * 0.76, y: side * 0.68),
                             control: CGPoint(x: side * 0.86, y: side * 0.68))
            ctx.addLine(to: CGPoint(x: side * 0.28, y: side * 0.68))
            ctx.strokePath()

            ctx.move(to: CGPoint(x: side * 0.30, y: side * 0.56))
            ctx.addLine(to: CGPoint(x: side * 0.10, y: side * 0.68))
            ctx.addLine(to: CGPoint(x: side * 0.30, y: side * 0.80))
            ctx.closePath()
            ctx.fillPath()

            if showOne {
                let attributes: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 10, weight: .heavy),
                    .foregroundColor: UIColor.black
                ]
                let text = NSString(string: "1")
                let textSize = text.size(withAttributes: attributes)
                text.draw(at: CGPoint(x: (side - textSize.width) / 2, y: (side - textSize.height) / 2),
                          withAttributes: attributes)
            }
        }
        return image.withRenderingMode(.alwaysTemplate)
    }

    static let repeatIcon: UIImage = LaneTheme.repeatGlyph(showOne: false)
    static let repeatOneIcon: UIImage = LaneTheme.repeatGlyph(showOne: true)

    static func sectionHeader(_ text: String) -> UIView {
        let container = UIView()
        container.backgroundColor = background
        let label = UILabel()
        label.text = text
        label.font = UIFont.systemFont(ofSize: 20, weight: .bold)
        label.textColor = .white
        label.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -16),
            label.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -8)
        ])
        return container
    }
}

// MARK: - Bottom tab bar

final class LaneTabItem: UIControl {
    private let iconView = UIImageView()
    private let label = UILabel()
    private let normalIcon: UIImage
    private let activeIcon: UIImage

    init(title: String, normalIcon: UIImage, activeIcon: UIImage) {
        self.normalIcon = normalIcon
        self.activeIcon = activeIcon
        super.init(frame: .zero)

        iconView.contentMode = .center
        iconView.isUserInteractionEnabled = false
        iconView.translatesAutoresizingMaskIntoConstraints = false

        label.text = title
        label.font = UIFont.systemFont(ofSize: 10, weight: .medium)
        label.textAlignment = .center
        label.isUserInteractionEnabled = false
        label.translatesAutoresizingMaskIntoConstraints = false

        addSubview(iconView)
        addSubview(label)
        NSLayoutConstraint.activate([
            iconView.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 28),
            iconView.heightAnchor.constraint(equalToConstant: 28),
            label.topAnchor.constraint(equalTo: iconView.bottomAnchor, constant: 1),
            label.leadingAnchor.constraint(equalTo: leadingAnchor),
            label.trailingAnchor.constraint(equalTo: trailingAnchor)
        ])
        refresh()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isSelected: Bool {
        didSet { refresh() }
    }

    private func refresh() {
        iconView.image = isSelected ? activeIcon : normalIcon
        let color: UIColor = isSelected ? .white : LaneTheme.secondaryText
        iconView.tintColor = color
        label.textColor = color
    }
}

final class LaneTabBar: UIView {
    var onSelect: ((Int) -> Void)?
    private var items: [LaneTabItem] = []
    private let titles = ["Главная", "Поиск", "Избранное", "История"]

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = LaneTheme.background

        let line = UIView()
        line.backgroundColor = UIColor(white: 1, alpha: 0.10)
        line.translatesAutoresizingMaskIntoConstraints = false
        addSubview(line)

        let stack = UIStackView()
        stack.axis = .horizontal
        stack.distribution = .fillEqually
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        for index in 0..<titles.count {
            let item = LaneTabItem(title: titles[index],
                                   normalIcon: LaneTheme.tabIcons[index][0],
                                   activeIcon: LaneTheme.tabIcons[index][1])
            item.tag = index
            item.addTarget(self, action: #selector(itemTapped(_:)), for: .touchUpInside)
            stack.addArrangedSubview(item)
            items.append(item)
        }

        NSLayoutConstraint.activate([
            line.topAnchor.constraint(equalTo: topAnchor),
            line.leadingAnchor.constraint(equalTo: leadingAnchor),
            line.trailingAnchor.constraint(equalTo: trailingAnchor),
            line.heightAnchor.constraint(equalToConstant: 0.5),

            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.heightAnchor.constraint(equalToConstant: 49),
            stack.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor)
        ])
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func select(_ index: Int) {
        for (position, item) in items.enumerated() {
            item.isSelected = (position == index)
        }
    }

    @objc private func itemTapped(_ sender: UIControl) {
        onSelect?(sender.tag)
    }
}

// MARK: - "Recently played" strip for the Home tab

private final class RecentCard: UIControl {
    init(track: Track) {
        super.init(frame: .zero)

        let art = UIImageView(frame: CGRect(x: 0, y: 0, width: 108, height: 108))
        art.backgroundColor = LaneTheme.surfaceHigh
        art.contentMode = .scaleAspectFill
        art.clipsToBounds = true
        art.layer.cornerRadius = 12
        art.isUserInteractionEnabled = false

        let title = UILabel(frame: CGRect(x: 0, y: 114, width: 108, height: 18))
        title.text = track.title
        title.font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        title.textColor = .white
        title.isUserInteractionEnabled = false

        let artist = UILabel(frame: CGRect(x: 0, y: 132, width: 108, height: 15))
        artist.text = track.artist
        artist.font = UIFont.systemFont(ofSize: 11)
        artist.textColor = LaneTheme.secondaryText
        artist.isUserInteractionEnabled = false

        addSubview(art)
        addSubview(title)
        addSubview(artist)

        if let url = track.artworkURL {
            ImageLoader.shared.load(url) { [weak art] image in
                art?.image = image
            }
        }
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

final class RecentStripCell: UITableViewCell {
    static let reuseId = "RecentStripCell"

    private let scroll = UIScrollView()
    private let emptyLabel = UILabel()
    private var tracks: [Track] = []
    private var onSelect: ((Track) -> Void)?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = LaneTheme.background
        contentView.backgroundColor = LaneTheme.background
        selectionStyle = .none

        scroll.showsHorizontalScrollIndicator = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(scroll)

        emptyLabel.text = "Здесь появятся треки, которые вы слушали"
        emptyLabel.font = UIFont.systemFont(ofSize: 14)
        emptyLabel.textColor = LaneTheme.secondaryText
        emptyLabel.numberOfLines = 2
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: contentView.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),

            emptyLabel.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            emptyLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            emptyLabel.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(tracks: [Track], onSelect: @escaping (Track) -> Void) {
        let shown = Array(tracks.prefix(12))
        self.tracks = shown
        self.onSelect = onSelect

        for view in scroll.subviews {
            view.removeFromSuperview()
        }
        emptyLabel.isHidden = !shown.isEmpty

        var x: CGFloat = 16
        for (index, track) in shown.enumerated() {
            let card = RecentCard(track: track)
            card.frame = CGRect(x: x, y: 8, width: 108, height: 150)
            card.tag = index
            card.addTarget(self, action: #selector(cardTapped(_:)), for: .touchUpInside)
            scroll.addSubview(card)
            x += 120
        }
        scroll.contentSize = CGSize(width: x + 4, height: 160)
        scroll.contentOffset = .zero
    }

    @objc private func cardTapped(_ sender: UIControl) {
        guard tracks.indices.contains(sender.tag) else { return }
        Haptics.tap()
        onSelect?(tracks[sender.tag])
    }
}
