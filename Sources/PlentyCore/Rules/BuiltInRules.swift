// Rules v1. Edit with care: every entry here decides whether a user's file is offered
// for removal. Additions to `denyPathPrefixes` and the exclusion lists are always safe;
// removals from them need a reason in the commit message.
enum BuiltInRules {
    static let json = #"""
    {
      "version": 1,

      "denyPathPrefixes": [
        "/System", "/usr", "/bin", "/sbin", "/private/var/db", "/Library/Apple",
        "/Applications", "~/Applications",
        "~/Documents", "~/Desktop", "~/Pictures", "~/Movies", "~/Music",
        "~/Library/Mobile Documents", "~/Library/CloudStorage",
        "~/Library/Keychains", "~/Library/Mail", "~/Library/Messages",
        "~/Library/Containers", "~/Library/Group Containers",
        "~/Library/Photos", "~/Library/Application Support/MobileSync"
      ],

      "cacheExclusions": [
        "com.apple.*", "CloudKit", "GeoServices", "FamilyCircle", "familycircled", "Metadata",
        "com.spotify.client", "Spotify",
        "Homebrew", "pip", "pnpm", "Yarn", "CocoaPods", "org.swift.swiftpm",
        "node-gyp", "pypoetry", "ms-playwright*",
        "ee.qtech.plenty", "ee.qtech.headroom", "app.headroom.mac"
      ],

      "logExclusions": [
        "DiagnosticReports", "CrashReporter", "com.apple.*", "ee.qtech.plenty", "ee.qtech.headroom", "app.headroom.mac", "Plenty", "Headroom"
      ],

      "appAliases": {
        "Google": "com.google.Chrome",
        "Firefox": "org.mozilla.firefox",
        "Mozilla": "org.mozilla.firefox",
        "BraveSoftware": "com.brave.Browser",
        "Microsoft Edge": "com.microsoft.edgemac",
        "Arc": "company.thebrowser.Browser",
        "Slack": "com.tinyspeck.slackmacgap",
        "zoom.us": "us.zoom.xos",
        "Code": "com.microsoft.VSCode",
        "Discord": "com.hnc.Discord",
        "Figma": "com.figma.Desktop",
        "Notion": "notion.id",
        "JetBrains": "com.jetbrains",
        "Adobe": "com.adobe"
      },

      "appCosts": {
        "com.google.Chrome": "Web pages load slower until the cache refills.",
        "org.mozilla.firefox": "Web pages load slower until the cache refills.",
        "com.brave.Browser": "Web pages load slower until the cache refills.",
        "com.microsoft.edgemac": "Web pages load slower until the cache refills.",
        "company.thebrowser.Browser": "Web pages load slower until the cache refills.",
        "com.tinyspeck.slackmacgap": "Slack downloads images and files again as you open them.",
        "com.microsoft.VSCode": "Extensions and language data reload on next launch.",
        "com.jetbrains": "Indexes rebuild on next launch, which can take a few minutes."
      },

      "crashReportMaxAgeDays": 30,
      "incompleteDownloadExtensions": ["crdownload", "download", "part", "partial", "opdownload"],
      "incompleteDownloadMinAgeHours": 24,
      "preferencesMinAgeMinutes": 10,

      "thresholds": {
        "criticalFreeBytes": 20000000000,
        "criticalFreeFraction": 0.10,
        "warningFreeBytes": 35000000000,
        "warningFreeFraction": 0.15,
        "hotCPUPercent": 80
      }
    }
    """#
}
