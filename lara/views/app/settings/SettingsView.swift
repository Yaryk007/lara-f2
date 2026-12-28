//
//  SettingsView.swift
//  lara
//
//  Created by ruter on 29.03.26.
//

import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum method: String, CaseIterable {
    case vfs = "VFS"
    case sbx = "SBX"
    case hybrid = "Hybrid"
}

enum fmAppsDisplayMode: String, CaseIterable {
    case UUID = "UUID"
    case bundleID = "Bundle ID"
    case appName = "App Name"
}

enum logsdisplaymode: String, CaseIterable {
    case tabs = "In Tabs"
    case toolbar = "In Toolbar"
    case content = "Directly in ContentView"
}

struct SettingsView: View {
    @EnvironmentObject var mgr: laramgr
    
    @AppStorage("selectedMethod") private var selectedMethod: method = .hybrid
    @AppStorage("keepAlive") private var keepAlive: Bool = false
    @AppStorage("stashKRW") private var stashKRW: Bool = false
    @AppStorage("keepSpringBoardRemoteCallAliveIOS16") private var keepSpringBoardRemoteCallAliveIOS16: Bool = false
    
    @State private var dlingkcache: Bool = false
    @State private var showkcacheimport: Bool = false
    @State private var importingkcache: Bool = false
    @State private var showkcachetips: Bool = false
    @State private var stashingKRWNow: Bool = false
    @State private var refreshingProfile: Bool = false
    @State private var nuking: Bool = false
    @State private var showNukeConfirm: Bool = false
    @State private var nukeStatus: String?

    @State private var purgeStep: Int = 0
    @State private var purgeRunning: Bool = false
    @State private var purgeStatus: String?
    @State private var purgeTimer: Timer?
    @State private var purgeCountdown: Int = 0
    
    @AppStorage("logsdisplaymode") private var selectedlogdisplaymode: logsdisplaymode = .toolbar
    @AppStorage("loggerNoBS") private var loggerNoBS: Bool = true
    
    @AppStorage("showFMInTabs") private var showFMInTabs: Bool = true
    @AppStorage("selectedFMAppsDisplayMode") private var selectedFMAppsDisplayMode: fmAppsDisplayMode = .appName
    @AppStorage("fmRecursiveSearch") private var fmRecursiveSearch: Bool = false
    
    @AppStorage("rcDockUnlimited") private var rcDockUnlimited: Bool = false
    @AppStorage("appLanguage") private var appLanguage: String = AppLanguage.system.rawValue
    
