import UIKit
import os

final class ScrollBaselineViewController: UIViewController {

    // MARK: Bisection toggles (temporary)
    //
    // The stock-table control announces "Rows A to B of N" on every page scroll
    // except the one that reaches the top. This screen is silent on ~90% of
    // upward page scrolls. Flip these one at a time to find which addition
    // causes it:
    //   1. perFrameDiagnostics = false  → scrollViewDidScroll returns immediately
    //      (no label updates, no logging on the scroll path).
    //   2. showChipStrip = false        → the horizontal UICollectionView is not
    //      added; the table is pinned directly under the metrics header.
    private static let perFrameDiagnostics = true
    private static let showChipStrip = true

    private static let cellReuseIdentifier = "ScrollBaselineCell"
    private static let chipCellReuseIdentifier = "ScrollBaselineChipCell"
    private static let rowCount = 100
    private static let chipCount = 20
    private static let logger = Logger(subsystem: "com.example.uikit-a11y-benchmark", category: "ScrollBaseline")

    private let headerContainerView = UIView()
    // Three lines a tester can read without a console: did a scroll happen,
    // how far the last gesture moved as a fraction of the viewport, and did
    // activation reach the app. Page/row status is left to the system.
    private let offsetYLabel = UILabel()
    private let scrollLabel = UILabel()
    private let lastTappedLabel = UILabel()
    private let chipCollectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = CGSize(width: 120, height: 56)
        layout.minimumLineSpacing = 8
        layout.sectionInset = UIEdgeInsets(top: 8, left: 16, bottom: 8, right: 16)
        return UICollectionView(frame: .zero, collectionViewLayout: layout)
    }()
    private let tableView = UITableView(frame: .zero, style: .plain)

    private var gestureStartOffsetY: CGFloat = 0
    private var lastScrollDeltaY: CGFloat = 0
    private var lastTapped = "none"
    // Horizontal chip strip: its own page step and viewport width, so a results
    // sheet can derive the strip's page count (content width is a constant:
    // chipCount*120 + (chipCount-1)*8 + 2*16 = 2584 pt).
    private var stripGestureStartX: CGFloat = 0
    private var lastStripDeltaX: CGFloat = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "Scroll Baseline"
        view.backgroundColor = .systemBackground

        configureHeader()
        if Self.showChipStrip {
            configureChipStrip()
        }
        configureTableView()
        updateMetricsDisplay(contentOffsetY: 0, viewportHeight: 0, deltaY: 0)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateMetricsDisplay(
            contentOffsetY: tableView.contentOffset.y,
            viewportHeight: tableView.frame.size.height,
            deltaY: lastScrollDeltaY
        )
    }

    private func configureHeader() {
        headerContainerView.translatesAutoresizingMaskIntoConstraints = false
        headerContainerView.backgroundColor = .secondarySystemBackground

        let metricsStack = UIStackView(arrangedSubviews: [
            offsetYLabel,
            scrollLabel,
            lastTappedLabel,
        ])
        metricsStack.translatesAutoresizingMaskIntoConstraints = false
        metricsStack.axis = .vertical
        metricsStack.spacing = 4

        for label in [offsetYLabel, scrollLabel, lastTappedLabel] {
            label.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
            label.textColor = .label
        }
        lastTappedLabel.textColor = .secondaryLabel

        let separator = UIView()
        separator.translatesAutoresizingMaskIntoConstraints = false
        separator.backgroundColor = .separator

        headerContainerView.addSubview(metricsStack)
        headerContainerView.addSubview(separator)
        view.addSubview(headerContainerView)

        NSLayoutConstraint.activate([
            headerContainerView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            headerContainerView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            headerContainerView.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            metricsStack.topAnchor.constraint(equalTo: headerContainerView.topAnchor, constant: 10),
            metricsStack.leadingAnchor.constraint(equalTo: headerContainerView.leadingAnchor, constant: 16),
            metricsStack.trailingAnchor.constraint(equalTo: headerContainerView.trailingAnchor, constant: -16),
            metricsStack.bottomAnchor.constraint(equalTo: headerContainerView.bottomAnchor, constant: -10),

            separator.leadingAnchor.constraint(equalTo: headerContainerView.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: headerContainerView.trailingAnchor),
            separator.bottomAnchor.constraint(equalTo: headerContainerView.bottomAnchor),
            separator.heightAnchor.constraint(equalToConstant: 1),
        ])
    }

    /// Horizontal strip of 20 chips between the metrics header and the table.
    /// A horizontal UICollectionView so cells are recycled like Flutter's
    /// ListView.builder. Nothing here touches UIAccessibility — the fixture is
    /// how the system handles a nested horizontal scroll view by itself.
    private func configureChipStrip() {
        chipCollectionView.translatesAutoresizingMaskIntoConstraints = false
        chipCollectionView.backgroundColor = .clear
        chipCollectionView.showsHorizontalScrollIndicator = true
        // Keep the status-bar tap targeting the table, not this strip.
        chipCollectionView.scrollsToTop = false
        // Delegate set only to read the strip's own scroll step; every
        // UIScrollViewDelegate method below guards on identity so the strip
        // never feeds the table metrics.
        chipCollectionView.dataSource = self
        chipCollectionView.delegate = self
        chipCollectionView.register(ChipCell.self, forCellWithReuseIdentifier: Self.chipCellReuseIdentifier)
        view.addSubview(chipCollectionView)

        NSLayoutConstraint.activate([
            chipCollectionView.topAnchor.constraint(equalTo: headerContainerView.bottomAnchor),
            chipCollectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            chipCollectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            chipCollectionView.heightAnchor.constraint(equalToConstant: 72),
        ])
    }

    private func configureTableView() {
        tableView.translatesAutoresizingMaskIntoConstraints = false
        tableView.scrollsToTop = true
        tableView.dataSource = self
        tableView.delegate = self
        tableView.rowHeight = 72
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: Self.cellReuseIdentifier)
        view.addSubview(tableView)

        let tableTop: NSLayoutYAxisAnchor = Self.showChipStrip
            ? chipCollectionView.bottomAnchor
            : headerContainerView.bottomAnchor
        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: tableTop),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    private func updateMetricsDisplay(
        contentOffsetY: CGFloat,
        viewportHeight: CGFloat,
        deltaY: CGFloat
    ) {
        let ratio = viewportHeight > 0 ? (deltaY / viewportHeight) : 0
        offsetYLabel.text = String(format: "contentOffset.y: %.1f", contentOffsetY)
        // S and V in one line so a results sheet can derive exact row ranges:
        // after k page scrolls the visible rect is [k*S, k*S + V]; UIKit
        // announces rows floor(kS/72)+1 to ceil((kS+V)/72) and focuses the
        // first intersecting row.
        scrollLabel.text = String(
            format: "last scroll: %.0f pt = %.0f%% of %.0f pt",
            deltaY,
            ratio * 100.0,
            viewportHeight
        )
        lastTappedLabel.text = String(
            format: "strip: %.0f of %.0f pt · last tapped: %@",
            lastStripDeltaX,
            chipCollectionView.frame.size.width,
            lastTapped
        )
    }
}

