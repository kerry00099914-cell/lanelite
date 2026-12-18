import UIKit
import WebKit

final class PlayerViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate {
    private let service: MusicService = CombinedMusicService()
    private let audioPlayer = AudioPlayer()
    private let libraryStore = LibraryStore()
    private var showingLibrary = false
    private var showingHistory = false
    private var historyItems: [String] = []
    private let historyKey = "LaneLite.searchHistory.v1"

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
            title: "Ещё", style: .plain,
            target: self, action: #selector(showMoreMenu))
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "☆", style: .plain,
            target: self, action: #selector(toggleCurrentFavorite))
        view.backgroundColor = UIColor(white: 0.025, alpha: 1)
        navigationController?.navigationBar.barStyle = .black
        navigationController?.navigationBar.barTintColor = UIColor(white: 0.025, alpha: 1)
        navigationController?.navigationBar.isTranslucent = false
        navigationController?.navigationBar.tintColor = .white
        navigationController?.navigationBar.titleTextAttributes = [
            .foregroundColor: UIColor.white,
            .font: UIFont.systemFont(ofSize: 17, weight: .semibold)
        ]
        navigationItem.rightBarButtonItem?.setTitleTextAttributes([
            .foregroundColor: UIColor(white: 0.78, alpha: 1),
            .font: UIFont.systemFont(ofSize: 14, weight: .medium)
        ], for: .normal)
        navigationItem.leftBarButtonItem?.setTitleTextAttributes([
            .foregroundColor: .white,
            .font: UIFont.systemFont(ofSize: 22, weight: .regular)
        ], for: .normal)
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
        searchBar.barStyle = .black
        searchBar.tintColor = .white
        searchBar.searchBarStyle = .minimal
        searchBar.backgroundColor = UIColor(white: 0.025, alpha: 1)
        searchBar.barTintColor = UIColor(white: 0.025, alpha: 1)
        searchBar.delegate = self
        searchBar.autocapitalizationType = .none
        searchBar.translatesAutoresizingMaskIntoConstraints = false

        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = 76
        tableView.backgroundColor = UIColor(white: 0.025, alpha: 1)
        tableView.separatorColor = UIColor(white: 0.13, alpha: 1)
        tableView.separatorInset = UIEdgeInsets(top: 0, left: 76, bottom: 0, right: 16)
        tableView.tableFooterView = UIView(frame: .zero)
        tableView.indicatorStyle = .white
        tableView.keyboardDismissMode = .onDrag
        tableView.register(TrackCell.self, forCellReuseIdentifier: TrackCell.reuseId)
        tableView.translatesAutoresizingMaskIntoConstraints = false

        panel.backgroundColor = UIColor(white: 0.075, alpha: 1)
        panel.translatesAutoresizingMaskIntoConstraints = false
        panel.layer.borderColor = UIColor(white: 0.16, alpha: 1).cgColor
        panel.layer.borderWidth = 0.5

