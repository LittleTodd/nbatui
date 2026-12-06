import Foundation

struct NBATeam: Identifiable, Hashable, Sendable {
    let id: Int
    let tricode: String
    let city: String
    let name: String

    var fullName: String { "\(city) \(name)" }
}

enum NBATeams {
    static let all: [NBATeam] = [
        NBATeam(id: 1610612737, tricode: "ATL", city: "Atlanta", name: "Hawks"),
        NBATeam(id: 1610612738, tricode: "BOS", city: "Boston", name: "Celtics"),
        NBATeam(id: 1610612751, tricode: "BKN", city: "Brooklyn", name: "Nets"),
        NBATeam(id: 1610612766, tricode: "CHA", city: "Charlotte", name: "Hornets"),
        NBATeam(id: 1610612741, tricode: "CHI", city: "Chicago", name: "Bulls"),
        NBATeam(id: 1610612739, tricode: "CLE", city: "Cleveland", name: "Cavaliers"),
        NBATeam(id: 1610612742, tricode: "DAL", city: "Dallas", name: "Mavericks"),
        NBATeam(id: 1610612743, tricode: "DEN", city: "Denver", name: "Nuggets"),
        NBATeam(id: 1610612765, tricode: "DET", city: "Detroit", name: "Pistons"),
        NBATeam(id: 1610612744, tricode: "GSW", city: "Golden State", name: "Warriors"),
        NBATeam(id: 1610612745, tricode: "HOU", city: "Houston", name: "Rockets"),
        NBATeam(id: 1610612754, tricode: "IND", city: "Indiana", name: "Pacers"),
        NBATeam(id: 1610612746, tricode: "LAC", city: "LA", name: "Clippers"),
        NBATeam(id: 1610612747, tricode: "LAL", city: "Los Angeles", name: "Lakers"),
        NBATeam(id: 1610612763, tricode: "MEM", city: "Memphis", name: "Grizzlies"),
        NBATeam(id: 1610612748, tricode: "MIA", city: "Miami", name: "Heat"),
        NBATeam(id: 1610612749, tricode: "MIL", city: "Milwaukee", name: "Bucks"),
        NBATeam(id: 1610612750, tricode: "MIN", city: "Minnesota", name: "Timberwolves"),
        NBATeam(id: 1610612740, tricode: "NOP", city: "New Orleans", name: "Pelicans"),
        NBATeam(id: 1610612752, tricode: "NYK", city: "New York", name: "Knicks"),
        NBATeam(id: 1610612760, tricode: "OKC", city: "Oklahoma City", name: "Thunder"),
        NBATeam(id: 1610612753, tricode: "ORL", city: "Orlando", name: "Magic"),
        NBATeam(id: 1610612755, tricode: "PHI", city: "Philadelphia", name: "76ers"),
        NBATeam(id: 1610612756, tricode: "PHX", city: "Phoenix", name: "Suns"),
        NBATeam(id: 1610612757, tricode: "POR", city: "Portland", name: "Trail Blazers"),
        NBATeam(id: 1610612758, tricode: "SAC", city: "Sacramento", name: "Kings"),
        NBATeam(id: 1610612759, tricode: "SAS", city: "San Antonio", name: "Spurs"),
        NBATeam(id: 1610612761, tricode: "TOR", city: "Toronto", name: "Raptors"),
        NBATeam(id: 1610612762, tricode: "UTA", city: "Utah", name: "Jazz"),
        NBATeam(id: 1610612764, tricode: "WAS", city: "Washington", name: "Wizards")
    ]

    static func team(forTricode tricode: String) -> NBATeam? {
        let trimmed = tricode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return all.first { $0.tricode.caseInsensitiveCompare(trimmed) == .orderedSame }
    }
}