    var body: some View {
        NavigationStack {
            List {
                Section(header: HeaderLabel(text: "About", icon: "info.circle")) {
                    AppInfoCell()
                    NavigationLink("Credits", destination: CreditsView())
                }

                Section(header: HeaderLabel(text: "Profile", icon: "arrow.triangle.2.circlepath")) {
                    Button {
                        guard !refreshingProfile else { return }
                        refreshingProfile = true
                        RemoteProfileUpdater.shared.refreshProfile { ok, status in
                            DispatchQueue.main.async {
                                refreshingProfile = false
                                Alertinator.shared.alert(
                                    title: ok ? "Profile refreshed" : "Profile refresh failed",
                                    body: "status=\(status)",
                                    showCancel: false
                                ) {}
                            }
                        }
                    } label: {
                        HStack {
                            Text("Refresh profile")
                            Spacer()
                            if refreshingProfile { ProgressView() }
                        }
                    }
                    .disabled(refreshingProfile)
                }
                
                Section(header: HeaderLabel(text: "Exploit", icon: "ant")) {
                    Picker("", selection: $selectedMethod) {
                        ForEach(method.allCases, id: \.self) { method in
                            Text(L(method.rawValue)).tag(method)
                        }
                    }
                    .pickerStyle(.segmented)
                    
                    NavigationLink("Modify Offsets", destination: OffsetManagementView())
                }
                
                Section(header: HeaderLabel(text: "Language", icon: "globe"), footer: Text("Changes take effect after restarting lara.")) {
                    Picker("Language", selection: $appLanguage) {
                        ForEach(AppLanguage.allCases) { lang in
                            Text(lang.displayName).tag(lang.rawValue)
                        }
                    }
                    .pickerStyle(.menu)
                    .onChange(of: appLanguage) { newValue in
                        AppLanguage.apply(newValue)
                        Alertinator.shared.alert(
                            title: "Language Changed",
                            body: "Restart lara to apply the new language.",
                            showCancel: false,
                            actionLabel: "OK"
                        ) {}
                    }
                }
                
                // kernelcache
                Section {
                    if !mgr.hasOffsets {
                        // this does not need to be here any longer, but i'll keep it here anyways.
                        Button {
                            guard !dlingkcache else { return }
                            dlingkcache = true

                            DispatchQueue.global(qos: .userInitiated).async {
                                let fetched = fetchkcache()

                                if fetched {
                                    let dlkc = dlkcache()
                                    DispatchQueue.main.async {
                                        mgr.hasOffsets = dlkc
                                        dlingkcache = false
                                    }
                                    return
                                }

                                DispatchQueue.main.async {
                                    mgr.hasOffsets = false
                                    dlingkcache = false
                                }
                            }
                        } label: {
                            if dlingkcache {
                                HStack {
                                    Text("Fetching Kernelcache...")
                                    Spacer()
                                    ProgressView()
                                }
                            } else {
                                Text("Fetch Kernelcache")
                            }
                        }
                        .disabled(dlingkcache || !mgr.dsready)
                               
                        LabeledContent(content: {
                            Button(action: {
                                showkcachetips.toggle()
                            }) {
                                Image(systemName: "info.circle")
                            }
                        }) {
                            Button("Import Kernelcache", action: {
                                guard !importingkcache else { return }
                                showkcacheimport = true
                            })
                            .disabled(dlingkcache || importingkcache)
                        }
                    } else {
                        Button("Remove Kernelcache", action: {
                            Alertinator.shared.alert(title: "Clear Kernelcache Data?", body: "This will delete all kernelcache data and remove saved offsets. You will have to refetch the data to use lara again.", actionLabel: "Confirm", action: {
                                clearKcacheData()
                            })
                        })
                        .foregroundColor(.red)
                    }
                } header: {
                    HeaderLabel(text: "Kernelcache", icon: "cpu")
                } footer: {
                    if (!mgr.hasOffsets && (!mgr.dsready || (!mgr.vfsready && !mgr.sbxready))) {
                        Text("NOTE: You will have to click \"Run Exploit\" before you can fetch kernelcache.\n\nDeleting and refetching kernelcache may fix some issues. Try doing this before opening a GitHub issue or asking for support in our [Discord](https://discord.gg/gw8PcRF3Jr) server.")
                    } else {
                        Text("Deleting and refetching kernelcache may fix some issues. Try doing this before opening a GitHub issue or asking for support in our [Discord](https://discord.gg/gw8PcRF3Jr) server.")
                    }
                }
                
                // tips
                if showkcachetips {
                    Section {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("How to obtain a kernelcache (macOS)")
                                .font(.footnote.weight(.semibold))
                                .foregroundColor(.primary)
                            
                            Text("1. Download the IPSW tool for your device.")
                            Link("https://github.com/blacktop/ipsw/releases",
                                 destination: URL(string: "https://github.com/blacktop/ipsw/releases")!)
                            
                            Text("2. Extract the archive.")
                            Text("3. Open Terminal.")
                            Text("4. Navigate to the extracted folder:")
                            Text("cd /path/to/ipsw_3.1.671_something_something/")
                                .font(.system(.caption2, design: .monospaced))
                                .textSelection(.enabled)
                                .foregroundColor(.primary)
                            
                            Text("5. Extract the kernel:")
                            Text("./ipsw extract --kernel [drag your ipsw here]")
                                .font(.system(.caption2, design: .monospaced))
                                .textSelection(.enabled)
                                .foregroundColor(.primary)
                            
                            Text("6. Get the kernelcache file.")
                            Text("7. Transfer the kernelcache to your iCloud or iPhone.")
                            Text("8. Tap the button above and select the kernelcache, for example kernelcache.release.iPhone14,3.")
                        }
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.vertical, 4)
                    }
                }
                
                Section(header: HeaderLabel(text: "App", icon: "gearshape"), footer: Text("If keep alive is enabled, the app will continue running even if it is minimized.")) {
                    Toggle("Keep Alive", isOn: $keepAlive)
                        .onChange(of: keepAlive) { _ in
                            if keepAlive {
                                if !kaenabled { toggleka() }
                            } else {
                                if kaenabled { toggleka() }
                            }
                        }
                    Toggle("Disable Log Dividers", isOn: $loggerNoBS)
                    Picker("Logs Display", selection: $selectedlogdisplaymode) {
                        ForEach(logsdisplaymode.allCases, id: \.self) { mode in
                            Text(L(mode.rawValue)).tag(mode)
                        }
                    }
                    .pickerStyle(.menu)
                }
                
                Section(header: HeaderLabel(text: "File Manager", icon: "folder"), footer: Text("Display Mode lets you change the way app folders get displayed in the file manager.")) {
                    Picker("Display Mode", selection: $selectedFMAppsDisplayMode) {
                        ForEach(fmAppsDisplayMode.allCases, id: \.self) { mode in
                            Text(L(mode.rawValue)).tag(mode)
                        }
                    }
                    .pickerStyle(.menu)
                    Toggle("Recursive Search in File Manager", isOn: $fmRecursiveSearch)
                    Toggle("Show File Manager in Tabs", isOn: $showFMInTabs)
                }
                
                #if !DISABLE_REMOTECALL
                Section(header: HeaderLabel(text: "RemoteCall", icon: "syringe")) {
                    Toggle("Stash KRW primitives", isOn: $stashKRW)
                        .onChange(of: stashKRW) { enabled in
                            if enabled && isIOS16() {
                                Alertinator.shared.alert(
                                    title: "iOS 16 Warning",
                                    body: "Saving KRW on iOS 16 is currently unstable. If it fails, manually stash KRW a few more times."
                                )
                            }
                        }
                    if isIOS16() {
                        Toggle("Keep SpringBoard RemoteCall alive in background", isOn: $keepSpringBoardRemoteCallAliveIOS16)
                        Text("Warning: If Lara exits while RemoteCall is active, SpringBoard may respring.")
                            .font(.footnote.weight(.semibold))
                            .foregroundColor(.red)

                        Button {
                            guard !stashingKRWNow else { return }
                            stashingKRWNow = true
                            mgr.stashKRWToLaunchd { success in
                                stashingKRWNow = false
                                if success {
                                    Alertinator.shared.alert(
                                        title: "KRW Stashed",
                                        body: "KRW primitives were successfully stashed to launchd."
                                    )
                                } else {
                                    let error = mgr.rcLastError ?? "Please try manually stashing KRW a few more times."
                                    Alertinator.shared.alert(
                                        title: "Failed to Stash KRW",
                                        body: error
                                    )
                                }
                            }
                        } label: {
                            if stashingKRWNow {
                                HStack {
                                    Text("Stashing KRW to launchd...")
                                    Spacer()
                                    ProgressView()
                                }
                            } else {
                                Text("Stash KRW to launchd now")
                            }
                        }
                        .disabled(!mgr.dsready || mgr.rcrunning || stashingKRWNow)
                    }
                    Toggle("Allow >10 dock icons", isOn: $rcDockUnlimited)
                }
                #endif

                Section(header: HeaderLabel(text: "Purge System Data", icon: "flame"), footer: Text("Automatically triggers iOS maintenanced to purge System Data caches. Sets the date forward temporarily, waits for purge, then restores your real date. Sideloaded apps stay safe. Can free tens of GB.")) {
                    if !purgeRunning {
                        Button {
                            startPurge()
                        } label: {
                            Label("Start System Data Purge", systemImage: "flame.fill")
                        }
                        .disabled(!mgr.dsready)
                    }

                    if !mgr.dsready && !purgeRunning {
                        Text("Requires kernel R/W. Run the exploit first.")
                            .font(.caption)
                            .foregroundColor(.red)
                    }

                    if purgeRunning || purgeStep > 0 {
                        VStack(alignment: .leading, spacing: 8) {
                            purgeStepRow(1, "Saving real date & enabling Airplane Mode...", done: purgeStep > 1)
                            purgeStepRow(2, "Setting date +1 year...", done: purgeStep > 2)
                            purgeStepRow(3, purgeCountdown > 0 && purgeStep == 3 ? "Waiting \(purgeCountdown)s for maintenanced..." : "Waiting 65s for maintenanced...", done: purgeStep > 3)
                            purgeStepRow(4, "Setting date +3 months...", done: purgeStep > 4)
                            purgeStepRow(5, purgeCountdown > 0 && purgeStep == 5 ? "Waiting \(purgeCountdown)s for second pass..." : "Waiting 65s for second pass...", done: purgeStep > 5)
                            purgeStepRow(6, "Restoring real date...", done: purgeStep > 6)
                            purgeStepRow(7, "Done!", done: purgeStep > 7)
                        }
                        .font(.footnote)
                        .padding(.vertical, 4)
                    }

                    if let purgeStatus {
                        Text(purgeStatus)
                            .font(.footnote)
                            .foregroundColor(purgeStep > 7 ? .green : .secondary)
                    }

                    if purgeRunning {
                        Button("Cancel & Restore Date", role: .destructive) {
                            cancelPurge()
                        }
                    }
                }

                Section(header: HeaderLabel(text: "Reset", icon: "trash.circle"), footer: Text("Searches all locations where lara stores data (sandbox and system paths) and deletes everything. Use this instead of resetting your phone.")) {
                    Button(role: .destructive) {
                        guard !nuking else { return }
                        showNukeConfirm = true
                    } label: {
                        HStack {
                            Label("Delete All System Data", systemImage: "xmark.bin.fill")
                            Spacer()
                            if nuking { ProgressView() }
                        }
                    }
                    .disabled(nuking)
                    .alert("Delete ALL lara data?", isPresented: $showNukeConfirm) {
                        Button("Cancel", role: .cancel) {}
                        Button("Delete Everything", role: .destructive) {
                            nukeAllData()
                        }
                    } message: {
                        Text("This will delete ALL data lara has stored — sandbox AND system paths: crash logs, system caches, feature flags, managed preferences, diagnostics, icon themes, offset profiles, and more. This can free tens of GB. Cannot be undone.")
                    }
                    if let nukeStatus {
                        Text(nukeStatus)
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("Settings")
            .fileImporter(isPresented: $showkcacheimport, allowedContentTypes: [.data], allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    importingkcache = true
                    DispatchQueue.global(qos: .userInitiated).async {
                        var ok = false
                        let shouldStopAccess = url.startAccessingSecurityScopedResource()
                        defer {
                            if shouldStopAccess {
                                url.stopAccessingSecurityScopedResource()
                            }
                        }
                        let fm = FileManager.default
                        if let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first {
                            let dest = docs.appendingPathComponent("kernelcache")
                            do {
                                if fm.fileExists(atPath: dest.path) {
                                    try fm.removeItem(at: dest)
                                }
                                try fm.copyItem(at: url, to: dest)
                                ok = dlkcache()
                            } catch {
                                print("failed to import kernelcache: \(error)")
                                ok = false
                            }
                        }
                        DispatchQueue.main.async {
                            mgr.hasOffsets = ok
                            importingkcache = false
                        }
                    }
                case .failure:
                    break
                }
            }
        }
    }
    
