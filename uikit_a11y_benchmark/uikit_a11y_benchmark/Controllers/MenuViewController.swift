import UIKit

final class MenuViewController: UIViewController {

    struct Destination {
        let title: String
        let subtitle: String
        let makeViewController: @MainActor () -> UIViewController
    }

    private static let cellReuseIdentifier = "MenuDestinationCell"

    private let tableView = UITableView(frame: .zero, style: .insetGrouped)

    private let destinations: [Destination] = [
        Destination(
            title: "Scroll Baseline",
            subtitle: "100-cell table with deltaY/viewportHeight ratio & page scroll status",
            makeViewController: { ScrollBaselineViewController() }
        ),
        Destination(
            title: "Traversal Hierarchy",
            subtitle: "3x3 grid with headers, container ordering, stateful buttons, controls & mutation fixtures",
            makeViewController: { TraversalHierarchyViewController() }
        ),
        Destination(
            title: "Focus & Keyboard",
            subtitle: "Prefilled, secure, multiline & read-only fields, 25% slider, VO & FKA focus logs",
            makeViewController: { FocusKeyboardViewController() }
        ),
        Destination(
            title: "Modal Barrier",
            subtitle: "Background buttons & UISheetPresentationController modal barrier",
            makeViewController: { ModalBarrierViewController() }
        ),
        Destination(
            title: "Sliver Scroll",
            subtitle: "Collapsing large title, 60-row table, footer & floating button",
            makeViewController: { SliverScrollViewController() }
        ),
        // DIAGNOSTIC CONTROL, NOT A FIXTURE. No Flutter twin. Remove when done.
        Destination(
            title: "Control: stock table",
            subtitle: "UITableViewController, 100 default cells, nothing else. For isolating VoiceOver scroll-status behaviour.",
            makeViewController: { StockTableControlViewController(style: .plain) }
        ),
        Destination(
            title: "Control: hosted table",
            subtitle: "UITableView as a subview of a UIViewController; headerHeight / headerLabelCount toggles. Diagnostic.",
            makeViewController: { HostedTableControlViewController() }
        ),
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "UIKit A11y Benchmark"
        view.backgroundColor = .systemGroupedBackground

        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: Self.cellReuseIdentifier)
        view.addSubview(tableView)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }
}

// MARK: - UITableViewDataSource

extension MenuViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return destinations.count
    }

    /// Build identification for QA reports: iOS version, bundle version, and
    /// the benchmark commit if the build injected one (Info.plist key
    /// `BenchmarkCommit`). The Flutter twin shows the same three lines.
    func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        let commit = info["BenchmarkCommit"] as? String ?? "dev"
        return "iOS \(os)\napp \(version) (\(build))\nbenchmark commit: \(commit)"
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(
            withIdentifier: Self.cellReuseIdentifier,
            for: indexPath
        )
        let destination = destinations[indexPath.row]

        var content = cell.defaultContentConfiguration()
        content.text = destination.title
        content.secondaryText = destination.subtitle
        // Pin the fonts explicitly so both benchmark twins use identical metrics.
        content.textProperties.font = .preferredFont(forTextStyle: .body)
        content.secondaryTextProperties.font = .preferredFont(forTextStyle: .subheadline)
        content.secondaryTextProperties.color = .secondaryLabel
        cell.contentConfiguration = content
        cell.accessoryType = .disclosureIndicator
        return cell
    }
}

// MARK: - UITableViewDelegate

extension MenuViewController: UITableViewDelegate {

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let destination = destinations[indexPath.row]
        let viewController = destination.makeViewController()
        navigationController?.pushViewController(viewController, animated: true)
    }
}

// MARK: - StockTableControlViewController (diagnostic, temporary)

/// The minimum possible UIKit table: a `UITableViewController` with 100
/// default-configured cells and no delegate overrides, no header, no sibling
/// scroll views, no per-frame logging. If a VoiceOver behaviour reproduces
/// here it is UIKit's; if it does not, the difference lives in whatever
/// `ScrollBaselineViewController` adds. Not a fixture and has no Flutter twin.
final class StockTableControlViewController: UITableViewController {

