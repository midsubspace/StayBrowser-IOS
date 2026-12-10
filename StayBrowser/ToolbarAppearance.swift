import UIKit

struct ToolbarAppearance: Codable {
    var top = false
    var height = 60.0
    var iconSize = 21.0
    var spacing = 0.0
    var backgroundOpacity = 1.0
    var iconOpacity = 1.0
    var rounding = 0.0
    var background = "060E17"
    var foreground = "FFFFFF"
    var labels = false
    var blur = false
    var border = false
    var haptics = true
    var icons: [String: String] = [:]
    static let key = "toolbarAppearance.v1"
    static func load(_ defaults: UserDefaults) -> Self {
        guard let data = defaults.data(forKey: key), let value = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return value
    }
    func save(_ defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
    static func color(_ hex: String) -> UIColor {
        let value = UInt32(hex, radix: 16) ?? 0
        return UIColor(red: CGFloat((value >> 16) & 255)/255, green: CGFloat((value >> 8) & 255)/255, blue: CGFloat(value & 255)/255, alpha: 1)
    }
    func style(_ view: UIView) {
        view.backgroundColor = Self.color(background).withAlphaComponent(backgroundOpacity)
        view.layer.cornerRadius = rounding
        view.clipsToBounds = true
        view.layer.borderWidth = border ? 1 : 0
        view.layer.borderColor = Self.color(foreground).withAlphaComponent(0.35).cgColor
        view.subviews.filter { $0 is UIVisualEffectView }.forEach { $0.removeFromSuperview() }
        if blur {
            let effect = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterialDark))
            effect.frame = view.bounds
            effect.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            effect.isUserInteractionEnabled = false
            view.insertSubview(effect, at: 0)
        }
    }
    func style(_ button: UIButton, binding: NavigationBinding, count: Int) {
        let symbol = icons[binding.button.rawValue] ?? binding.button.symbol
        var config = UIButton.Configuration.plain()
        config.image = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: iconSize))
        config.baseForegroundColor = Self.color(foreground).withAlphaComponent(iconOpacity)
        config.imagePlacement = labels ? .top : .leading
        config.imagePadding = 2
        config.contentInsets = .zero
        if labels { config.title = binding.button.action.title }
        if binding.button == .tabs { config.title = labels ? "Tabs (\(count))" : "\(count)" }
        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var outgoing = incoming
            outgoing.font = .systemFont(ofSize: 10)
            return outgoing
        }
        button.configuration = config
    }
}