    private func clearKcacheData() {
        let fm = FileManager.default
        
        UserDefaults.standard.removeObject(forKey: "lara.kernelcache_path")
        UserDefaults.standard.removeObject(forKey: "lara.kernelcache_size")
        
        let docsPath = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let kernelcacheDocPath = docsPath.appendingPathComponent("kernelcache")
        
        do {
            if fm.fileExists(atPath: kernelcacheDocPath.path) {
                try fm.removeItem(at: kernelcacheDocPath)
                mgr.logmsg("Deleted kernelcache from Documents")
            }
        } catch {
            mgr.logmsg("Failed to delete kernelcache: \(error.localizedDescription)")
        }
        
        let tempPath = NSTemporaryDirectory()
        let tempFiles = ["kernelcache.release.ipad", "kernelcache.release.iphone", "kernelcache.release.ipad3", "kernelcache.release.iphone14,3"]
        
        for file in tempFiles {
            let path = tempPath + file
            do {
                if fm.fileExists(atPath: path) {
                    try fm.removeItem(atPath: path)
                    mgr.logmsg("Deleted temp kernelcache: \(file)")
                }
            } catch {
                mgr.logmsg("Failed to delete \(file): \(error.localizedDescription)")
            }
        }
        
        mgr.logmsg("Kernelcache data cleared")
        mgr.hasOffsets = false
    }

