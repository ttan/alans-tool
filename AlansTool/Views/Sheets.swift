import SwiftUI

struct ProgressSheet: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let operation = model.operation {
                Text(operation.title + "…")
                    .font(.headline)
                ProgressView(value: Double(operation.done), total: Double(max(operation.total, 1)))
                Text("\(operation.done) of \(operation.total) photos")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                HStack {
                    Spacer()
                    Button("Stop") { model.cancelOperation() }
                        .keyboardShortcut(.cancelAction)
                        .disabled(operation.cancel.isCancelled)
                }
            }
        }
        .padding(20)
        .frame(width: 380)
        .interactiveDismissDisabled()
    }
}

struct ReportSheet: View {
    let report: OperationReport
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: report.failures.isEmpty ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(report.failures.isEmpty ? Color.green : Color.orange)
                Text(report.title)
                    .font(.title3.weight(.semibold))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(report.succeeded == 1 ? "1 photo \(report.successVerb)" : "\(report.succeeded) photos \(report.successVerb)")
                if report.skipped > 0 {
                    Text("\(report.skipped) skipped because they already had a location")
                        .foregroundStyle(.secondary)
                }
                if report.cancelled > 0 {
                    Text("\(report.cancelled) not processed because the operation was stopped")
                        .foregroundStyle(.secondary)
                }
                if !report.failures.isEmpty {
                    Text("\(report.failures.count) could not be updated:")
                        .foregroundStyle(.orange)
                }
            }

            if !report.failures.isEmpty {
                List(report.failures) { failure in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(failure.url.lastPathComponent)
                            .fontWeight(.medium)
                        Text(failure.message)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                    .help(failure.url.path)
                }
                .frame(minHeight: 120, maxHeight: 240)
            }

            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 440)
    }
}
