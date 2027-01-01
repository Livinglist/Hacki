import AppIntents

enum StorySource: String, AppEnum {
    case top
    case best
    case new
    case ask
    case show
    case pool
    case front
    case showNew
    case askNew
    case active
    case noobStories
    case classic
    // Keep the identifier for widgets configured with the former Jobs option.
    case whoIsHiring = "job"
    case launches

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Story Source"

    static var caseDisplayRepresentations: [StorySource: DisplayRepresentation] = [
        .top: "Top",
        .best: "Best",
        .new: "New",
        .ask: "Ask",
        .show: "Show",
        .pool: "Pool",
        .front: "Front",
        .showNew: "New Show",
        .askNew: "New Ask",
        .active: "Active",
        .noobStories: "Noob Stories",
        .classic: "Classic",
        .whoIsHiring: "Hiring",
        .launches: "Launches"
    ]

    var storyType: StoryType {
        switch self {
        case .top: return .api("topstories")
        case .best: return .api("beststories")
        case .new: return .api("newstories")
        case .ask: return .api("askstories")
        case .show: return .api("showstories")
        case .pool: return .web("pool")
        case .front: return .web("front")
        case .showNew: return .web("shownew")
        case .askNew: return .web("asknew")
        case .active: return .web("active")
        case .noobStories: return .web("noobstories")
        case .classic: return .web("classic")
        case .whoIsHiring: return .web("submitted?id=whoishiring")
        case .launches: return .web("launches")
        }
    }

    // Keep cached job postings separate from the monthly Hiring threads.
    var cacheKey: String { self == .whoIsHiring ? "whoIsHiring" : rawValue }
}