    private func nukeAllData() {
        nuking = true
        nukeStatus = "Scanning for data..."

        DispatchQueue.global(qos: .userInitiated).async {
            let fm = FileManager.default
            var deleted = 0
            var failed = 0
            var freedDesc: [String] = []

            func nuke(_ path: String, label: String) {
                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: path, isDirectory: &isDir) else { return }
                do {
                    if isDir.boolValue {
                        let children = (try? fm.contentsOfDirectory(atPath: path)) ?? []
                        for child in children {
                            try fm.removeItem(atPath: path + "/" + child)
                            deleted += 1
                        }
                    } else {
                        try fm.removeItem(atPath: path)
                        deleted += 1
                    }
                    freedDesc.append(label)
                } catch {
                    failed += 1
                }
            }

            // 1. App sandbox: Documents
            if let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first {
                nuke(docs.path, label: "Documents")
            }

            // 2. App sandbox: Library/Caches
            if let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first {
                nuke(caches.path, label: "Caches")
            }

            // 3. App sandbox: Library/Application Support (LaraRecipes etc.)
            if let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
                nuke(appSupport.path, label: "App Support")
            }

            // 4. App sandbox: tmp
            let tmp = NSTemporaryDirectory()
            nuke(tmp, label: "tmp")

            // 5. System path: lara icon theme storage
            nuke("/var/mobile/.DO-NOT-DELETE-lara", label: "Icon Themes")
            nuke("/private/var/mobile/.DO-NOT-DELETE-lara", label: "Icon Themes")

