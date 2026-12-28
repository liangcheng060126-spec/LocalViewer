import Foundation
import SwiftUI
import UIKit

@MainActor struct ReaderCanvas: UIViewControllerRepresentable {
    @ObservedObject var session: ReaderSession
    @ObservedObject var driver: AutoTurnDriver
    func makeUIViewController(context: Context) -> ReaderCanvasController { ReaderCanvasController(session: session, driver: driver) }
    func updateUIViewController(_ controller: ReaderCanvasController, context: Context) { controller.refresh() }
    static func dismantleUIViewController(_ controller: ReaderCanvasController, coordinator: ()) { controller.detach() }
}

@MainActor final class ReaderCanvasController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, UICollectionViewDataSourcePrefetching {
    let session: ReaderSession
    let driver: AutoTurnDriver
    private let flow = UICollectionViewFlowLayout()
    private var collection: UICollectionView!
    private var gestures: ReaderGestures?
    private var generation = -1
    private var aspects: [Int: CGFloat] = [:]
    private var visibleSpread = SpreadLayout(pageCount: 0, dual: false, cover: false, rtl: false)
    private var pendingRestore = false
    private var zoomOrigin = CGPoint.zero
    private var prefetchJobs: [IndexPath: [Operation]] = [:]
    init(session: ReaderSession, driver: AutoTurnDriver) { self.session = session; self.driver = driver; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        flow.minimumLineSpacing = 0; flow.minimumInteritemSpacing = 0
        collection = UICollectionView(frame: .zero, collectionViewLayout: flow)
        collection.backgroundColor = .systemBackground; collection.contentInsetAdjustmentBehavior = .never
        collection.dataSource = self; collection.delegate = self; collection.prefetchDataSource = self
        collection.register(ReaderPageCell.self, forCellWithReuseIdentifier: "page")
        view.addSubview(collection)
        gestures = ReaderGestures(controller: self, session: session, driver: driver)
        session.pageAction = { [weak self] in self?.turn($0) ?? false }
        session.scrollAction = { [weak self] in self?.scroll($0) ?? false }
        session.jumpAction = { [weak self] page, fraction in self?.jump(page, fraction: fraction) }
        session.zoomAction = { [weak self] scale, point, animated in self?.zoom(scale, point: point, animated: animated) }
        session.zoomPanAction = { [weak self] delta in self?.panZoom(delta) }
        session.zoomScaleAction = { [weak self] in self?.currentCell()?.zoom.zoomScale ?? 1 }
        session.resetGestureAction = { [weak self] in self?.gestures?.reset() }
        refresh()
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let size = view.bounds.size
        if collection.frame.size != size {
            collection.frame = view.bounds
            session.resized(size)
            flow.invalidateLayout(); pendingRestore = true
        }
        if pendingRestore && session.ready { pendingRestore = false; jump(session.page, fraction: session.progress.pageFraction) }
    }
    func refresh() {
        guard isViewLoaded, generation != session.generation || (session.ready && visibleSpread.pageCount != session.pageCount) else { return }
        generation = session.generation
        if !driver.active { gestures?.reset() }
        visibleSpread = session.ready ? session.spread : SpreadLayout(pageCount: 0, dual: false, cover: false, rtl: false)
        flow.scrollDirection = session.horizontal ? .horizontal : .vertical
        collection.isPagingEnabled = !session.continuous
        collection.alwaysBounceVertical = !session.horizontal; collection.alwaysBounceHorizontal = session.horizontal
        aspects.removeAll()
        prefetchJobs.values.flatMap { $0 }.forEach { $0.cancel() }; prefetchJobs.removeAll()
        for case let cell as ReaderPageCell in collection.visibleCells { cell.cancel() }
        collection.reloadData(); flow.invalidateLayout(); collection.layoutIfNeeded()
        pendingRestore = true; view.setNeedsLayout()
    }
    func detach() {
        gestures?.reset(); gestures = nil
        prefetchJobs.values.flatMap { $0 }.forEach { $0.cancel() }; prefetchJobs.removeAll()
        for case let cell as ReaderPageCell in collection.visibleCells { cell.cancel() }
    }
    private var reversed: Bool { session.horizontal && session.rtl }
    private func logical(_ visual: Int) -> Int { reversed ? visibleSpread.count - 1 - visual : visual }
    private func visual(_ logical: Int) -> Int { reversed ? visibleSpread.count - 1 - logical : logical }
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { visibleSpread.count }
    func collectionView(_ collectionView: UICollectionView, prefetchItemsAt indexPaths: [IndexPath]) {
        let target = CGSize(width: min(4096, max(1, view.bounds.width * UIScreen.main.scale)), height: min(4096, max(1, view.bounds.height * UIScreen.main.scale)))
        for index in indexPaths.prefix(2) where prefetchJobs[index] == nil {
            guard prefetchJobs.count < 2 else { break }
            prefetchJobs[index] = visibleSpread.pages(in: logical(index.item)).compactMap { $0 }.map { page in
                session.pipeline.render(page: page, target: target) { _, _ in }
            }
        }
    }
    func collectionView(_ collectionView: UICollectionView, cancelPrefetchingForItemsAt indexPaths: [IndexPath]) {
        for index in indexPaths { prefetchJobs.removeValue(forKey: index)?.forEach { $0.cancel() } }
    }
    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "page", for: indexPath) as? ReaderPageCell else { return UICollectionViewCell() }
        prefetchJobs.removeValue(forKey: indexPath)?.forEach { $0.cancel() }
        let pages = visibleSpread.pages(in: logical(indexPath.item))
        let token = generation
        let target = CGSize(width: min(4096, max(1, view.bounds.width * UIScreen.main.scale)), height: min(4096, max(1, view.bounds.height * UIScreen.main.scale)))
        cell.configure(pages: pages, gap: session.preferences.bool("pref_dual_page_gap") ? 8 : 0)
        for (position, page) in pages.enumerated() {
            guard let page = page else { continue }
            let request = session.pipeline.render(page: page, target: target) { [weak self, weak cell] image, ratio in
                guard let self = self, let cell = cell, self.generation == token, cell.pages == pages else { return }
                cell.show(image, at: position)
                let clamped = min(20, max(0.05, ratio))
                if self.aspects[page] != clamped {
                    let savedPage = self.session.page, savedFraction = self.session.progress.pageFraction
                    self.aspects[page] = clamped
                    if self.session.continuous {
                        self.pendingRestore = true; self.flow.invalidateLayout(); self.collection.layoutIfNeeded()
                        self.jump(savedPage, fraction: savedFraction); self.pendingRestore = false
                    }
                }
            }
            cell.requests.append(request)
        }
        cell.onMagnify = { [weak self, weak cell] in
            guard let self = self, let cell = cell, cell.zoom.zoomScale > 1.05 else { return }
            let ratio = min(3, cell.zoom.zoomScale)
            let high = CGSize(width: min(8192, target.width * ratio), height: min(8192, target.height * ratio))
            for (position, page) in pages.enumerated() {
                guard let page = page else { continue }
                let request = self.session.pipeline.render(page: page, target: high) { [weak cell, weak self] image, _ in
                    guard self?.generation == token, cell?.pages == pages else { return }; cell?.show(image, at: position)
                }
                cell.requests.append(request)
            }
        }
        return cell
    }
    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let size = collection.bounds.size
        guard session.continuous else { return CGSize(width: max(1, size.width), height: max(1, size.height)) }
        let pages = visibleSpread.pages(in: logical(indexPath.item))
        let ratio = pages.map { $0.map { aspects[$0] ?? 0.7 } ?? 0.7 }.reduce(CGFloat(0), +)
        if session.horizontal { return CGSize(width: min(32000, max(1, size.height * ratio)), height: max(1, size.height)) }
        return CGSize(width: max(1, size.width), height: min(32000, max(1, size.width / max(0.05, ratio))))
    }
    func scrollViewDidScroll(_ scrollView: UIScrollView) { captureProgress() }
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { if driver.active { driver.stop() } }
    func captureProgress() {
        guard !pendingRestore, session.ready, visibleSpread.count > 0 else { return }
        let viewport = CGRect(origin: collection.contentOffset, size: collection.bounds.size)
        let attributes = (flow.layoutAttributesForElements(in: viewport) ?? []).filter { $0.representedElementCategory == .cell }
        let sorted = attributes.sorted {
            session.horizontal ? (reversed ? $0.frame.maxX > $1.frame.maxX : $0.frame.minX < $1.frame.minX) : $0.frame.minY < $1.frame.minY
        }
        guard let first = sorted.first else { return }
        let slot = logical(first.indexPath.item)
        let pages = visibleSpread.pages(in: slot).compactMap { $0 }
        guard let page = pages.min() else { return }
        let fraction: CGFloat
        if session.horizontal { fraction = reversed ? (first.frame.maxX - viewport.maxX) / max(1, first.frame.width) : (viewport.minX - first.frame.minX) / max(1, first.frame.width) }
        else { fraction = (viewport.minY - first.frame.minY) / max(1, first.frame.height) }
        session.updateProgress(page: page, fraction: session.continuous ? Double(max(0, fraction)) : 0)
    }
    func jump(_ page: Int, fraction: Double) {
        guard visibleSpread.count > 0 else { return }
        collection.layoutIfNeeded()
        let index = IndexPath(item: visual(visibleSpread.slot(for: page)), section: 0)
        guard let frame = flow.layoutAttributesForItem(at: index)?.frame else { return }
        var offset: CGPoint
        if session.horizontal {
            let x = reversed ? frame.maxX - collection.bounds.width - frame.width * CGFloat(fraction) : frame.minX + frame.width * CGFloat(fraction)
            offset = CGPoint(x: x, y: 0)
        } else { offset = CGPoint(x: 0, y: frame.minY + frame.height * CGFloat(fraction)) }
        offset = bounded(offset)
        collection.setContentOffset(offset, animated: false)
        session.updateProgress(page: page, fraction: fraction)
    }
    private func bounded(_ point: CGPoint) -> CGPoint {
        CGPoint(x: min(max(0, collection.contentSize.width - collection.bounds.width), max(0, point.x)), y: min(max(0, collection.contentSize.height - collection.bounds.height), max(0, point.y)))
    }
    func turn(_ direction: Int) -> Bool {
        let slot = visibleSpread.slot(for: session.page) + direction
        guard slot >= 0, slot < visibleSpread.count, let page = visibleSpread.pages(in: slot).compactMap({ $0 }).min() else { return false }
        let old = collection.contentOffset
        jump(page, fraction: 0)
        return abs(old.x - collection.contentOffset.x) + abs(old.y - collection.contentOffset.y) > 0.01
    }
    func scroll(_ distance: Double) -> Bool {
        guard session.ready else { return true }
        let old = collection.contentOffset
        let next = bounded(session.horizontal ? CGPoint(x: old.x + CGFloat(distance) * (reversed ? -1 : 1), y: old.y) : CGPoint(x: old.x, y: old.y + CGFloat(distance)))
        collection.setContentOffset(next, animated: false)
        return abs(next.x - old.x) + abs(next.y - old.y) > 0.00001 || distance == 0
    }
    private func currentCell() -> ReaderPageCell? {
        collection.cellForItem(at: IndexPath(item: visual(visibleSpread.slot(for: session.page)), section: 0)) as? ReaderPageCell
    }
    func zoom(_ scale: CGFloat, point: CGPoint?, animated: Bool) {
        guard let cell = currentCell() else { return }
        if scale <= 1 { cell.zoom.setZoomScale(1, animated: animated); return }
        let local = point.map { cell.zoom.convert($0, from: view) } ?? CGPoint(x: cell.zoom.bounds.midX, y: cell.zoom.bounds.midY)
        let rect = CGRect(x: local.x - cell.zoom.bounds.width / scale / 2, y: local.y - cell.zoom.bounds.height / scale / 2, width: cell.zoom.bounds.width / scale, height: cell.zoom.bounds.height / scale)
        cell.zoom.zoom(to: rect, animated: animated)
        zoomOrigin = cell.zoom.contentOffset
    }
    func panZoom(_ delta: CGPoint) {
        guard let cell = currentCell() else { return }
        cell.zoom.contentOffset = CGPoint(x: min(max(0, cell.zoom.contentSize.width - cell.zoom.bounds.width), max(0, zoomOrigin.x - delta.x * 2)), y: min(max(0, cell.zoom.contentSize.height - cell.zoom.bounds.height), max(0, zoomOrigin.y - delta.y * 2)))
    }
    var scrollRecognizer: UIPanGestureRecognizer { collection.panGestureRecognizer }
}

