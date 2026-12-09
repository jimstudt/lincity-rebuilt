import SwiftUI

struct PadLogButton: View {
    let game: Game
    let placement: PadPlacement
    @GestureState private var held = false
    @State private var notice: Notice?

    private let visibleRows = 4
    private let rowHeight: CGFloat = 44

    private var canScroll: Bool { game.log.count > visibleRows }
    private var showLog: Bool { game.logExpanded || (held && !canScroll) }

    var body: some View {
        Button {
            if canScroll { openLog() }
        } label: {
            Image(systemName: "list.bullet")
                .font(.title3.weight(.semibold))
                .frame(width: 50, height: 50)
                .glassEffect(
                    .regular.tint(showLog ? .accentColor.opacity(0.55) : nil).interactive(), in: .circle)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .updating($held) { _, state, _ in state = true }
        )
        .accessibilityLabel("Event log")
        .accessibilityIdentifier("panel.Log")
        .accessibilityHint(canScroll ? "Opens the scrollable event log" : "Hold to read recent messages")
        .accessibilityAction(named: Text("Open event log")) { openLog() }
        .overlay(alignment: .trailing) {
            if showLog || notice != nil {
                ZStack(alignment: .trailing) {
                    if showLog {
                        logPanel
                            .transition(.scale(scale: 0.15, anchor: .trailing).combined(with: .opacity))
                    } else if let notice {
                        messageButton(notice)
                            .transition(.scale(scale: 0.15, anchor: .trailing).combined(with: .opacity))
                    }
                }
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .global)
                } action: {
                    placement.log = $0
                }
                .onDisappear { placement.log = .zero }
                .padding(.trailing, 60)
            }
        }
        .animation(.snappy(duration: 0.24), value: showLog)
        .animation(.snappy(duration: 0.24), value: notice?.id)
        .onChange(of: game.log.last?.id) {
            notice = game.dialog == nil && game.announcements.isEmpty ? game.log.last : nil
        }
        .task(id: notice?.id) {
            guard notice != nil else { return }
            do { try await Task.sleep(for: .seconds(3)) } catch { return }
            notice = nil
        }
        .onChange(of: game.dialog) { _, dialog in
            if dialog != nil { closeLog(); notice = nil }
        }
        .onChange(of: game.active) { _, active in
            if !active { notice = nil }
        }
    }

    private func openLog() {
        notice = nil
        game.logExpanded = true
    }

    private func closeLog() {
        game.logExpanded = false
    }

    private var logPanel: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("Event log").font(.headline)
                Spacer()
                if game.logExpanded {
                    Button(action: closeLog) {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 44, height: 44)
                            .glassEffect(.regular.interactive(), in: .circle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close event log")
                }
            }
            if game.log.isEmpty {
                Text("No messages").foregroundStyle(.secondary)
                    .frame(minHeight: rowHeight)
            } else if canScroll {
                ScrollView { rows }
                    .frame(height: rowHeight * CGFloat(visibleRows))
            } else {
                rows
            }
        }
        .font(.subheadline)
        .padding(12)
        .frame(width: 340)
        .fixedSize(horizontal: false, vertical: true)
        .glassEffect(.regular, in: .rect(cornerRadius: 24))
        .contentShape(Rectangle()).onTapGesture {}
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("eventLog")
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(game.log.reversed()) { entry in
                if game.logExpanded, let point = entry.point {
                    Button {
                        game.jumpTo(point)
                        closeLog()
                    } label: {
                        row(entry)
                    }.buttonStyle(.plain)
                } else {
                    row(entry)
                }
            }
        }
    }

    private func row(_ entry: Notice) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(entry.day.cityDate).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            Text(entry.text)
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: rowHeight, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func messageButton(_ entry: Notice) -> some View {
        Button {
            notice = nil
        } label: {
            Text(entry.text)
                .font(.subheadline.weight(.medium))
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(minHeight: 44)
                .frame(width: 290, alignment: .leading)
                .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("logNotice")
        .accessibilityHint("Dismiss message")
    }
}