            // 6. Offset profiles cache
            if let caches = fm.urls(for: .cachesDirectory, in: .userDomainMask).first {
                let profilesCache = caches.appendingPathComponent("offsets_profiles").path
                nuke(profilesCache, label: "Offset profiles")
            }

            // 7. UserDefaults
            if let bundleID = Bundle.main.bundleIdentifier {
                UserDefaults.standard.removePersistentDomain(forName: bundleID)
                UserDefaults.standard.synchronize()
                freedDesc.append("Preferences")
            }

            // ── System paths (requires sandbox escape / kRW) ──

            // 8. Crash reporter logs (can be huge)
            nuke("/private/var/mobile/Library/Logs/CrashReporter", label: "CrashReporter (mobile)")
            nuke("/private/var/logs/CrashReporter", label: "CrashReporter (system)")
            nuke("/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.osanalytics/Library/Logs/CrashReporter", label: "CrashReporter (osanalytics)")

            // 9. System log caches
            nuke("/private/var/mobile/Library/Logs", label: "Mobile Logs")
            nuke("/private/var/logs", label: "System Logs")

            // 10. Mobile Caches
            nuke("/private/var/mobile/Library/Caches", label: "Mobile Caches")

            // 11. Feature flags written by lara
            nuke("/private/var/preferences/FeatureFlags/Domain", label: "Feature Flags")