@MainActor final class ReaderPageCell: UICollectionViewCell, UIScrollViewDelegate {
    let zoom = UIScrollView()
    private let stack = UIStackView()
    private var images: [UIImageView] = []
    var pages: [Int?] = []
    var requests: [Operation] = []
    var onMagnify: (() -> Void)?
    override init(frame: CGRect) {
        super.init(frame: frame)
        zoom.minimumZoomScale = 1; zoom.maximumZoomScale = 4; zoom.delegate = self
        zoom.showsVerticalScrollIndicator = false; zoom.showsHorizontalScrollIndicator = false
        stack.axis = .horizontal; stack.distribution = .fillEqually
        zoom.addSubview(stack); contentView.addSubview(zoom)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }
    override func prepareForReuse() { super.prepareForReuse(); cancel(); pages = []; onMagnify = nil }
    func cancel() { requests.forEach { $0.cancel() }; requests.removeAll() }
    func configure(pages: [Int?], gap: CGFloat) {
        cancel(); self.pages = pages
        zoom.setZoomScale(1, animated: false)
        stack.arrangedSubviews.forEach { stack.removeArrangedSubview($0); $0.removeFromSuperview() }
        images = pages.map { _ in let image = UIImageView(); image.contentMode = .scaleAspectFit; image.backgroundColor = .systemBackground; return image }
        images.forEach { stack.addArrangedSubview($0) }; stack.spacing = gap
        setNeedsLayout()
    }
    func show(_ image: UIImage?, at position: Int) { if images.indices.contains(position) { images[position].image = image } }
    override func layoutSubviews() {
        super.layoutSubviews()
        if zoom.bounds.size != contentView.bounds.size {
            zoom.setZoomScale(1, animated: false); zoom.frame = contentView.bounds; stack.frame = zoom.bounds; zoom.contentSize = stack.bounds.size
        } else if zoom.zoomScale == 1 { stack.frame = CGRect(origin: .zero, size: zoom.bounds.size); zoom.contentSize = zoom.bounds.size }
    }
    func viewForZooming(in scrollView: UIScrollView) -> UIView? { stack }
    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) { onMagnify?() }
}
