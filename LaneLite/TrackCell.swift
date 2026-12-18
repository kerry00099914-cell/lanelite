import UIKit

final class TrackCell: UITableViewCell {
    static let reuseId = "TrackCell"

    private let artView = UIImageView()
    private let titleLabel = UILabel()
    private let artistLabel = UILabel()
    private var artworkURL: URL?

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)

        artView.backgroundColor = UIColor(white: 0.12, alpha: 1)
        artView.contentMode = .scaleAspectFill
        artView.clipsToBounds = true
        artView.layer.cornerRadius = 7
        artView.layer.borderWidth = 0.5
        artView.layer.borderColor = UIColor(white: 0.22, alpha: 1).cgColor
        artView.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.font = UIFont.systemFont(ofSize: 15, weight: .semibold)
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.textColor = .white
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        artistLabel.font = UIFont.systemFont(ofSize: 12, weight: .regular)
        artistLabel.textColor = UIColor(white: 0.68, alpha: 1)
        artistLabel.translatesAutoresizingMaskIntoConstraints = false

        backgroundColor = UIColor(white: 0.025, alpha: 1)
        contentView.backgroundColor = UIColor(white: 0.025, alpha: 1)
        selectedBackgroundView = UIView()
        selectedBackgroundView?.backgroundColor = UIColor(white: 0.12, alpha: 1)

        contentView.addSubview(artView)
        contentView.addSubview(titleLabel)
        contentView.addSubview(artistLabel)

        NSLayoutConstraint.activate([
            artView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            artView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            artView.widthAnchor.constraint(equalToConstant: 54),
            artView.heightAnchor.constraint(equalToConstant: 54),
            artView.topAnchor.constraint(greaterThanOrEqualTo: contentView.topAnchor, constant: 6),
            artView.bottomAnchor.constraint(lessThanOrEqualTo: contentView.bottomAnchor, constant: -6),

            titleLabel.leadingAnchor.constraint(equalTo: artView.trailingAnchor, constant: 14),
            titleLabel.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            titleLabel.bottomAnchor.constraint(equalTo: contentView.centerYAnchor, constant: -1),

            artistLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            artistLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            artistLabel.topAnchor.constraint(equalTo: contentView.centerYAnchor, constant: 1)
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
