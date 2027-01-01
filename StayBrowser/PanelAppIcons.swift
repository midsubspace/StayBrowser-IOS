import UIKit

extension Panel {
    func renderAppIconChoices() {
        heading("App icon")
        let app = UIApplication.shared
        guard app.supportsAlternateIcons else {
            aboutText("Alternate icons are unavailable on this installation.")
            return
        }
        let choices: [(String, String, String?)] = [
            ("Eternal Gold (Default)", "Gold", nil),
            ("Sapphire", "Sapphire", "IconSapphire"),
            ("Amethyst", "Amethyst", "IconAmethyst"),
            ("Emerald", "Emerald", "IconEmerald"),
            ("Crimson", "Crimson", "IconCrimson"),
            ("Platinum", "Platinum", "IconPlatinum"),
            ("Rose Gold", "RoseGold", "IconRoseGold"),
            ("Obsidian", "Obsidian", "IconObsidian")
        ]
        for (title, color, name) in choices {
            let row = UIStackView()
            row.axis = .horizontal
            row.alignment = .center
            row.spacing = 12
            let preview = UIImageView(image: UIImage(named: "Preview" + color))
            preview.contentMode = .scaleAspectFit
            preview.layer.cornerRadius = 12
            preview.clipsToBounds = true
            preview.widthAnchor.constraint(equalToConstant: 54).isActive = true
            preview.heightAnchor.constraint(equalToConstant: 54).isActive = true
            row.addArrangedSubview(preview)
            let selected = app.alternateIconName == name
            let choice = button(title, selected ? "checkmark.circle.fill" : "circle") { [weak self] in
                guard !selected else { return }
                app.setAlternateIconName(name) { error in
                    DispatchQueue.main.async {
                        guard let self = self else { return }
                        if let error = error {
                            let alert = UIAlertController(title: "Icon change failed", message: error.localizedDescription, preferredStyle: .alert)
                            alert.addAction(UIAlertAction(title: "OK", style: .default))
                            self.present(alert, animated: true)
                        } else {
                            self.render()
                        }
                    }
                }
            }
            row.addArrangedSubview(choice)
            stack.addArrangedSubview(row)
        }
    }
}
