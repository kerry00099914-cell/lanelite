import UIKit

final class PlayerViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate {
    private let service: MusicService = ITunesMusicService()
    private let audioPlayer = AudioPlayer()
    private let libraryStore = LibraryStore()
    private var showingLibrary = false

    private let searchBar = UISearchBar()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let panel = UIView()
    private let slider = UISlider()
    private let elapsedLabel = UILabel()
    private let durationLabel = UILabel()
    private let titleLabel = UILabel()
    private let artistLabel = UILabel()
    private let prevButton = UIButton(type: .system)
    private let playButton = UIButton(type: .system)
    private let nextButton = UIButton(type: .system)
    private let statusLabel = UILabel()

    private var tracks: [Track] = []
    private var queue: [Track] = []
    private var queueIndex = 0
    private var currentTrack: Track?
    private var isScrubbing = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Lane Lite"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "Избранное", style: .plain,
            target: self, action: #selector(toggleLibraryView))
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "☆", style: .plain,
            target: self, action: #selector(toggleCurrentFavorite))
        view.backgroundColor = .white
        configureViews()
        bindPlayer()
    }

    // MARK: - Setup

    private func bindPlayer() {
        audioPlayer.onPlaybackChanged = { [weak self] playing in
            self?.playButton.setTitle(playing ? "❚❚" : "▶", for: .normal)
        }
        audioPlayer.onError = { [weak self] message in
            self?.statusLabel.text = message
        }
        audioPlayer.onProgress = { [weak self] current, duration in
            guard let self = self, !self.isScrubbing else { return }
            self.slider.maximumValue = Float(max(duration, 1))
            self.slider.value = Float(current)
            self.elapsedLabel.text = self.format(current)
            self.durationLabel.text = self.format(duration)
        }
        audioPlayer.onFinished = { [weak self] in self?.playNext() }
        audioPlayer.onNext = { [weak self] in self?.playNext() }
        audioPlayer.onPrevious = { [weak self] in self?.playPrevious() }
    }

    private func configureViews() {
        searchBar.placeholder = "Поиск музыки"
        searchBar.delegate = self
        searchBar.autocapitalizationType = .none
        searchBar.translatesAutoresizingMaskIntoConstraints = false

        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = 64
        tableView.keyboardDismissMode = .onDrag
        tableView.register(TrackCell.self, forCellReuseIdentifier: TrackCell.reuseId)
        tableView.translatesAutoresizingMaskIntoConstraints = false

        panel.backgroundColor = UIColor(white: 0.96, alpha: 1)
        panel.translatesAutoresizingMaskIntoConstraints = false

        slider.minimumValue = 0
        slider.maximumValue = 1
        slider.addTarget(self, action: #selector(scrubStarted), for: .touchDown)
        slider.addTarget(self, action: #selector(scrubChanged), for: .valueChanged)
        slider.addTarget(self, action: #selector(scrubEnded), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        slider.translatesAutoresizingMaskIntoConstraints = false

        [elapsedLabel, durationLabel].forEach {
            $0.font = UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
            $0.textColor = .gray
            $0.text = "0:00"
            $0.translatesAutoresizingMaskIntoConstraints = false
        }
        durationLabel.textAlignment = .right

        titleLabel.text = "Ничего не выбрано"
        titleLabel.font = UIFont.boldSystemFont(ofSize: 17)
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        artistLabel.text = "Найдите трек и нажмите на него"
        artistLabel.textColor = .gray
        artistLabel.font = UIFont.systemFont(ofSize: 14)
        artistLabel.textAlignment = .center
        artistLabel.translatesAutoresizingMaskIntoConstraints = false

        prevButton.setTitle("◀◀", for: .normal)
        playButton.setTitle("▶", for: .normal)
        nextButton.setTitle("▶▶", for: .normal)
        [prevButton, playButton, nextButton].forEach {
            $0.titleLabel?.font = UIFont.systemFont(ofSize: 28)
        }
        prevButton.addTarget(self, action: #selector(prevTapped), for: .touchUpInside)
        playButton.addTarget(self, action: #selector(playTapped), for: .touchUpInside)
        nextButton.addTarget(self, action: #selector(nextTapped), for: .touchUpInside)

        let controls = UIStackView(arrangedSubviews: [prevButton, playButton, nextButton])
        controls.axis = .horizontal
        controls.spacing = 40
        controls.alignment = .center
        controls.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.text = "Введите запрос (iTunes, превью по 30 сек)"
        statusLabel.font = UIFont.systemFont(ofSize: 12)
        statusLabel.textColor = .gray
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 2
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(searchBar)
        view.addSubview(tableView)
        view.addSubview(panel)
        [slider, elapsedLabel, durationLabel, titleLabel, artistLabel, controls, statusLabel].forEach {
            panel.addSubview($0)
        }

        NSLayoutConstraint.activate([
            searchBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            searchBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            searchBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            tableView.topAnchor.constraint(equalTo: searchBar.bottomAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: panel.topAnchor),

            panel.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            panel.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            slider.topAnchor.constraint(equalTo: panel.topAnchor, constant: 10),
            slider.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
            slider.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),

            elapsedLabel.topAnchor.constraint(equalTo: slider.bottomAnchor, constant: 2),
            elapsedLabel.leadingAnchor.constraint(equalTo: slider.leadingAnchor),
            durationLabel.topAnchor.constraint(equalTo: slider.bottomAnchor, constant: 2),
            durationLabel.trailingAnchor.constraint(equalTo: slider.trailingAnchor),

            titleLabel.topAnchor.constraint(equalTo: elapsedLabel.bottomAnchor, constant: 4),
            titleLabel.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 16),
            titleLabel.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -16),

            artistLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 2),
            artistLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            artistLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),

            controls.topAnchor.constraint(equalTo: artistLabel.bottomAnchor, constant: 8),
            controls.centerXAnchor.constraint(equalTo: panel.centerXAnchor),

            statusLabel.topAnchor.constraint(equalTo: controls.bottomAnchor, constant: 6),
            statusLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            statusLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            statusLabel.bottomAnchor.constraint(equalTo: panel.safeAreaLayoutGuide.bottomAnchor, constant: -8)
        ])
    }

    // MARK: - Search

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
        searchBar.resignFirstResponder()
        guard let query = searchBar.text?.trimmingCharacters(in: .whitespacesAndNewlines),
              !query.isEmpty else { return }

        statusLabel.text = "Ищу…"
        showingLibrary = false
        navigationItem.rightBarButtonItem?.title = "Избранное"
        service.searchTracks(query: query) { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self else { return }
                switch result {
                case .success(let found):
                    self.tracks = found
                    self.tableView.reloadData()
                    if !found.isEmpty {
                        self.tableView.setContentOffset(.zero, animated: false)
                    }
                    self.statusLabel.text = found.isEmpty ? "Ничего не найдено" : "Найдено: \(found.count)"
                case .failure(let error):
                    self.statusLabel.text = error.localizedDescription
                }
            }
        }
    }

    // MARK: - Favorites

    @objc private func toggleLibraryView() {
        showingLibrary.toggle()
        navigationItem.rightBarButtonItem?.title = showingLibrary ? "Поиск" : "Избранное"
        if showingLibrary {
            tracks = libraryStore.allTracks()
            statusLabel.text = tracks.isEmpty ? "В избранном пока пусто" : "Сохранённые треки"
        } else {
            tracks = []
            statusLabel.text = "Введите запрос для поиска"
        }
        tableView.reloadData()
    }

    @objc private func toggleCurrentFavorite() {
        guard let track = currentTrack else {
            statusLabel.text = "Сначала выберите трек"
            return
        }
        libraryStore.toggle(track)
        let saved = libraryStore.contains(track)
        navigationItem.leftBarButtonItem?.title = saved ? "★" : "☆"
        statusLabel.text = saved ? "Добавлено в избранное" : "Удалено из избранного"
        if showingLibrary {
            tracks = libraryStore.allTracks()
            tableView.reloadData()
        }
    }

    // MARK: - Table

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return tracks.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: TrackCell.reuseId, for: indexPath)
        if let trackCell = cell as? TrackCell {
            let track = tracks[indexPath.row]
            trackCell.configure(with: track, isCurrent: track.id == currentTrack?.id)
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let track = tracks[indexPath.row]
        if track.id == currentTrack?.id, let url = track.streamURL {
            audioPlayer.toggle(url: url)
            return
        }
        startPlaying(track, in: tracks)
    }

    // MARK: - Playback

    private func startPlaying(_ track: Track, in list: [Track]) {
        queue = list.filter { $0.streamURL != nil }
        guard let index = queue.firstIndex(where: { $0.id == track.id }) else {
            statusLabel.text = "Для трека нет ссылки на аудио"
            return
        }
        queueIndex = index
        playQueueItem()
    }

    private func playQueueItem() {
        guard queue.indices.contains(queueIndex),
              let url = queue[queueIndex].streamURL else { return }
        let track = queue[queueIndex]
        currentTrack = track
        titleLabel.text = track.title
        artistLabel.text = track.artist
        navigationItem.leftBarButtonItem?.title = libraryStore.contains(track) ? "★" : "☆"
        statusLabel.text = ""
        slider.value = 0
        elapsedLabel.text = "0:00"
        audioPlayer.play(url: url, title: track.title, artist: track.artist)
        tableView.reloadData()
    }

    private func playNext() {
        guard queueIndex + 1 < queue.count else { return }
        queueIndex += 1
        playQueueItem()
    }

    private func playPrevious() {
        guard queueIndex > 0 else {
            audioPlayer.seek(to: 0)
            return
        }
        queueIndex -= 1
        playQueueItem()
    }

    @objc private func playTapped() {
        guard let url = currentTrack?.streamURL else {
            statusLabel.text = "Сначала выберите трек"
            return
        }
        audioPlayer.toggle(url: url)
    }

    @objc private func nextTapped() { playNext() }
    @objc private func prevTapped() { playPrevious() }

    // MARK: - Slider

    @objc private func scrubStarted() { isScrubbing = true }

    @objc private func scrubChanged() {
        elapsedLabel.text = format(Double(slider.value))
    }

    @objc private func scrubEnded() {
        audioPlayer.seek(to: Double(slider.value))
        isScrubbing = false
    }

    private func format(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}
