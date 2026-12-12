import Foundation

let suite = "StayBrowserTests." + UUID().uuidString
let defaults = UserDefaults(suiteName: suite)!
defer { defaults.removePersistentDomain(forName: suite) }
let storage = BrowserStorage(defaults: defaults)
func check(_ condition: @autoclosure () -> Bool, _ name: String) {
    guard condition() else { fatalError("FAIL: " + name) }
    print("PASS: " + name)
}
defaults.set(["https://example.com", "invalid", "https://example.org"], forKey: "sessionURLs")
defaults.set(2, forKey: "sessionSelected")
let migrated = storage.loadSession()
check(migrated.tabs.count == 2, "legacy migration filters invalid URLs")
check(migrated.selectedID == migrated.tabs.last?.id, "legacy selected tab preserved")
storage.saveSession(migrated)
check(storage.loadSession().tabs.map { $0.id } == migrated.tabs.map { $0.id }, "stable tab IDs")
let next = BrowserSessionRecord(tabs: [migrated.tabs[0]], selectedID: migrated.tabs[0].id)
storage.saveSession(next)
let corrupt = Data("broken".utf8)
defaults.set(corrupt, forKey: BrowserStorage.sessionKey)
check(storage.loadSession().tabs.count == 2, "previous session recovery")
storage.saveSession(next)
check(defaults.data(forKey: BrowserStorage.sessionKey + ".recovery") == corrupt, "corrupt record retained")
check(!BrowserStorage.validSession(BrowserSessionRecord(tabs: [next.tabs[0], next.tabs[0]], selectedID: next.selectedID)), "duplicate IDs rejected")
check(!BrowserStorage.validSession(BrowserSessionRecord(tabs: next.tabs, selectedID: UUID())), "invalid selection rejected")
let empty = BrowserSessionRecord(tabs: [], selectedID: nil)
storage.saveSession(empty)
check(storage.loadSession().tabs.isEmpty, "empty session does not resurrect legacy URLs")
struct BookmarkFixture: Codable, Equatable { var name: String; var url: String; var folder: String? }
let bookmark = BookmarkFixture(name: "Example", url: "https://example.com", folder: "Reading")
storage.saveBookmarks([bookmark])
check(storage.loadBookmarks(BookmarkFixture.self) == [bookmark], "bookmark round trip")
storage.saveBookmarks([BookmarkFixture]())
defaults.set(corrupt, forKey: "bookmarks")
check(storage.loadBookmarks(BookmarkFixture.self) == [bookmark], "bookmark recovery")
let sites = WebsitePreferenceStore(sites: ["example.com": WebsitePreferences(textScale: 125)])
storage.saveWebsitePreferences(sites)
check(storage.loadWebsitePreferences().sites["example.com"]?.textScale == 125, "website preference round trip")
storage.saveWebsitePreferences(WebsitePreferenceStore(sites: ["example.com": WebsitePreferences(textScale: 999)]))
check(storage.loadWebsitePreferences().sites["example.com"]?.textScale == 125, "invalid text scale rejected")
check(BrowserStorage.websiteKey(URL(string: "https://EXAMPLE.COM/path")!) == "example.com", "normalized host")
let privateTab = BrowserTabRecord(url: "https://private.example")
let filtered = BrowserStorage.persistentSession(tabs: [next.tabs[0], privateTab], selectedID: privateTab.id, privateIDs: [privateTab.id])
check(filtered.tabs.map { $0.id } == [next.tabs[0].id], "private tab excluded")
check(filtered.selectedID == next.tabs[0].id, "private selection replaced")
let privateOnly = BrowserStorage.persistentSession(tabs: [privateTab], selectedID: privateTab.id, privateIDs: [privateTab.id])
check(privateOnly.tabs.isEmpty && privateOnly.selectedID == nil, "private-only session excluded")
print("Storage regression tests passed")

