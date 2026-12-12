import UIKit

final class PaperPickerController: UITableViewController, UISearchBarDelegate {
    private let folder: Folder
    private let papers: [PaperEntry]
    private let current: String
    private var visible: [PaperEntry]
    private var filtering: Task<Void, Never>?
    private let search = UISearchBar()
    var onPick: ((String) -> Void)?
    var onLibrary: (() -> Void)?

    init(folder: Folder, papers: [PaperEntry], current: String) {
        self.folder = folder
        self.papers = papers
        self.current = current
        self.visible = papers
        super.init(style: .plain)
    }

    required init?(coder: NSCoder) { fatalError() }
    deinit { filtering?.cancel() }

    override func viewDidLoad() {
        super.viewDidLoad()
        search.placeholder = "Search by filename"
        search.delegate = self
        search.autocapitalizationType = .none
        search.autocorrectionType = .no
        search.searchTextField.accessibilityIdentifier = "Jump filename search"
        navigationItem.titleView = search
        navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .close, primaryAction: UIAction { [weak self] _ in
            self?.dismiss(animated: true)
        })
        let library = UIBarButtonItem(image: UIImage(systemName: "folder"), primaryAction: UIAction { [weak self] _ in
            guard let self else { return }
            self.dismiss(animated: true, completion: self.onLibrary)
        })
        library.accessibilityLabel = "Open library"
        navigationItem.rightBarButtonItem = library
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "jumpPaper")
        tableView.keyboardDismissMode = .onDrag
        tableView.accessibilityIdentifier = "PDF jump list"
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if let row = visible.firstIndex(where: { $0.name == current }) {
            tableView.scrollToRow(at: IndexPath(row: row, section: 0), at: .middle, animated: false)
        }
    }

    func searchBar(_ searchBar: UISearchBar, textDidChange searchText: String) {
        filtering?.cancel()
        filtering = PaperEntry.filter(papers, filename: searchText) { [weak self] matches in
            guard let self else { return }
            self.visible = matches
            self.tableView.reloadData()
            if matches.isEmpty {
                self.contentUnavailableConfiguration = UIContentUnavailableConfiguration.search()
            } else {
                self.contentUnavailableConfiguration = nil
                self.tableView.scrollToRow(at: IndexPath(row: 0, section: 0), at: .top, animated: false)
            }
        }
    }

    func searchBarSearchButtonClicked(_ searchBar: UISearchBar) { searchBar.resignFirstResponder() }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { visible.count }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "jumpPaper", for: indexPath)
        let name = visible[indexPath.row].name
        cell.configurePaperRow(cell.defaultContentConfiguration(), filename: name,
                               tags: folder.tagsByFilename[name] ?? [], current: name == current)
        cell.accessoryType = name == current ? .checkmark : .none
        return cell
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        let name = visible[indexPath.row].name
        dismiss(animated: true) { [onPick] in onPick?(name) }
    }
}

extension UITableViewCell {
    private static let tagPalette: [UIColor] = [.tertiaryLabel, .systemGray, .systemGreen, .systemPurple,
                                                .systemBlue, .systemYellow, .systemRed, .systemOrange]
    private static let defaultTagColors = ["gray": 1, "grey": 1, "green": 2, "purple": 3,
                                           "blue": 4, "yellow": 5, "red": 6, "orange": 7]

    private static func tagTint(_ tag: String, name: String, paletteIndex: Int?) -> UIColor {
        // Shared folders can contain "Red\n1". Match the reader button and red-only filter.
        if FinderTags.isRed(tag) { return .systemRed }
        guard let index = paletteIndex ?? defaultTagColors[name.lowercased()],
              tagPalette.indices.contains(index) else { return .tertiaryLabel }
        return tagPalette[index]
    }

    func configurePaperRow(_ base: UIListContentConfiguration, filename: String, tags: [String], current: Bool = false) {
        var content = base
        let stem = (filename as NSString).deletingPathExtension
        content.text = stem
        content.textProperties.numberOfLines = 0
        var spoken = current ? ["Currently reading"] : []
        if !tags.isEmpty {
            let title = NSMutableAttributedString(string: stem)
            let font = UIFont.preferredFont(forTextStyle: .footnote)
            var names = [String]()
            for tag in tags {
                let parts = tag.components(separatedBy: "\n")
                guard let name = parts.first, !name.isEmpty else { continue }
                let index = parts.dropFirst().first.flatMap(Int.init)
                let tint = Self.tagTint(tag, name: name, paletteIndex: index)
                title.append(NSAttributedString(string: names.isEmpty ? "  ●" : " ●",
                                                attributes: [.foregroundColor: tint, .font: font]))
                names.append(name)
            }
            content.attributedText = title
            if !names.isEmpty { spoken.append("Tags: " + names.joined(separator: ", ")) }
        }
        contentConfiguration = content
        accessibilityIdentifier = filename
        accessibilityLabel = tags.isEmpty ? nil : [stem, content.secondaryText].compactMap { $0 }.joined(separator: ", ")
        accessibilityValue = spoken.isEmpty ? nil : spoken.joined(separator: ". ")
    }
}