// MARK: - UITableViewDataSource

extension ScrollBaselineViewController: UITableViewDataSource {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return Self.rowCount
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(
            withIdentifier: Self.cellReuseIdentifier,
            for: indexPath
        )
        var content = cell.defaultContentConfiguration()
        content.text = "Item #\(indexPath.row)"
        content.secondaryText = "Baseline scroll row \(indexPath.row + 1) of \(Self.rowCount)"
        content.textProperties.font = .preferredFont(forTextStyle: .body)
        content.secondaryTextProperties.font = .preferredFont(forTextStyle: .subheadline)
        content.secondaryTextProperties.color = .secondaryLabel
        cell.contentConfiguration = content
        return cell
    }
}

// MARK: - UICollectionViewDataSource (chip strip)

extension ScrollBaselineViewController: UICollectionViewDataSource {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return Self.chipCount
    }

    func collectionView(
        _ collectionView: UICollectionView,
        cellForItemAt indexPath: IndexPath
    ) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: Self.chipCellReuseIdentifier,
            for: indexPath
        )
        if let chipCell = cell as? ChipCell {
            chipCell.label.text = "Chip \(indexPath.item + 1)"
        }
        return cell
    }
}

// MARK: - ChipCell

/// Recycled chip cell for the horizontal strip. Plain label only; no
/// accessibility code so the system's default handling is what gets measured.
final class ChipCell: UICollectionViewCell {

    let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = .secondarySystemFill
        contentView.layer.cornerRadius = 12

        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = .preferredFont(forTextStyle: .body)
        label.textAlignment = .center
        contentView.addSubview(label)

        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

// MARK: - UITableViewDelegate

extension ScrollBaselineViewController: UITableViewDelegate {

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        lastTapped = "Item #\(indexPath.row)"
        updateMetricsDisplay(
            contentOffsetY: tableView.contentOffset.y,
            viewportHeight: tableView.frame.size.height,
            deltaY: lastScrollDeltaY
        )
        Self.logger.info("[ScrollBaseline] Row tapped: Item #\(indexPath.row)")
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        if scrollView === chipCollectionView {
            stripGestureStartX = scrollView.contentOffset.x
            return
        }
        guard scrollView === tableView else { return }
        gestureStartOffsetY = scrollView.contentOffset.y
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if scrollView === chipCollectionView {
            lastStripDeltaX = scrollView.contentOffset.x - stripGestureStartX
            updateMetricsDisplay(
                contentOffsetY: tableView.contentOffset.y,
                viewportHeight: tableView.frame.size.height,
                deltaY: lastScrollDeltaY
            )
            return
        }
        guard scrollView === tableView else { return }
        guard Self.perFrameDiagnostics else { return }

        let currentOffsetY = scrollView.contentOffset.y
        let deltaY = currentOffsetY - gestureStartOffsetY
        lastScrollDeltaY = deltaY
        updateMetricsDisplay(
            contentOffsetY: currentOffsetY,
            viewportHeight: scrollView.frame.size.height,
            deltaY: deltaY
        )
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        guard scrollView === tableView else { return }
        let viewportHeight = scrollView.frame.size.height
        let ratio = viewportHeight > 0 ? (lastScrollDeltaY / viewportHeight) : 0
        Self.logger.info(
            "[ScrollBaseline] scroll ended contentOffset.y=\(scrollView.contentOffset.y, format: .fixed(precision: 1)) deltaY=\(self.lastScrollDeltaY, format: .fixed(precision: 1)) ratio=\(ratio, format: .fixed(precision: 3))"
        )
    }

    func scrollViewShouldScrollToTop(_ scrollView: UIScrollView) -> Bool {
        guard scrollView === tableView else { return false }
        gestureStartOffsetY = scrollView.contentOffset.y
        return true
    }
}