let standard = NavigationConfiguration.standard()
check(standard.valid && standard.buttons.count == 5, "default navigation preserved")
check(standard.binding(.bookmarks).hold == .save, "bookmark hold preserved")
defaults.set("history", forKey: "menuHoldAction")
check(NavigationConfiguration.load(defaults).binding(.menu).hold == .history, "legacy menu hold migrated")
var navigation = standard
navigation.buttons.append(.init(button: .quick, tap: .quick, hold: .volume))
check(navigation.save(defaults), "quick controls configuration saves")
check(NavigationConfiguration.load(defaults).binding(.quick).hold == .volume, "custom action round trip")
navigation.buttons.removeAll { $0.tap == .menu }
check(!navigation.save(defaults), "menu lockout rejected")
navigation = standard
navigation.buttons.append(standard.buttons[0])
check(!navigation.valid, "duplicate toolbar buttons rejected")
check(NavigationConfiguration.load(defaults).binding(.quick).tap == .quick, "invalid save preserves configuration")
defaults.set(corrupt, forKey: NavigationConfiguration.key)
check(NavigationConfiguration.load(defaults).valid, "corrupt navigation fallback")
print("Navigation regression tests passed")

let group = BrowserTabGroup(name: "Reading", icon: "book")
storage.saveGroups([group])
check(storage.loadGroups().first?.id == group.id, "tab group stable ID")
check(storage.loadGroups().first?.icon == "book", "tab group icon persists")
storage.saveGroups([group, group])
check(storage.loadGroups().count == 1, "duplicate group rejected")
var grouped = next.tabs[0]
grouped.groupID = group.id
storage.saveSession(BrowserSessionRecord(tabs: [grouped], selectedID: grouped.id))
check(storage.loadSession().tabs.first?.groupID == group.id, "group membership persists")

grouped.pinned = true
storage.saveSession(BrowserSessionRecord(tabs: [grouped], selectedID: grouped.id))
check(storage.loadSession().tabs.first?.pinned == true, "pinned tab persists")
check(storage.loadSession().tabs.first?.groupID == group.id, "pin preserves group membership")
grouped.pinned = false
storage.saveSession(BrowserSessionRecord(tabs: [grouped], selectedID: grouped.id))
check(storage.loadSession().tabs.first?.pinned == false, "unpin persists")

let searchPrefs = SearchPreferences(defaults: storage.defaults)
check(searchPrefs.engine(false) == .google, "regular default Google")
check(searchPrefs.engine(true) == .duckduckgo, "private default DuckDuckGo")
check(searchPrefs.url("a & b", privateMode: true)?.absoluteString.contains("a%20%26%20b") == true, "search query encoded")
check(SearchPreferences.validTemplate("https://example.com/?q={query}"), "valid custom search")
check(!SearchPreferences.validTemplate("http://example.com/?q={query}"), "reject insecure custom search")
storage.defaults.set("bing", forKey: searchPrefs.key(false))
check(searchPrefs.engine(false) == .bing && searchPrefs.engine(true) == .duckduckgo, "independent engines")

var detailed = BrowserTabRecord(url: "https://example.org/reading", title: "Reading", customName: "My reading", scrollX: 12, scrollY: 420, pinned: true, groupID: group.id)
let privateDetailed = BrowserTabRecord(url: "https://private.example/secret", title: "Private title", customName: "Private name", scrollX: 9, scrollY: 99)
let safe = BrowserStorage.persistentSession(tabs: [detailed, privateDetailed], selectedID: privateDetailed.id, privateIDs: [privateDetailed.id])
storage.saveSession(safe)
let roundTrip = storage.loadSession()
check(roundTrip.tabs.first?.customName == "My reading" && roundTrip.tabs.first?.scrollY == 420 && roundTrip.tabs.first?.pinned == true, "session metadata round trip")
let encoded = String(data: defaults.data(forKey: BrowserStorage.sessionKey)!, encoding: .utf8)!
check(!encoded.contains("private.example") && !encoded.contains("Private name") && !encoded.contains("Private title"), "private metadata excluded from persisted session")
detailed.scrollY = .infinity
check(!BrowserStorage.validSession(BrowserSessionRecord(tabs: [detailed], selectedID: detailed.id)), "nonfinite scroll rejected")
for invalid in ["file:///tmp/test", "javascript:alert(1)", "https://", ""] { check(!BrowserStorage.validURL(invalid), "reject invalid URL " + invalid) }
struct ModernBookmarkFixture: Codable { var name: String; var url: String; var folder: String?; var id: UUID?; var created: Date? }
let legacyData = try! JSONEncoder().encode([bookmark])
let modern = try! JSONDecoder().decode([ModernBookmarkFixture].self, from: legacyData)
check(modern.first?.folder == "Reading" && modern.first?.id == nil && modern.first?.created == nil, "legacy bookmark migration preserves unknown dates")
print("Integration regression tests passed")

