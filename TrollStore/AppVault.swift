import SwiftUI
import UIKit

struct AppVaultItem: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var bundleIdentifier: String
    var launchURL: String
    var symbol: String
    var userData: String
    var appStoreURL: String?

    init(id: UUID = UUID(), name: String, bundleIdentifier: String = "", launchURL: String = "", symbol: String = "app.fill", userData: String = "", appStoreURL: String? = nil) {
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.launchURL = launchURL
        self.symbol = symbol
        self.userData = userData
        self.appStoreURL = appStoreURL
    }
}

@MainActor
final class AppVaultStore: ObservableObject {
    @Published private(set) var items: [AppVaultItem] = []
    private let fileManager = FileManager.default
    private var storageURL: URL? {
        guard let documents = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        return documents.appendingPathComponent("TrollStoreLibrary", isDirectory: true)
            .appendingPathComponent("AppVault.json", isDirectory: false)
    }

    init() { load() }

    func load() {
        guard let url = storageURL,
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([AppVaultItem].self, from: data) else {
            items = []
            return
        }
        items = decoded
    }

    func add(name: String, bundleIdentifier: String, launchURL: String, appStoreURL: String = "") {
        let cleanedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedName.isEmpty else { return }
        items.append(AppVaultItem(name: cleanedName,
                                  bundleIdentifier: bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines),
                                  launchURL: launchURL.trimmingCharacters(in: .whitespacesAndNewlines),
                                  appStoreURL: appStoreURL.trimmingCharacters(in: .whitespacesAndNewlines)))
        save()
    }

    func update(_ item: AppVaultItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index] = item
        save()
    }

    func remove(_ id: UUID) {
        items.removeAll { $0.id == id }
        save()
    }

    private func save() {
        guard let url = storageURL else { return }
        do {
            try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(items)
            try data.write(to: url, options: .atomic)
        } catch {
            // Keep the in-memory list intact; the next successful save persists it.
        }
    }
}

struct AddVaultAppSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var bundleID = ""
    @State private var launchURL = ""
    @State private var appStoreURL = ""
    let onAdd: (String, String, String, String) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("Thông tin ứng dụng") {
                    TextField("Tên ứng dụng", text: $name)
                    TextField("Bundle ID (không bắt buộc)", text: $bundleID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("URL scheme để mở app (không bắt buộc)", text: $launchURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Link App Store (https://apps.apple.com/...)", text: $appStoreURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section {
                    Label("Ứng dụng được lưu như một mục độc lập trong Thư viện. Bundle ID/URL scheme chỉ là thông tin do bạn nhập; chúng không cài đặt hay nhúng ứng dụng thật.", systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Thêm ứng dụng")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        onAdd(name, bundleID, launchURL, appStoreURL)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct VaultAppDataSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var app: AppVaultItem
    let onSave: (AppVaultItem) -> Void
    let onLaunch: (String) -> Void

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: app.symbol)
                        .font(.system(size: 30))
                        .foregroundStyle(.cyan)
                        .frame(width: 54, height: 54)
                        .background(Color.cyan.opacity(0.13), in: RoundedRectangle(cornerRadius: 14))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(app.name).font(.headline)
                        Text("Dữ liệu riêng được lưu trong Troll Store VIP")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Text("Dữ liệu ứng dụng").font(.headline)
                TextEditor(text: $app.userData)
                    .padding(8)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.secondary.opacity(0.25)))
                if !app.launchURL.isEmpty {
                    Button {
                        onLaunch(app.launchURL)
                    } label: {
                        Label("Mở ứng dụng bằng URL scheme", systemImage: "arrow.up.forward.app")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                if let appStoreURL = app.appStoreURL, !appStoreURL.isEmpty {
                    Button {
                        onLaunch(appStoreURL)
                    } label: {
                        Label("Mở trang ứng dụng trên App Store", systemImage: "app.store")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
                Text("Nội dung tại đây được lưu riêng. Xóa biểu tượng ngoài Màn hình chính không xóa mục hoặc dữ liệu này.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            .padding()
            .navigationTitle("Kho ứng dụng")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu dữ liệu") {
                        onSave(app)
                        dismiss()
                    }
                }
            }
        }
    }
}
