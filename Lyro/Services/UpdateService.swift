import Foundation

struct UpdateService {
    struct Release: Decodable {
        let tag_name: String
        let html_url: String
    }

    static func checkForUpdate() async -> (newVersion: String, url: String)? {
        guard let url = URL(string: "https://api.github.com/repos/SergM1/Lyro/releases/latest") else {
            return nil
        }

        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 10

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 200 else {
                return nil
            }

            let release = try JSONDecoder().decode(Release.self, from: data)
            let remoteVersion = release.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
            let localVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"

            if compareVersions(remoteVersion, isNewerThan: localVersion) {
                return (newVersion: remoteVersion, url: release.html_url)
            }
            return nil
        } catch {
            return nil
        }
    }

    private static func compareVersions(_ remote: String, isNewerThan local: String) -> Bool {
        let remoteParts = remote.split(separator: ".").compactMap { Int($0) }
        let localParts = local.split(separator: ".").compactMap { Int($0) }

        for i in 0..<max(remoteParts.count, localParts.count) {
            let r = i < remoteParts.count ? remoteParts[i] : 0
            let l = i < localParts.count ? localParts[i] : 0
            if r > l { return true }
            if r < l { return false }
        }
        return false
    }
}