            // 12. Managed Preferences written by lara
            let managedPrefs = "/var/Managed Preferences/mobile"
            for name in ["com.apple.springboard.plist", ".GlobalPreferences.plist",
                         "com.apple.sharingd.plist", "com.apple.backboardd.plist",
                         "com.apple.CoreMotion.plist", "com.apple.Pasteboard.plist",
                         "com.apple.mobilenotes.plist", "com.apple.UIKit.plist",
                         "com.apple.AppStore.plist"] {
                let p = managedPrefs + "/" + name
                if fm.fileExists(atPath: p) {
                    do { try fm.removeItem(atPath: p); deleted += 1 } catch { failed += 1 }
                }
            }
            freedDesc.append("Managed Prefs")

            // 13. Lara-specific system breadcrumbs
            nuke("/private/var/mobile/Library/Preferences/lara-sbx-access.txt", label: "sbx marker")
            nuke("/var/mobile/.rooootwashere", label: "root marker")

            // 14. MobileGestalt backup
            let mgBackup = "/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches/com.apple.MobileGestalt.plist.bak"
            if fm.fileExists(atPath: mgBackup) {
                do { try fm.removeItem(atPath: mgBackup); deleted += 1; freedDesc.append("MG backup") } catch { failed += 1 }
            }

            // 15. Screen Time backup
            nuke("/var/mobile/Library/Preferences/com.apple.ScreenTimeAgent.plist.bak", label: "ScreenTime backup")

            // 16. Cyanide socket
            nuke("/private/var/mobile/Library/Caches/com.zeroxjf.cyanide.vphone-springboard.sock", label: "Cyanide socket")

            // 17. OS analytics & diagnostics
            nuke("/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.osanalytics/Library/Logs", label: "OS Analytics")
            nuke("/private/var/mobile/Library/Logs/DiagnosticReports", label: "Diagnostic Reports")

            // 18. SplashBoard snapshots (app screenshots, can be GB)
            nuke("/var/mobile/Library/SplashBoard/Snapshots", label: "SplashBoard Snapshots")

            // 19. Saved Application State
            nuke("/var/mobile/Library/Saved Application State", label: "Saved App State")

            // 20. /var/tmp (exploit staging area)
            nuke("/var/tmp", label: "/var/tmp")
            nuke("/private/var/tmp", label: "/private/var/tmp")

            // 21. Root caches
            nuke("/var/root/Library/Caches", label: "Root Caches")

            // 22. Mobile WebKit data
            nuke("/var/mobile/Library/WebKit", label: "WebKit data")

            // 23. Mobile cookies
            nuke("/var/mobile/Library/Cookies", label: "Cookies")

            // 24. Mobile Application Support containers
            nuke("/var/mobile/Library/Application Support/Containers", label: "App Support Containers")

            // 25. User configuration profiles
            nuke("/var/mobile/Library/UserConfigurationProfiles/PublicInfo", label: "Config Profiles")

            // 26. Mobile Media jailbreak residue
            for name in ["Cydia", "CatScript", "TouchSprite", ".Trash", "spirit",
                         "install", "p0laris", "Divise", "AppRank", "KDTScript"] {
                let p = "/var/mobile/Media/" + name
                if fm.fileExists(atPath: p) {
                    do { try fm.removeItem(atPath: p); deleted += 1 } catch { failed += 1 }
                }
            }

            // 27. Mobile Library jailbreak residue
            for name in ["Sileo", "Filza", "Flex3", "SBSettings", "RootHide",
                         "iCleaner", "Terminal", "varClean", "ADManager"] {
                let p = "/var/mobile/Library/" + name
                if fm.fileExists(atPath: p) {
                    do { try fm.removeItem(atPath: p); deleted += 1 } catch { failed += 1 }
                }
            }

