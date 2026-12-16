import HyperswitchPaymentMethods
import SwiftUI

/// "What happened": one row per step, in the order the steps run. Tap a row to see the details.
final class ReportViewController: UIHostingController<ReportView> {
    init(report: Report) {
        super.init(rootView: ReportView(report: report))
        sheetPresentationController?.detents = [.medium(), .large()]
        sheetPresentationController?.prefersGrabberVisible = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }
}

struct ReportView: View {
    @ObservedObject var report: Report
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            List {
                Section {
                    appCall
                    hyperswitchCalls
                    setup
                    events
                    outcome
                    nextRequest
                } footer: {
                    Text("Secrets, tokens and ids are shown as \(Mask.dots).")
                }
            }
            .navigationTitle("What happened")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .navigationViewStyle(.stack)
    }

    private var appCall: some View {
        StepRow(
            number: 1,
            title: "App → your server",
            summary: report.appCall?.summary ?? "Waiting for the answer",
            state: report.appCall.map { $0.succeeded ? .done : .failed } ?? .waiting
        ) {
            if let call = report.appCall {
                CallDetails(call: call)
            }
        }
    }

    private var hyperswitchCalls: some View {
        StepRow(
            number: 2,
            title: "Your server → Hyperswitch",
            summary: report.hyperswitchCalls.isEmpty ? "No calls to show" : "\(report.hyperswitchCalls.count) calls, in order",
            state: report.hyperswitchCalls.isEmpty
                ? .waiting
                : report.hyperswitchCalls.allSatisfy { $0.state != .failed } ? .done : .failed
        ) {
            ForEach(report.hyperswitchCalls) { call in
                DisclosureGroup {
                    CallDetails(call: call)
                } label: {
                    StepLabel(title: call.step, summary: call.summary, note: call.note, state: call.state)
                }
            }
        }
    }

    private var setup: some View {
        StepRow(
            number: 3,
            title: "SDK setup",
            summary: report.setup.isEmpty ? "Not started" : "Form status: \(status)",
            state: report.setup.isEmpty ? .waiting : report.formStatus == .error ? .failed : .done
        ) {
            FactList(facts: report.setup)
            FactList(facts: [Report.Fact(name: "form.status", value: status)])
        }
    }

    private var status: String {
        report.formStatus.map { ".\($0)" } ?? ".initializing"
    }

    private var events: some View {
        StepRow(
            number: 4,
            title: "SDK events",
            summary: report.events.last?.text ?? "No events yet",
            state: report.events.isEmpty ? .waiting : .done
        ) {
            if !report.formState.isEmpty {
                FactList(heading: "Latest form state", facts: report.formState)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Last events, newest first").font(.caption).foregroundColor(.secondary)
                ForEach(report.events.reversed()) { event in
                    Text("\(event.time.formatted(date: .omitted, time: .standard))  \(event.text)")
                        .font(.caption.monospaced())
                }
            }
        }
    }

    private var outcome: some View {
        StepRow(
            number: 5,
            title: "tokenize() result",
            summary: report.outcome.map { $0.succeeded ? ".success: token present" : ".failure" } ?? "Not called yet",
            state: report.outcome.map { $0.succeeded ? .done : .failed } ?? .waiting
        ) {
            if let outcome = report.outcome {
                FactList(heading: outcome.succeeded ? "TokenizedCard" : "TokenizeError", facts: outcome.facts)
            }
        }
    }

    private var nextRequest: some View {
        StepRow(
            number: 6,
            title: "Next on your server",
            summary: "Example, not run by this demo",
            state: .waiting
        ) {
            Text("Your server confirms the payment with its secret API key. \(report.nextRequest.explanation)")
                .font(.footnote)
            CodeBlock(label: "POST {BASE}/payments/{payment_id}/confirm", text: report.nextRequest.rawValue)
        }
    }
}

// MARK: - Pieces

private enum StepState {
    case waiting, done, noted, failed

    var symbol: String {
        switch self {
        case .waiting: return "circle.dotted"
        case .done: return "checkmark.circle.fill"
        case .noted: return "info.circle.fill"
        case .failed: return "xmark.octagon.fill"
        }
    }

    var color: Color {
        switch self {
        case .waiting: return .secondary
        case .done: return .green
        case .noted: return .blue
        case .failed: return .red
        }
    }
}

private extension APICall {
    /// A refused call with a note is expected, for example when the customer already exists.
    var state: StepState {
        succeeded ? .done : note == nil ? .failed : .noted
    }
}

private struct StepRow<Details: View>: View {
    let number: Int
    let title: String
    let summary: String
    let state: StepState
    @ViewBuilder let details: Details

    var body: some View {
        DisclosureGroup {
            details
        } label: {
            StepLabel(title: "\(number). \(title)", summary: summary, note: nil, state: state)
        }
    }
}

private struct StepLabel: View {
    let title: String
    let summary: String
    let note: String?
    let state: StepState

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: state.symbol).foregroundColor(state.color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(summary).font(.footnote).foregroundColor(.secondary)
                if let note = note {
                    Text(note).font(.footnote).foregroundColor(.blue)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

private struct CallDetails: View {
    let call: APICall

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CodeBlock(label: "Request", text: "\(call.method) \(call.url)")
            if let headers = call.headers { CodeBlock(label: "Headers", text: headers) }
            if let request = call.request { CodeBlock(label: "Request body", text: request) }
            CodeBlock(label: "Response · \(call.summary)", text: call.response ?? "No reply")
        }
        .padding(.vertical, 4)
    }
}

private struct FactList: View {
    var heading: String? = nil
    let facts: [Report.Fact]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let heading = heading {
                Text(heading).font(.caption).foregroundColor(.secondary)
            }
            ForEach(facts) { fact in
                HStack(alignment: .firstTextBaseline) {
                    Text(fact.name).foregroundColor(.secondary)
                    Spacer(minLength: 16)
                    Text(fact.value).multilineTextAlignment(.trailing)
                }
                .font(.footnote.monospaced())
            }
        }
        .padding(.vertical, 4)
    }
}

private struct CodeBlock: View {
    let label: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption).foregroundColor(.secondary)
            Text(text)
                .font(.caption.monospaced())
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(Color(.tertiarySystemFill))
                .cornerRadius(8)
        }
    }
}