var fontFixture = WebsiteFontSettings()
check(fontFixture.css().isEmpty, "fonts disabled by default")
fontFixture.enabled = true
check(fontFixture.css().contains("StayOpenDyslexic"), "OpenDyslexic CSS")
var fontStore = WebsiteFontStore(); fontStore.global = fontFixture
var overrideFont = WebsiteFontSettings(); overrideFont.family = "Georgia"; overrideFont.enabled = true
fontStore.sites["example.org"] = overrideFont
fontStore.save(defaults)
check(WebsiteFontStore.load(defaults).effective(host: "example.org").family == "Georgia", "site font override")
check(WebsiteFontStore.load(defaults).effective(host: "other.org").family == "OpenDyslexic", "global font fallback")
fontFixture.family = "invalid"; check(!fontFixture.valid && fontFixture.css().isEmpty, "invalid font rejected")

var translationNavigation = NavigationConfiguration.standard()
translationNavigation.buttons.append(.init(button: .translate, tap: .translate, hold: .originalText))
check(translationNavigation.save(defaults), "translation navigation saves")
check(NavigationConfiguration.load(defaults).binding(.translate).hold == .originalText, "translation hold round trip")
check(NavigationAction(rawValue: "translateSelection") == .translateSelection, "selection action registered")
check(NavigationAction(rawValue: "cancelTranslation") == .cancelTranslation, "cancel action registered")

var dark=WebsiteDarkSettings()
check(dark.css(systemDark:true,nativeSupported:false).isEmpty,"website original default")
dark.mode = .amoled
check(dark.css(systemDark:true,nativeSupported:false).contains("#000000"),"AMOLED black")
dark.mode = .automatic
check(dark.css(systemDark:false,nativeSupported:false).isEmpty,"automatic light preserves original")
check(dark.css(systemDark:true,nativeSupported:true).contains("color-scheme:dark"),"native dark preference")
var darkStore=WebsiteDarkStore();darkStore.sites["example.org"]=dark;darkStore.save(defaults)
check(WebsiteDarkStore.load(defaults).effective(host:"EXAMPLE.ORG").mode == .automatic,"site appearance persists")
check(WebsiteDarkStore.load(defaults).effective(host:"other.org").mode == .original,"global appearance unchanged")
check(!WebsiteDarkSettings.validColor("#oops"),"invalid color rejected")

for mode in WebsiteAppearanceMode.allCases {
    var fixture=WebsiteDarkSettings();fixture.mode=mode
    check(fixture.valid,"valid appearance mode "+mode.rawValue)
    if mode != .original {check(!fixture.css(systemDark:true,nativeSupported:false).isEmpty,"appearance CSS "+mode.rawValue)}
}
var mediaFixture=WebsiteDarkSettings();mediaFixture.mode = .forcedDark
check(!mediaFixture.css(systemDark:true,nativeSupported:false).contains("filter:"),"default media filters untouched")
mediaFixture.imageDimming=30
check(mediaFixture.css(systemDark:true,nativeSupported:false).contains("brightness(70%)"),"media dimming")
mediaFixture.imageDimming=81
check(!mediaFixture.valid && mediaFixture.css(systemDark:true,nativeSupported:false).isEmpty,"invalid dimming rejected")
var darkNavigation=NavigationConfiguration.standard();darkNavigation.buttons.append(.init(button:.darkMode,tap:.darkMode,hold:.darkSettings))
check(darkNavigation.save(defaults),"dark navigation saves")
check(NavigationConfiguration.load(defaults).binding(.darkMode).hold == .darkSettings,"dark hold persists")