            // 28. Jailbreak breadcrumbs at /var/mobile
            for name in ["log.txt", ".ekenablelogging", ".eksafemode",
                         ".serotonin_hidetext", ".TrollApps", "Serotonin.jp2"] {
                let p = "/var/mobile/" + name
                if fm.fileExists(atPath: p) {
                    do { try fm.removeItem(atPath: p); deleted += 1 } catch { failed += 1 }
                }
            }

            // 29. /var jailbreak residue
            for name in ["stash", "alternatives", "ap", "apt", "bin", "bzip2",
                         "cache", "dpkg", "etc", "gzip", "local", "lib", "Lib",
                         "libexec", "LIY", "Liy", "newuser", "profile", "sbin",
                         "sh", "share", "ssh", "sudo_logsrvd.conf", "suid_profile",
                         "sy", "usr", "zlogin", "zlogout", "zprofile", "zshenv",
                         "zshrc", "master.passwd", ".keep_symlinks"] {
                let p = "/var/" + name
                if fm.fileExists(atPath: p) {
                    do { try fm.removeItem(atPath: p); deleted += 1 } catch { failed += 1 }
                }
            }
            freedDesc.append("JB residue")

            // 30. MobileIdentityData
            nuke("/private/var/db/MobileIdentityData/Rejections.plist", label: "MobileIdentity Rejections")
            nuke("/private/var/db/MobileIdentityData/AuthListBannedUpps.plist", label: "MobileIdentity Banned")
            nuke("/private/var/db/MobileIdentityData/AuthListBannedCdHashes.plist", label: "MobileIdentity CdHashes")

            // 31. FrontBoard application state DB
            nuke("/var/mobile/Library/FrontBoard/applicationState.db", label: "FrontBoard DB")
            nuke("/var/mobile/Library/FrontBoard/applicationState.db-wal", label: "FrontBoard WAL")
            nuke("/var/mobile/Library/FrontBoard/applicationState.db-shm", label: "FrontBoard SHM")

            // 32. Lara-written preferences
            for name in ["com.apple.ScreenTimeAgent.plist",
                         "com.apple.softwareupdateservicesd.plist",
                         "com.apple.MobileSoftwareUpdate.plist",
                         "com.ryannair05.cylinder.plist",
                         "com.apple.NanoRegistry.plist",
                         "com.apple.nanoregistryd.plist",
                         "com.apple.springboard.plist",
                         ".GlobalPreferences.plist"] {
                let p = "/private/var/mobile/Library/Preferences/" + name
                if fm.fileExists(atPath: p) {
                    do { try fm.removeItem(atPath: p); deleted += 1 } catch { failed += 1 }
                }
            }

            // 33. Find OUR app container by bundle ID and nuke it entirely
            let bundleID = Bundle.main.bundleIdentifier ?? "com.revealer.terminus"
            let dataFolder = "/private/var/mobile/Containers/Data/Application"
            if let containers = try? fm.contentsOfDirectory(atPath: dataFolder) {
                for uuid in containers {
                    let metaPlist = dataFolder + "/" + uuid + "/.com.apple.mobile_container_manager.metadata.plist"
                    if let data = NSDictionary(contentsOfFile: metaPlist),
                       let bid = data["MCMMetadataIdentifier"] as? String,
                       bid == bundleID {
                        let containerPath = dataFolder + "/" + uuid
                        nuke(containerPath, label: "App Container (\(uuid.prefix(8)))")
                    }
                }
            }

            // 34. Shared system group containers used by lara
            let sharedBase = "/private/var/containers/Shared/SystemGroup"
            for group in ["systemgroup.com.apple.mobilegestaltcache",
                          "systemgroup.com.apple.osanalytics",
                          "systemgroup.com.apple.configurationprofiles"] {
                nuke(sharedBase + "/" + group, label: "Shared: \(group.components(separatedBy: ".").last ?? group)")
            }

