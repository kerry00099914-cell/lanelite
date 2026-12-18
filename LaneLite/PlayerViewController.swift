import UIKit
import WebKit

final class PlayerViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UISearchBarDelegate {
    private enum Tab: Int {
        case home = 0
        case search = 1
        case favorites = 2
        case history = 3
    }

    private let service: MusicService = CombinedMusicService()
    private let audioPlayer = AudioPlayer()
    private let libraryStore = LibraryStore()
    private let recentStore = RecentStore()
    private let settings = PlaybackSettings.shared
    private var currentTab: Tab = .home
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
    private let tabBar = LaneTabBar(frame: .zero)

    private var searchHeight: NSLayoutConstraint!
    private var tableToPanel: NSLayoutConstraint!
    private var tableToTab: NSLayoutConstraint!

    private var tracks: [Track] = []
    private var searchResults: [Track] = []
    private var recents: [Track] = []
    private var popular: [Track] = []
    private var popularLoading = false
    private var queue: [Track] = []
    private var queueIndex = 0
    private var playedStack: [Int] = []
    private var currentTrack: Track?
    private var isScrubbing = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Lane Lite"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            image: LaneTheme.globeIcon, style: .plain,
            target: self, action: #selector(openBrowser))
        navigationItem.rightBarButtonItem?.accessibilityLabel = "Браузер"
        navigationItem.leftBarButtonItem = UIBarButtonItem(
            title: "☆", style: .plain,
            target: self, action: #selector(toggleCurrentFavorite))
        let starAttributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 26),
            .foregroundColor: UIColor.white
        ]
        navigationItem.leftBarButtonItem?.setTitleTextAttributes(starAttributes, for: .normal)
        navigationItem.leftBarButtonItem?.setTitleTextAttributes(starAttributes, for: .highlighted)
        view.backgroundColor = LaneTheme.background
        if let bar = navigationController?.navigationBar {
            bar.barStyle = .black
            bar.tintColor = .white
            bar.isTranslucent = false
            bar.barTintColor = LaneTheme.background
            bar.setBackgroundImage(UIImage(), for: .default)
            bar.shadowImage = UIImage()
            bar.titleTextAttributes = [.foregroundColor: UIColor.white]
            bar.prefersLargeTitles = true
            bar.largeTitleTextAttributes = [
                .foregroundColor: UIColor.white,
                .font: UIFont.systemFont(ofSize: 32, weight: .bold)
            ]
        }
        navigationItem.largeTitleDisplayMode = .always
        configureViews()
        bindPlayer()
        historyItems = UserDefaults.standard.stringArray(forKey: historyKey) ?? []
        loadPopular()
        selectTab(.home)
    }

    // MARK: - Setup

    private func bindPlayer() {
        audioPlayer.onPlaybackChanged = { [weak self] playing in
            if let button = self?.playButton {
                LaneTheme.setPlaying(button, playing: playing, large: false)
            }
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
        audioPlayer.onFinished = { [weak self] in self?.trackFinished() }
        audioPlayer.onNext = { [weak self] in self?.playNext() }
        audioPlayer.onPrevious = { [weak self] in self?.playPrevious() }
    }

    private func configureViews() {
        searchBar.placeholder = "Поиск музыки"
        searchBar.barStyle = .black
        searchBar.tintColor = .white
        searchBar.searchBarStyle = .minimal
        searchBar.backgroundColor = LaneTheme.background
        searchBar.backgroundImage = UIImage()
        searchBar.setSearchFieldBackgroundImage(
            LaneTheme.roundedImage(color: LaneTheme.surface, height: 38, radius: 12), for: .normal)
        searchBar.searchTextPositionAdjustment = UIOffset(horizontal: 4, vertical: 0)
        searchBar.delegate = self
        searchBar.autocapitalizationType = .none
        searchBar.translatesAutoresizingMaskIntoConstraints = false

        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = 68
        tableView.backgroundColor = LaneTheme.background
        tableView.separatorStyle = .none
        tableView.tableFooterView = UIView()
        tableView.indicatorStyle = .white
        tableView.keyboardDismissMode = .onDrag
        tableView.register(TrackCell.self, forCellReuseIdentifier: TrackCell.reuseId)
        tableView.register(RecentStripCell.self, forCellReuseIdentifier: RecentStripCell.reuseId)
        tableView.translatesAutoresizingMaskIntoConstraints = false

        panel.backgroundColor = LaneTheme.surface
        panel.layer.cornerRadius = 24
        panel.layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        panel.isHidden = true
        panel.translatesAutoresizingMaskIntoConstraints = false

        slider.minimumValue = 0
        slider.maximumValue = 1
        LaneTheme.styleSlider(slider)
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
        titleLabel.font = UIFont.systemFont(ofSize: 18, weight: .bold)
        titleLabel.textAlignment = .center
        titleLabel.isUserInteractionEnabled = true
        titleLabel.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(openNowPlaying)))
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        artistLabel.text = "Найдите трек и нажмите на него"
        artistLabel.textColor = UIColor(white: 0.68, alpha: 1)
        artistLabel.font = UIFont.systemFont(ofSize: 14)
        artistLabel.textAlignment = .center
        artistLabel.isUserInteractionEnabled = true
        artistLabel.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(openNowPlaying)))
        artistLabel.translatesAutoresizingMaskIntoConstraints = false

        prevButton.setImage(LaneTheme.previousIcon, for: .normal)
        nextButton.setImage(LaneTheme.nextIcon, for: .normal)
        [prevButton, nextButton].forEach {
            $0.tintColor = .white
            $0.contentEdgeInsets = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        }
        LaneTheme.stylePlayButton(playButton, diameter: 56)
        LaneTheme.setPlaying(playButton, playing: false, large: false)
        prevButton.addTarget(self, action: #selector(prevTapped), for: .touchUpInside)
        playButton.addTarget(self, action: #selector(playTapped), for: .touchUpInside)
        nextButton.addTarget(self, action: #selector(nextTapped), for: .touchUpInside)

        let controls = UIStackView(arrangedSubviews: [prevButton, playButton, nextButton])
        controls.axis = .horizontal
        controls.spacing = 34
        controls.alignment = .center
        controls.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.text = "Ищите музыку в Internet Archive и iTunes"
        statusLabel.font = UIFont.systemFont(ofSize: 12)
        statusLabel.textColor = UIColor(white: 0.68, alpha: 1)
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 1
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        tabBar.onSelect = { [weak self] index in
            guard let tab = Tab(rawValue: index) else { return }
            Haptics.select()
            self?.selectTab(tab)
        }
        tabBar.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(searchBar)
        view.addSubview(statusLabel)
        view.addSubview(tableView)
        view.addSubview(panel)
        view.addSubview(tabBar)
        [slider, elapsedLabel, durationLabel, titleLabel, artistLabel, controls].forEach {
            panel.addSubview($0)
        }

        searchHeight = searchBar.heightAnchor.constraint(equalToConstant: 56)
        tableToPanel = tableView.bottomAnchor.constraint(equalTo: panel.topAnchor)
        tableToTab = tableView.bottomAnchor.constraint(equalTo: tabBar.topAnchor)

        NSLayoutConstraint.activate([
            searchBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            searchBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            searchBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            searchHeight,

            statusLabel.topAnchor.constraint(equalTo: searchBar.bottomAnchor),
            statusLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            statusLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            statusLabel.heightAnchor.constraint(equalToConstant: 20),

            tableView.topAnchor.constraint(equalTo: statusLabel.bottomAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableToTab,

            tabBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tabBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tabBar.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            panel.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            panel.bottomAnchor.constraint(equalTo: tabBar.topAnchor),

            slider.topAnchor.constraint(equalTo: panel.topAnchor, constant: 20),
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

            controls.topAnchor.constraint(equalTo: artistLabel.bottomAnchor, constant: 10),
            controls.centerXAnchor.constraint(equalTo: panel.centerXAnchor),
            controls.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -12)
        ])
    }

    // MARK: - Tabs

    private func setSearchVisible(_ visible: Bool) {
        searchBar.isHidden = !visible
        searchHeight.constant = visible ? 56 : 0
    }

    private func showPanelIfNeeded() {
        guard panel.isHidden else { return }
        panel.isHidden = false
        NSLayoutConstraint.deactivate([tableToTab])
        NSLayoutConstraint.activate([tableToPanel])
        view.layoutIfNeeded()
    }

    private func selectTab(_ tab: Tab) {
        currentTab = tab
        tabBar.select(tab.rawValue)
        searchBar.resignFirstResponder()

        switch tab {
        case .home:
            title = "Lane Lite"
            setSearchVisible(false)
            showingLibrary = false
            showingHistory = false
            tracks = []
            recents = recentStore.all()
            statusLabel.text = ""
            if popular.isEmpty { loadPopular() }
        case .search:
            title = "Поиск"
            setSearchVisible(true)
            showingLibrary = false
            if (searchBar.text ?? "").isEmpty || searchResults.isEmpty {
                showSearchHistory()
            } else {
                showingHistory = false
                tracks = searchResults
                statusLabel.text = "Найдено: \(searchResults.count)"
            }
        case .favorites:
            title = "Избранное"
            setSearchVisible(false)
            showingHistory = false
            showingLibrary = true
            tracks = libraryStore.allTracks()
            statusLabel.text = tracks.isEmpty ? "В избранном пока пусто" : "Сохранённые треки"
        case .history:
            title = "История"
            setSearchVisible(false)
            showingHistory = false
            showingLibrary = false
            tracks = recentStore.all()
            statusLabel.text = tracks.isEmpty ? "История прослушивания пуста" : "Недавно слушали"
        }
        tableView.reloadData()
        tableView.setContentOffset(.zero, animated: false)
    }

    private func loadPopular() {
        guard !popularLoading else { return }
        popularLoading = true
        let seeds = ["Imagine Dragons", "Linkin Park", "Billie Eilish", "The Weeknd", "Arctic Monkeys",
                     "Coldplay", "Daft Punk", "Radiohead", "Nirvana", "New Order"]
        let group = DispatchGroup()
        let lock = NSLock()
        var found: [Int: Track] = [:]

        for (index, seed) in seeds.enumerated() {
            group.enter()
            ITunesMusicService().searchTracks(query: seed) { result in
                if case .success(let list) = result,
                   let first = list.first(where: { $0.streamURL != nil }) {
                    lock.lock()
                    found[index] = first
                    lock.unlock()
                }
                group.leave()
            }
        }

        group.notify(queue: .main) { [weak self] in
            guard let self = self else { return }
            self.popularLoading = false
            self.popular = seeds.indices.compactMap { found[$0] }
            if self.currentTab == .home {
                self.tableView.reloadData()
            }
        }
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
                    self.searchResults = found
                    self.statusLabel.text = found.isEmpty ? "Ничего не найдено" : "Найдено: \(found.count)"
                    if self.currentTab == .search {
                        self.showingHistory = false
                        self.tracks = found
                        self.tableView.reloadData()
                        if !found.isEmpty {
                            self.tableView.setContentOffset(.zero, animated: false)
                        }
                    }
                case .failure(let error):
                    self.statusLabel.text = error.localizedDescription
                }
            }
        }
    }

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        if searchText.isEmpty && currentTab == .search {
            showSearchHistory()
        }
    }

    // MARK: - Browser, history, now playing

    @objc private func openBrowser() {
        Haptics.tap()
        navigationController?.pushViewController(LaneBrowserViewController(), animated: true)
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
        statusLabel.text = historyItems.isEmpty ? "История поиска пока пуста" : "Нажмите запрос, чтобы повторить поиск"
        tableView.reloadData()
    }

    @objc private func openNowPlaying() {
        showNowPlaying()
    }

    private func showNowPlaying() {
        guard let track = currentTrack else {
            statusLabel.text = "Сначала выберите трек"
            return
        }
        Haptics.tap()
        let screen = LaneNowPlayingViewController(track: track, audioPlayer: audioPlayer)
        screen.trackProvider = { [weak self] in self?.currentTrack }
        screen.onNext = { [weak self] in self?.playNext() }
        screen.onPrevious = { [weak self] in self?.playPrevious() }
        navigationController?.pushViewController(screen, animated: true)
    }

    // MARK: - Favorites

    @objc private func toggleCurrentFavorite() {
        guard let track = currentTrack else {
            statusLabel.text = "Сначала выберите трек"
            return
        }
        Haptics.firm()
        libraryStore.toggle(track)
        let saved = libraryStore.contains(track)
        navigationItem.leftBarButtonItem?.title = saved ? "★" : "☆"
        statusLabel.text = saved ? "Добавлено в избранное" : "Удалено из избранного"
        if currentTab == .favorites {
            tracks = libraryStore.allTracks()
            tableView.reloadData()
        }
    }

    // MARK: - Table

    func numberOfSections(in tableView: UITableView) -> Int {
        return currentTab == .home ? 2 : 1
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        if currentTab == .home {
            return section == 0 ? 1 : popular.count
        }
        return showingHistory ? historyItems.count : tracks.count
    }

    func tableView(_ tableView: UITableView, heightForRowAt indexPath: IndexPath) -> CGFloat {
        if currentTab == .home && indexPath.section == 0 { return 172 }
        return 68
    }

    func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
        guard currentTab == .home else { return nil }
        return LaneTheme.sectionHeader(section == 0 ? "Недавно слушали" : "Популярное")
    }

    func tableView(_ tableView: UITableView, heightForHeaderInSection section: Int) -> CGFloat {
        return currentTab == .home ? 44 : CGFloat.leastNormalMagnitude
    }

    func tableView(_ tableView: UITableView, heightForFooterInSection section: Int) -> CGFloat {
        return CGFloat.leastNormalMagnitude
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        if currentTab == .home {
            if indexPath.section == 0 {
                let cell = tableView.dequeueReusableCell(withIdentifier: RecentStripCell.reuseId, for: indexPath)
                if let strip = cell as? RecentStripCell {
                    strip.configure(tracks: recents) { [weak self] track in
                        guard let self = self else { return }
                        self.startPlaying(track, in: self.recents)
                    }
                }
                return cell
            }
            let cell = tableView.dequeueReusableCell(withIdentifier: TrackCell.reuseId, for: indexPath)
            if let trackCell = cell as? TrackCell, popular.indices.contains(indexPath.row) {
                let track = popular[indexPath.row]
                trackCell.configure(with: track, isCurrent: track.id == currentTrack?.id)
            }
            return cell
        }
        if showingHistory {
            let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
            cell.backgroundColor = LaneTheme.background
            cell.imageView?.image = LaneTheme.clockIcon
            cell.imageView?.tintColor = LaneTheme.secondaryText
            cell.textLabel?.font = UIFont.systemFont(ofSize: 16, weight: .medium)
            cell.textLabel?.textColor = .white
            cell.detailTextLabel?.font = UIFont.systemFont(ofSize: 12)
            cell.detailTextLabel?.textColor = LaneTheme.secondaryText
            let pressed = UIView()
            pressed.backgroundColor = LaneTheme.surface
            cell.selectedBackgroundView = pressed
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
        if currentTab == .home {
            guard indexPath.section == 1, popular.indices.contains(indexPath.row) else { return }
            Haptics.tap()
            let track = popular[indexPath.row]
            if track.id == currentTrack?.id, let url = track.streamURL {
                audioPlayer.toggle(url: url)
                return
            }
            startPlaying(track, in: popular)
            return
        }
        if showingHistory {
            guard historyItems.indices.contains(indexPath.row) else { return }
            Haptics.tap()
            searchBar.text = historyItems[indexPath.row]
            searchBarSearchButtonClicked(searchBar)
            return
        }
        guard tracks.indices.contains(indexPath.row) else { return }
        Haptics.tap()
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
        playedStack = []
        playQueueItem()
    }

    private func playQueueItem() {
        guard queue.indices.contains(queueIndex),
              let url = queue[queueIndex].streamURL else { return }
        let track = queue[queueIndex]
        currentTrack = track
        recentStore.add(track)
        if currentTab == .home {
            recents = recentStore.all()
        }
        showPanelIfNeeded()
        titleLabel.text = track.title
        artistLabel.text = track.artist
        navigationItem.leftBarButtonItem?.title = libraryStore.contains(track) ? "★" : "☆"
        statusLabel.text = ""
        slider.value = 0
        elapsedLabel.text = "0:00"
        audioPlayer.play(url: url, title: track.title, artist: track.artist)
        tableView.reloadData()
    }

    private func trackFinished() {
        if settings.repeatMode == .one {
            playQueueItem()
            return
        }
        playNext(auto: true)
    }

    private func playNext(auto: Bool = false) {
        guard !queue.isEmpty else { return }
        if settings.shuffle && queue.count > 1 {
            var next = Int(arc4random_uniform(UInt32(queue.count)))
            while next == queueIndex {
                next = Int(arc4random_uniform(UInt32(queue.count)))
            }
            playedStack.append(queueIndex)
            if playedStack.count > 100 { playedStack.removeFirst() }
            queueIndex = next
            playQueueItem()
            return
        }
        if queueIndex + 1 < queue.count {
            queueIndex += 1
            playQueueItem()
        } else if settings.repeatMode == .all {
            queueIndex = 0
            playQueueItem()
        }
    }

    private func playPrevious() {
        if settings.shuffle, let previous = playedStack.popLast(), queue.indices.contains(previous) {
            queueIndex = previous
            playQueueItem()
            return
        }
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
        Haptics.tap()
        audioPlayer.toggle(url: url)
    }

    @objc private func nextTapped() {
        Haptics.tap()
        playNext()
    }

    @objc private func prevTapped() {
        Haptics.tap()
        playPrevious()
    }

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
    private var track: Track
    private let audioPlayer: AudioPlayer
    private let settings = PlaybackSettings.shared
    var trackProvider: (() -> Track?)?
    var onNext: (() -> Void)?
    var onPrevious: (() -> Void)?

    private let artwork = UIImageView()
    private let titleText = UILabel()
    private let artistText = UILabel()
    private let slider = UISlider()
    private let timeText = UILabel()
    private let durationText = UILabel()
    private let playButton = UIButton(type: .system)
    private let prevButton = UIButton(type: .system)
    private let nextButton = UIButton(type: .system)
    private let shuffleButton = UIButton(type: .system)
    private let repeatButton = UIButton(type: .system)
    private var timer: Timer?
    private var seeking = false

    init(track: Track, audioPlayer: AudioPlayer) {
        self.track = track
        self.audioPlayer = audioPlayer
        super.init(nibName: nil, bundle: nil)
        title = "Сейчас играет"
        navigationItem.largeTitleDisplayMode = .never
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = LaneTheme.background
        artwork.backgroundColor = LaneTheme.surface
        artwork.contentMode = .scaleAspectFill
        artwork.clipsToBounds = true
        artwork.layer.cornerRadius = 20
        artwork.translatesAutoresizingMaskIntoConstraints = false
        titleText.text = track.title
        titleText.font = .systemFont(ofSize: 24, weight: .bold)
        titleText.textColor = .white
        titleText.textAlignment = .center
        titleText.numberOfLines = 2
        titleText.translatesAutoresizingMaskIntoConstraints = false
        artistText.text = track.artist
        artistText.textColor = UIColor(white: 0.68, alpha: 1)
        artistText.font = .systemFont(ofSize: 17)
        artistText.textAlignment = .center
        artistText.translatesAutoresizingMaskIntoConstraints = false
        slider.minimumValue = 0
        slider.maximumValue = 1
        LaneTheme.styleSlider(slider)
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

        LaneTheme.stylePlayButton(playButton, diameter: 76)
        playButton.addTarget(self, action: #selector(togglePlayback), for: .touchUpInside)

        prevButton.setImage(LaneTheme.previousIcon, for: .normal)
        nextButton.setImage(LaneTheme.nextIcon, for: .normal)
        shuffleButton.setImage(LaneTheme.shuffleIcon, for: .normal)
        [prevButton, nextButton, shuffleButton, repeatButton].forEach {
            $0.tintColor = .white
            $0.contentEdgeInsets = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        }
        prevButton.addTarget(self, action: #selector(previousTapped), for: .touchUpInside)
        nextButton.addTarget(self, action: #selector(nextTapped), for: .touchUpInside)
        shuffleButton.addTarget(self, action: #selector(shuffleTapped), for: .touchUpInside)
        repeatButton.addTarget(self, action: #selector(repeatTapped), for: .touchUpInside)

        let controls = UIStackView(arrangedSubviews: [shuffleButton, prevButton, playButton, nextButton, repeatButton])
        controls.axis = .horizontal
        controls.spacing = 12
        controls.alignment = .center
        controls.translatesAutoresizingMaskIntoConstraints = false

        [artwork, titleText, artistText, slider, timeText, durationText, controls].forEach { view.addSubview($0) }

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
            controls.topAnchor.constraint(equalTo: timeText.bottomAnchor, constant: 20),
            controls.centerXAnchor.constraint(equalTo: view.centerXAnchor)
        ])
        loadArtwork()
        updateModeButtons()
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

    private func loadArtwork() {
        artwork.image = nil
        if let url = track.artworkURL {
            ImageLoader.shared.load(url) { [weak self] image in self?.artwork.image = image }
        }
    }

    private func updateModeButtons() {
        let dim = UIColor(white: 1, alpha: 0.38)
        shuffleButton.tintColor = settings.shuffle ? .white : dim
        repeatButton.setImage(settings.repeatMode == .one ? LaneTheme.repeatOneIcon : LaneTheme.repeatIcon, for: .normal)
        repeatButton.tintColor = settings.repeatMode == .off ? dim : .white
    }

    @objc private func shuffleTapped() {
        Haptics.firm()
        settings.shuffle = !settings.shuffle
        updateModeButtons()
    }
    @objc private func repeatTapped() {
        Haptics.firm()
        settings.cycleRepeat()
        updateModeButtons()
    }
    @objc private func previousTapped() {
        Haptics.tap()
        onPrevious?()
    }
    @objc private func nextTapped() {
        Haptics.tap()
        onNext?()
    }
    @objc private func togglePlayback() {
        guard let url = track.streamURL else { return }
        Haptics.tap()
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
        if let latest = trackProvider?(), latest.id != track.id {
            track = latest
            titleText.text = latest.title
            artistText.text = latest.artist
            loadArtwork()
        }
        let current = audioPlayer.currentTime
        let rawTotal = audioPlayer.duration
        let total = (rawTotal.isFinite && rawTotal > 0) ? rawTotal : 1
        slider.maximumValue = Float(total)
        if !seeking { slider.value = Float(min(current, total)) }
        timeText.text = format(current)
        durationText.text = format(total)
        LaneTheme.setPlaying(playButton, playing: audioPlayer.isPlaying, large: true)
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
        navigationItem.largeTitleDisplayMode = .never
        view.backgroundColor = LaneTheme.background
        address.textColor = .white
        address.backgroundColor = LaneTheme.surface
        address.borderStyle = .none
        address.layer.cornerRadius = 12
        address.clipsToBounds = true
        address.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
        address.leftViewMode = .always
        address.clearButtonMode = .whileEditing
        address.attributedPlaceholder = NSAttributedString(
            string: "Адрес сайта или поисковый запрос",
            attributes: [.foregroundColor: LaneTheme.secondaryText])
        address.autocapitalizationType = .none
        address.autocorrectionType = .no
        address.keyboardType = .URL
        address.returnKeyType = .go
        address.delegate = self
        address.translatesAutoresizingMaskIntoConstraints = false
        web.navigationDelegate = self
        web.isOpaque = false
        web.backgroundColor = LaneTheme.background
        web.scrollView.backgroundColor = LaneTheme.background
        web.translatesAutoresizingMaskIntoConstraints = false
        progress.progressTintColor = .white
        progress.trackTintColor = LaneTheme.surface
        progress.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(address)
        view.addSubview(progress)
        view.addSubview(web)
        NSLayoutConstraint.activate([
            address.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            address.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 10),
            address.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -10),
            address.heightAnchor.constraint(equalToConstant: 40),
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
            web.loadHTMLString("<html><body style='background:#000;color:#fff;font-family:-apple-system;text-align:center;padding-top:35vh'><h2>Lane Lite</h2><p>Введите адрес сайта или поисковый запрос</p></body></html>", baseURL: nil)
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