var reading=ReadingStore();let readingURL="https://example.org/chapter"
reading.put(ReadingPosition(url:readingURL,name:"auto",y:50,fraction:0.5))
reading.put(ReadingPosition(url:readingURL,name:"auto",y:60,fraction:0.6))
reading.put(ReadingPosition(url:readingURL,name:"manual",y:20,fraction:0.2,manual:true))
check(reading.positions.count==2,"automatic replaces, manual retained")
reading.save(defaults)
check(ReadingStore.load(defaults).positions.count==2,"reading persistence")
var invalidReading=ReadingPreferences();invalidReading.zoom=201
check(!invalidReading.valid,"invalid zoom")

var retentionFixture=ReadingStore()
retentionFixture.global.days=7
let oldDate=Date(timeIntervalSince1970:100)
let testNow=oldDate.addingTimeInterval(8*86400)
retentionFixture.put(ReadingPosition(url:readingURL,name:"expired",y:20,fraction:0.2,date:oldDate))
retentionFixture.put(ReadingPosition(url:readingURL,name:"manual",y:20,fraction:0.2,date:oldDate,manual:true))
retentionFixture.prune(now:testNow)
check(retentionFixture.positions.count==1 && retentionFixture.positions[0].manual,"retention preserves manual markers")
var siteReading=ReadingPreferences();siteReading.desktop=true;siteReading.zoom=150
retentionFixture.sites["example.org"]=siteReading
retentionFixture.save(defaults)
check(ReadingStore.load(defaults).effective("EXAMPLE.ORG").desktop,"desktop site persistence")
check(ReadingStore.load(defaults).effective("other.org").zoom==100,"global sizing unchanged")
check(!ReadingPosition(url:"https://example.org",name:"invalid",y:Double.infinity,fraction:0.5).valid,"invalid reading offset")
check(!ReadingPosition(url:"https://example.org",name:"invalid",y:0,fraction:1.1).valid,"invalid reading fraction")

let profileMemory = ProfileMemoryStore()
let initialGeneration = profileMemory.generation
let profileBytes = Data("temporary".utf8)
check(profileMemory.write(profileBytes, key: "history", generation: initialGeneration), "profile write")
check(profileMemory.read("history") == profileBytes, "profile read")
let otherProfileMemory = ProfileMemoryStore()
check(otherProfileMemory.read("history") == nil, "profile isolation")
profileMemory.reset()
check(profileMemory.read("history") == nil, "profile reset")
check(!profileMemory.write(profileBytes, key: "history", generation: initialGeneration), "reject stale callback")

let migrationDomain = "StayBrowser.MigrationTest." + UUID().uuidString
let migrationDefaults = UserDefaults(suiteName: migrationDomain)!
migrationDefaults.set("preserve", forKey: "homepage")
let migrationBefore = migrationDefaults.persistentDomain(forName: migrationDomain)!
let migrationPlan = PersonalMigrationPlan.inspect(defaults: migrationDefaults, domain: migrationDomain)
check(migrationPlan.ready && migrationPlan.keys.contains("homepage"), "migration inventory")
check(migrationPlan == PersonalMigrationPlan.inspect(defaults: migrationDefaults, domain: migrationDomain), "migration repeatable")
check(NSDictionary(dictionary: migrationBefore).isEqual(to: migrationDefaults.persistentDomain(forName: migrationDomain)!), "migration does not mutate")
migrationDefaults.set(Data("invalid".utf8), forKey: BrowserStorage.sessionKey)
check(!PersonalMigrationPlan.inspect(defaults: migrationDefaults, domain: migrationDomain).ready, "corrupt session blocks migration")
check(migrationDefaults.data(forKey: BrowserStorage.sessionKey) == Data("invalid".utf8), "corrupt original preserved")
migrationDefaults.removePersistentDomain(forName: migrationDomain)