            DispatchQueue.main.async {
                mgr.hasOffsets = false
                nuking = false
                if freedDesc.isEmpty && deleted == 0 {
                    nukeStatus = "No data found to delete."
                } else {
                    let areas = freedDesc.joined(separator: ", ")
                    nukeStatus = "Deleted \(deleted) item(s) from: \(areas)." + (failed > 0 ? " \(failed) failed." : "")
                }
                mgr.logmsg("(nuke) \(nukeStatus ?? "")")
            }
        }
    }

    @ViewBuilder
    private func purgeStepRow(_ step: Int, _ text: String, done: Bool) -> some View {
        HStack(spacing: 6) {
            if done {
                Image(systemName: "checkmark.circle.fill").foregroundColor(.green).font(.caption)
            } else if purgeStep == step && purgeRunning {
                if purgeCountdown > 0 {
                    Text("\(purgeCountdown)s")
                        .font(.caption2.monospacedDigit().bold())
                        .foregroundColor(.orange)
                        .frame(width: 24)
                } else {
                    Image(systemName: "arrow.right.circle.fill").foregroundColor(.orange).font(.caption)
                }
            } else {
                Image(systemName: "\(step).circle").foregroundColor(.secondary).font(.caption)
            }
            Text(text)
                .foregroundColor(done ? .green : (purgeStep == step && purgeRunning ? .primary : .secondary))
        }
    }

    private func cancelPurge() {
        purgeTimer?.invalidate()
        purgeTimer = nil
        purgeRunning = false
        purgeCountdown = 0
        datepurge_restore_real_time()
        purgeStatus = "Cancelled. Date restored."
        purgeStep = 0
    }

    private func startPurge() {
        purgeRunning = true
        purgeStep = 1
        purgeStatus = "DO NOT lock your phone or open other apps!"
        purgeCountdown = 0

        DispatchQueue.global(qos: .userInitiated).async {
            datepurge_save_real_time()

            DispatchQueue.main.async {
                purgeStep = 2
                purgeStatus = "Setting date +1 year..."
            }

            let ok1 = datepurge_set_forward_years(1)

            DispatchQueue.main.async {
                if !ok1 {
                    purgeStatus = "Failed to set date. Is the exploit still active?"
                    purgeRunning = false
                    purgeStep = 0
                    return
                }
                purgeStep = 3
                purgeCountdown = 65
                purgeStatus = "DO NOT lock your phone! Waiting for maintenanced..."
                startCountdown {
                    DispatchQueue.global(qos: .userInitiated).async {
                        DispatchQueue.main.async {
                            purgeStep = 4
                            purgeStatus = "Setting date +3 months..."
                        }
                        let ok2 = datepurge_set_forward_months(3)
                        DispatchQueue.main.async {
                            if !ok2 {
                                purgeStatus = "Failed second date set. Restoring..."
                                datepurge_restore_real_time()
                                purgeRunning = false
                                purgeStep = 0
                                return
                            }
                            purgeStep = 5
                            purgeCountdown = 65
                            purgeStatus = "DO NOT lock your phone! Second maintenanced pass..."
                            startCountdown {
                                DispatchQueue.global(qos: .userInitiated).async {
                                    DispatchQueue.main.async {
                                        purgeStep = 6
                                        purgeStatus = "Restoring your real date..."
                                    }
                                    let ok3 = datepurge_restore_real_time()
                                    DispatchQueue.main.async {
                                        purgeStep = 8
                                        purgeRunning = false
                                        if ok3 {
                                            purgeStatus = "Done! System Data should be much lower. Check Settings > General > iPhone Storage. Turn off Airplane Mode."
                                        } else {
                                            purgeStatus = "Purge done but date restore failed. Go to Settings > General > Date & Time > Set Automatically."
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func startCountdown(completion: @escaping () -> Void) {
        purgeTimer?.invalidate()
        purgeTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { timer in
            if purgeCountdown > 1 {
                purgeCountdown -= 1
            } else {
                purgeCountdown = 0
                timer.invalidate()
                purgeTimer = nil
                completion()
            }
        }
    }
}