    private static let cellReuseIdentifier = "StockTableControlCell"
    private static let rowCount = 100

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Control: stock table"
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: Self.cellReuseIdentifier)
        tableView.rowHeight = 72
    }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        Self.rowCount
    }

    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: Self.cellReuseIdentifier, for: indexPath)
        var content = cell.defaultContentConfiguration()
        content.text = "Item #\(indexPath.row)"
        content.secondaryText = "Control row \(indexPath.row + 1) of \(Self.rowCount)"
        cell.contentConfiguration = content
        return cell
    }
}

// MARK: - HostedTableControlViewController (diagnostic, temporary)

/// Second control: the same 100-row table, but hosted the way Scroll Baseline
/// hosts it — a `UITableView` subview of a plain `UIViewController` — with two
/// knobs that walk it toward Scroll Baseline's layout one structural step at a
/// time. Flip them in order:
///
///   D. headerHeight = 0,   headerLabelCount = 0  → subview-hosted, full height
///   E. headerHeight = 230, headerLabelCount = 0  → table pushed down by an
///                                                  empty, non-focusable header
///   F. headerHeight = 230, headerLabelCount = 5  → header holds five focusable
///                                                  UILabels like Scroll Baseline
///
/// Whichever step first goes silent on upward page scrolls is the structural
/// cause. Not a fixture; no Flutter twin; remove when done.
final class HostedTableControlViewController: UIViewController, UITableViewDataSource {

    private static let headerHeight: CGFloat = 0
    private static let headerLabelCount = 0
    /// G. headerHeight = 0, pinToSafeArea = true → table starts at the safe-area
    /// top (below the nav bar, no top content inset) instead of extending under
    /// it. Separates "table not at screen top" from "table has no bar inset".
    private static let pinToSafeArea = false

    private static let cellReuseIdentifier = "HostedTableControlCell"
    private static let rowCount = 100

    private let headerView = UIView()
    private let tableView = UITableView(frame: .zero, style: .plain)

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Control: hosted table"
        view.backgroundColor = .systemBackground

        headerView.translatesAutoresizingMaskIntoConstraints = false
        headerView.backgroundColor = .secondarySystemBackground
        view.addSubview(headerView)

        if Self.headerLabelCount > 0 {
            let stack = UIStackView()
            stack.translatesAutoresizingMaskIntoConstraints = false
            stack.axis = .vertical
            stack.spacing = 4
            for i in 0..<Self.headerLabelCount {
                let label = UILabel()
                label.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
                label.text = "Header label \(i + 1)"
                stack.addArrangedSubview(label)
            }
            headerView.addSubview(stack)
            NSLayoutConstraint.activate([
                stack.topAnchor.constraint(equalTo: headerView.topAnchor, constant: 10),
                stack.leadingAnchor.constraint(equalTo: headerView.leadingAnchor, constant: 16),
                stack.trailingAnchor.constraint(equalTo: headerView.trailingAnchor, constant: -16),
            ])
        }

        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.dataSource = self
        tableView.rowHeight = 72
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: Self.cellReuseIdentifier)
        view.addSubview(tableView)

        // With headerHeight == 0 the table is pinned to view.top, exactly like a
        // UITableViewController's view; otherwise it starts below the header,
        // which itself starts at the safe area, like Scroll Baseline.
        let headerTop: NSLayoutYAxisAnchor = (Self.headerHeight == 0 && !Self.pinToSafeArea)
            ? view.topAnchor
            : view.safeAreaLayoutGuide.topAnchor
        NSLayoutConstraint.activate([
            headerView.topAnchor.constraint(equalTo: headerTop),
            headerView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            headerView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            headerView.heightAnchor.constraint(equalToConstant: Self.headerHeight),

            tableView.topAnchor.constraint(equalTo: headerView.bottomAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        Self.rowCount
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: Self.cellReuseIdentifier, for: indexPath)
        var content = cell.defaultContentConfiguration()
        content.text = "Item #\(indexPath.row)"
        content.secondaryText = "Hosted control row \(indexPath.row + 1) of \(Self.rowCount)"
        cell.contentConfiguration = content
        return cell
    }
}