        slider.minimumValue = 0
        slider.minimumTrackTintColor = .white
        slider.maximumTrackTintColor = UIColor(white: 0.32, alpha: 1)
        slider.thumbTintColor = .white
        slider.maximumValue = 1
        slider.addTarget(self, action: #selector(scrubStarted), for: .touchDown)
        slider.addTarget(self, action: #selector(scrubChanged), for: .valueChanged)
        slider.addTarget(self, action: #selector(scrubEnded), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        slider.translatesAutoresizingMaskIntoConstraints = false

        [elapsedLabel, durationLabel].forEach {
            $0.font = UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
            $0.textColor = UIColor(white: 0.68, alpha: 1)
            $0.text = "0:00"
            $0.translatesAutoresizingMaskIntoConstraints = false
        }
        durationLabel.textAlignment = .right

        titleLabel.text = "Ничего не выбрано"
        titleLabel.textColor = .white
        titleLabel.font = UIFont.systemFont(ofSize: 16, weight: .semibold)
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        artistLabel.text = "Найдите трек и нажмите на него"
        artistLabel.textColor = UIColor(white: 0.68, alpha: 1)
        artistLabel.font = UIFont.systemFont(ofSize: 12, weight: .regular)
        artistLabel.textAlignment = .center
        artistLabel.translatesAutoresizingMaskIntoConstraints = false

        prevButton.setTitle("◀◀", for: .normal)
        playButton.setTitle("▶", for: .normal)
        nextButton.setTitle("▶▶", for: .normal)
        [prevButton, nextButton].forEach {
            $0.titleLabel?.font = UIFont.systemFont(ofSize: 21, weight: .medium)
            $0.tintColor = UIColor(white: 0.82, alpha: 1)
            $0.backgroundColor = UIColor(white: 0.16, alpha: 1)
            $0.layer.cornerRadius = 22
            $0.clipsToBounds = true
            $0.widthAnchor.constraint(equalToConstant: 44).isActive = true
            $0.heightAnchor.constraint(equalToConstant: 44).isActive = true
        }
        playButton.titleLabel?.font = UIFont.systemFont(ofSize: 22, weight: .bold)
        playButton.tintColor = .black
        playButton.backgroundColor = .white
        playButton.layer.cornerRadius = 28
        playButton.clipsToBounds = true
        playButton.widthAnchor.constraint(equalToConstant: 56).isActive = true
        playButton.heightAnchor.constraint(equalToConstant: 56).isActive = true
        prevButton.addTarget(self, action: #selector(prevTapped), for: .touchUpInside)
        playButton.addTarget(self, action: #selector(playTapped), for: .touchUpInside)
        nextButton.addTarget(self, action: #selector(nextTapped), for: .touchUpInside)

        let controls = UIStackView(arrangedSubviews: [prevButton, playButton, nextButton])
        controls.axis = .horizontal
        controls.spacing = 28
        controls.alignment = .center
        controls.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.text = "Ищите музыку в Internet Archive и iTunes"
        statusLabel.font = UIFont.systemFont(ofSize: 11, weight: .regular)
        statusLabel.textColor = UIColor(white: 0.52, alpha: 1)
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

        saveSearch(query)
        statusLabel.text = "Ищу…"
        showingLibrary = false
        showingHistory = false
        tracks = []
        tableView.reloadData()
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

    // MARK: - Menu, history, now playing and browser

    @objc private func showMoreMenu() {
        let alert = UIAlertController(title: "Lane Lite", message: nil, preferredStyle: .actionSheet)
        alert.addAction(UIAlertAction(title: "Избранное", style: .default) { [weak self] _ in
            self?.showingHistory = false
            self?.toggleLibraryView()
        })
        alert.addAction(UIAlertAction(title: "История поиска", style: .default) { [weak self] _ in
            self?.showSearchHistory()
        })
        alert.addAction(UIAlertAction(title: "Сейчас играет", style: .default) { [weak self] _ in
            self?.showNowPlaying()
        })
        alert.addAction(UIAlertAction(title: "Браузер", style: .default) { [weak self] _ in
            self?.navigationController?.pushViewController(LaneBrowserViewController(), animated: true)
        })
        alert.addAction(UIAlertAction(title: "Отмена", style: .cancel))
        if let popover = alert.popoverPresentationController {
            popover.barButtonItem = navigationItem.rightBarButtonItem
        }
        present(alert, animated: true)
    }

    private func saveSearch(_ query: String) {
        var values = UserDefaults.standard.stringArray(forKey: historyKey) ?? []
        values.removeAll { $0.caseInsensitiveCompare(query) == .orderedSame }
        values.insert(query, at: 0)
        historyItems = Array(values.prefix(30))
        UserDefaults.standard.set(historyItems, forKey: historyKey)
    }

    private func showSearchHistory() {
        historyItems = UserDefaults.standard.stringArray(forKey: historyKey) ?? []
        showingHistory = true
        showingLibrary = false
        tracks = []
        statusLabel.text = historyItems.isEmpty ? "История пока пуста" : "Нажмите запрос, чтобы повторить поиск"
        tableView.reloadData()
    }

    private func showNowPlaying() {
        guard let track = currentTrack else {
            statusLabel.text = "Сначала выберите трек"
            return
        }
        let screen = LaneNowPlayingViewController(track: track, audioPlayer: audioPlayer)
        navigationController?.pushViewController(screen, animated: true)
    }

    // MARK: - Favorites

    @objc private func toggleLibraryView() {
        showingLibrary.toggle()
        showingHistory = false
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
        return showingHistory ? historyItems.count : tracks.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if showingHistory {
            let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
            cell.backgroundColor = UIColor(white: 0.025, alpha: 1)
            cell.contentView.backgroundColor = UIColor(white: 0.025, alpha: 1)
            cell.textLabel?.textColor = .white
            cell.textLabel?.font = UIFont.systemFont(ofSize: 15, weight: .medium)
            cell.detailTextLabel?.textColor = UIColor(white: 0.52, alpha: 1)
            cell.detailTextLabel?.font = UIFont.systemFont(ofSize: 12)
            cell.textLabel?.text = historyItems.indices.contains(indexPath.row) ? historyItems[indexPath.row] : nil
            cell.detailTextLabel?.text = "Повторить поиск"
            cell.accessoryType = .disclosureIndicator
            return cell
        }
        let cell = tableView.dequeueReusableCell(withIdentifier: TrackCell.reuseId, for: indexPath)
        if let trackCell = cell as? TrackCell, tracks.indices.contains(indexPath.row) {
            let track = tracks[indexPath.row]
            trackCell.configure(with: track, isCurrent: track.id == currentTrack?.id)
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if showingHistory {
            guard historyItems.indices.contains(indexPath.row) else { return }
            searchBar.text = historyItems[indexPath.row]
            searchBarSearchButtonClicked(searchBar)
            return
        }
        guard tracks.indices.contains(indexPath.row) else { return }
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


// MARK: - Dedicated Now Playing screen

private final class LaneNowPlayingViewController: UIViewController {
    private let track: Track
    private let audioPlayer: AudioPlayer
    private let artwork = UIImageView()
    private let titleText = UILabel()
    private let artistText = UILabel()
    private let slider = UISlider()
    private let timeText = UILabel()
    private let durationText = UILabel()
    private let playButton = UIButton(type: .system)
    private var timer: Timer?
    private var seeking = false

    init(track: Track, audioPlayer: AudioPlayer) {
        self.track = track
        self.audioPlayer = audioPlayer
        super.init(nibName: nil, bundle: nil)
        title = "Сейчас играет"
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(white: 0.025, alpha: 1)
        navigationController?.navigationBar.barStyle = .black
        navigationController?.navigationBar.barTintColor = UIColor(white: 0.025, alpha: 1)
        navigationController?.navigationBar.isTranslucent = false
        artwork.backgroundColor = UIColor(white: 0.10, alpha: 1)
        artwork.contentMode = .scaleAspectFit
        artwork.clipsToBounds = true
        artwork.layer.cornerRadius = 8
        artwork.layer.borderWidth = 0.5
        artwork.layer.borderColor = UIColor(white: 0.22, alpha: 1).cgColor
        artwork.translatesAutoresizingMaskIntoConstraints = false
        titleText.text = track.title
        titleText.font = .systemFont(ofSize: 21, weight: .semibold)
        titleText.textColor = .white
        titleText.textAlignment = .center
        titleText.numberOfLines = 2
        titleText.translatesAutoresizingMaskIntoConstraints = false
        artistText.text = track.artist
        artistText.textColor = UIColor(white: 0.68, alpha: 1)
        artistText.font = .systemFont(ofSize: 15, weight: .regular)
        artistText.textAlignment = .center
        artistText.translatesAutoresizingMaskIntoConstraints = false
        slider.minimumValue = 0
        slider.maximumValue = 1
        slider.minimumTrackTintColor = .white
        slider.maximumTrackTintColor = UIColor(white: 0.32, alpha: 1)
        slider.thumbTintColor = .white
        slider.addTarget(self, action: #selector(startSeeking), for: .touchDown)
        slider.addTarget(self, action: #selector(changeSeeking), for: .valueChanged)
        slider.addTarget(self, action: #selector(endSeeking), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        slider.translatesAutoresizingMaskIntoConstraints = false
        [timeText, durationText].forEach {
            $0.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
            $0.textColor = UIColor(white: 0.68, alpha: 1)
            $0.translatesAutoresizingMaskIntoConstraints = false
        }
        timeText.text = "0:00"
        durationText.text = "0:00"
        durationText.textAlignment = .right
        playButton.titleLabel?.font = .systemFont(ofSize: 34, weight: .medium)
        playButton.tintColor = .black
        playButton.backgroundColor = .white
        playButton.layer.cornerRadius = 34
        playButton.clipsToBounds = true
        playButton.widthAnchor.constraint(equalToConstant: 68).isActive = true
        playButton.heightAnchor.constraint(equalToConstant: 68).isActive = true
        playButton.addTarget(self, action: #selector(togglePlayback), for: .touchUpInside)
        playButton.translatesAutoresizingMaskIntoConstraints = false
        [artwork, titleText, artistText, slider, timeText, durationText, playButton].forEach { view.addSubview($0) }

        let artSize = min(UIScreen.main.bounds.width - 56, 310)
        NSLayoutConstraint.activate([
            artwork.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 22),
            artwork.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            artwork.widthAnchor.constraint(equalToConstant: artSize),
            artwork.heightAnchor.constraint(equalTo: artwork.widthAnchor),
            titleText.topAnchor.constraint(equalTo: artwork.bottomAnchor, constant: 22),
            titleText.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            titleText.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            artistText.topAnchor.constraint(equalTo: titleText.bottomAnchor, constant: 7),
            artistText.leadingAnchor.constraint(equalTo: titleText.leadingAnchor),
            artistText.trailingAnchor.constraint(equalTo: titleText.trailingAnchor),
            slider.topAnchor.constraint(equalTo: artistText.bottomAnchor, constant: 24),
            slider.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            slider.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),
            timeText.topAnchor.constraint(equalTo: slider.bottomAnchor, constant: 2),
            timeText.leadingAnchor.constraint(equalTo: slider.leadingAnchor),
            durationText.topAnchor.constraint(equalTo: slider.bottomAnchor, constant: 2),
            durationText.trailingAnchor.constraint(equalTo: slider.trailingAnchor),
            playButton.topAnchor.constraint(equalTo: timeText.bottomAnchor, constant: 24),
            playButton.centerXAnchor.constraint(equalTo: view.centerXAnchor)
        ])
        if let url = track.artworkURL {
            ImageLoader.shared.load(url) { [weak self] image in self?.artwork.image = image }
        }
        updatePlaybackUI()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        timer = Timer.scheduledTimer(timeInterval: 0.4, target: self, selector: #selector(updatePlaybackUI), userInfo: nil, repeats: true)
    }
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        timer?.invalidate()
        timer = nil
    }
    @objc private func togglePlayback() {
        guard let url = track.streamURL else { return }
        audioPlayer.toggle(url: url)
        updatePlaybackUI()
    }
    @objc private func startSeeking() { seeking = true }
    @objc private func changeSeeking() { timeText.text = format(Double(slider.value)) }
    @objc private func endSeeking() {
        audioPlayer.seek(to: Double(slider.value))
        seeking = false
    }
    @objc private func updatePlaybackUI() {
        let current = audioPlayer.currentTime
        let rawTotal = audioPlayer.duration
        let total = (rawTotal.isFinite && rawTotal > 0) ? rawTotal : 1
        slider.maximumValue = Float(total)
        if !seeking { slider.value = Float(min(current, total)) }
        timeText.text = format(current)
        durationText.text = format(total)
        playButton.setTitle(audioPlayer.isPlaying ? "❚❚" : "▶", for: .normal)
    }
    private func format(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let value = Int(seconds)
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}

// MARK: - Simple in-app browser

private final class LaneBrowserViewController: UIViewController, WKNavigationDelegate, UITextFieldDelegate {
    private let address = UITextField()
    private let web = WKWebView(frame: .zero)
    private let progress = UIProgressView(progressViewStyle: .default)
    private var observation: NSKeyValueObservation?
    private let lastURLKey = "LaneLite.browser.lastURL.v1"

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Браузер"
        view.backgroundColor = UIColor(white: 0.025, alpha: 1)
        navigationController?.navigationBar.barStyle = .black
        navigationController?.navigationBar.barTintColor = UIColor(white: 0.025, alpha: 1)
        navigationController?.navigationBar.isTranslucent = false
        address.textColor = .white
        address.backgroundColor = UIColor(white: 0.12, alpha: 1)
        address.borderStyle = .roundedRect
        address.layer.cornerRadius = 10
        address.layer.borderWidth = 0.5
        address.layer.borderColor = UIColor(white: 0.25, alpha: 1).cgColor
        address.clipsToBounds = true
        address.placeholder = "Адрес сайта или поисковый запрос"
        address.autocapitalizationType = .none
        address.autocorrectionType = .no
        address.keyboardType = .URL
        address.returnKeyType = .go
        address.delegate = self
        address.translatesAutoresizingMaskIntoConstraints = false
        web.navigationDelegate = self
        web.translatesAutoresizingMaskIntoConstraints = false
        progress.progressTintColor = .white
        progress.trackTintColor = UIColor(white: 0.16, alpha: 1)
        progress.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(address)
        view.addSubview(progress)
        view.addSubview(web)
        NSLayoutConstraint.activate([
            address.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            address.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            address.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
            address.heightAnchor.constraint(equalToConstant: 36),
            progress.topAnchor.constraint(equalTo: address.bottomAnchor, constant: 5),
            progress.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            progress.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            web.topAnchor.constraint(equalTo: progress.bottomAnchor, constant: 4),
            web.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            web.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        observation = web.observe(\.estimatedProgress, options: [.new]) { [weak self] webView, _ in
            self?.progress.progress = Float(webView.estimatedProgress)
            self?.progress.isHidden = webView.estimatedProgress >= 1
        }
        if let saved = UserDefaults.standard.string(forKey: lastURLKey), let url = URL(string: saved) {
            address.text = saved
            web.load(URLRequest(url: url))
        } else {
            address.text = ""
            web.loadHTMLString("<html><body style='background:#090909;color:#fff;font-family:-apple-system;text-align:center;padding-top:35vh'><h2>Lane Lite</h2><p>Введите адрес сайта или поисковый запрос</p></body></html>", baseURL: nil)
        }
    }
    deinit { observation?.invalidate() }
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        load(textField.text ?? "")
        textField.resignFirstResponder()
        return true
    }
    private func load(_ value: String) {
        let query = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        let url: URL
        if let parsed = URL(string: query), let scheme = parsed.scheme?.lowercased(),
           (scheme == "https" || scheme == "http"), parsed.host != nil {
            url = parsed
        } else if query.contains(".") && !query.contains(" "),
                  let guessed = URL(string: "https://" + query) ?? URL(string: "https://" + (query.addingPercentEncoding(withAllowedCharacters: .urlHostAllowed) ?? query)) {
            url = guessed
        } else {
            var components = URLComponents(string: "https://www.google.com/search")
            components?.queryItems = [URLQueryItem(name: "q", value: query)]
            guard let result = components?.url else { return }
            url = result
        }
        address.text = url.absoluteString
        UserDefaults.standard.set(url.absoluteString, forKey: lastURLKey)
        web.load(URLRequest(url: url))
    }
}
