//
//  SettingsContentDisplayController.swift
//  Primal
//
//  Created by Pavle Stevanović on 14.11.23..
//

import UIKit

extension String {
    static let autoPlayVideosKey = "autoPlayVideosKey"
    static let animatedAvatarsKey = "animatedAvatarsKey"
    static let fullScreenFeedKey = "fullScreenFeedKey"
    static let autoDarkModeKey = "autoDarkModeKey"
    static let hugeFontKey = "hugeFontKey"
}

struct ContentDisplaySettings {
    static var autoPlayVideos: Bool {
        get { UserDefaults.standard.bool(forKey: .autoPlayVideosKey) }
        set { UserDefaults.standard.set(newValue, forKey: .autoPlayVideosKey) }
    }
    
    static var animatedAvatars: Bool {
        get { UserDefaults.standard.bool(forKey: .animatedAvatarsKey) }
        set { UserDefaults.standard.set(newValue, forKey: .animatedAvatarsKey) }
    }
    
    static var autoDarkMode: Bool {
        get { UserDefaults.standard.bool(forKey: .autoDarkModeKey) }
        set { UserDefaults.standard.set(newValue, forKey: .autoDarkModeKey) }
    }
    
    static var hugeFonts: Bool {
        get { UserDefaults.standard.bool(forKey: .hugeFontKey) }
        set { UserDefaults.standard.setValue(newValue, forKey: .hugeFontKey) }
    }
}

final class SettingsContentDisplayController: UIViewController, Themeable {
    override func viewDidLoad() {
        super.viewDidLoad()
        setup()
    }
    
    func updateTheme() {
        view.backgroundColor = .background
        navigationItem.leftBarButtonItem = customBackButton
    }
}

private extension SettingsContentDisplayController {
    func setup() {
        title = "Content Display"
        
        let autoplay = SettingsSwitchView("Auto play videos")
        let animatedAvatars = SettingsSwitchView("Show animated avatars")
        let hugeFont = SettingsSwitchView("Use huge font for short notes")
        let translation = SettingsOptionButton(title: "Note Translation")
        
        let stack = UIStackView(axis: .vertical, [
            autoplay, SpacerView(height: 10),
            descLabel("Start playing videos automatically as you scroll the feed. Turn this off to use less network data."), SpacerView(height: 32),
            animatedAvatars, SpacerView(height: 10),
            descLabel("Switch off to disable animated avatars in feeds. Profile will continue to show the full version."), SpacerView(height: 32),
            hugeFont, SpacerView(height: 10),
            descLabel("Display short notes of up to 42 characters using an unreasonably large font."), SpacerView(height: 32),
            translation, SpacerView(height: 10),
            descLabel("Choose how notes are translated and which language to use."), SpacerView(height: 32)
        ])
        
        let scroll = UIScrollView()
        view.addSubview(scroll)
        scroll
            .pinToSuperview(edges: .horizontal)
            .pinToSuperview(edges: .bottom, padding: 56, safeArea: true)
            .pinToSuperview(edges: .top, padding: 7, safeArea: true)
        
        scroll.addSubview(stack)
        stack.pinToSuperview(edges: .horizontal, padding: 20).pinToSuperview(edges: .vertical, padding: 38)
        stack.widthAnchor.constraint(equalTo: view.widthAnchor, constant: -40).isActive = true
        
        updateTheme()
        
        autoplay.switchView.isOn = ContentDisplaySettings.autoPlayVideos
        animatedAvatars.switchView.isOn = ContentDisplaySettings.animatedAvatars
        hugeFont.switchView.isOn = ContentDisplaySettings.hugeFonts
        
        autoplay.switchView.addAction(.init(handler: { [weak autoplay] _ in
            guard let value = autoplay?.switchView.isOn else { return }
            ContentDisplaySettings.autoPlayVideos = value
        }), for: .valueChanged)
        
        animatedAvatars.switchView.addAction(.init(handler: { [weak animatedAvatars] _ in
            guard let value = animatedAvatars?.switchView.isOn else { return }
            ContentDisplaySettings.animatedAvatars = value
            ThemingManager.instance.themeDidChange()
        }), for: .valueChanged)
        
        hugeFont.switchView.addAction(.init(handler: { [weak hugeFont] _ in
            guard let value = hugeFont?.switchView.isOn else { return }
            ContentDisplaySettings.hugeFonts = value
            ThemingManager.instance.themeDidChange()
        }), for: .valueChanged)

        translation.addAction(.init(handler: { [weak self] _ in
            self?.navigationController?.pushViewController(SettingsTranslationController(), animated: true)
        }), for: .touchUpInside)
    }
    
    func descLabel(_ text: String) -> UILabel {
        let label = ThemeableLabel().setTheme { $0.textColor = .foreground3 }
        label.text = text
        label.font = .appFont(withSize: 14, weight: .regular)
        label.numberOfLines = 0
        return label
    }
}

final class SettingsSwitchView: UIView, Themeable {
    let switchView = UISwitch()
    let label = UILabel()
    
    init(_ text: String) {
        super.init(frame: .zero)
        
        updateTheme()
        
        label.font = .appFont(withSize: 16, weight: .regular)
        label.text = text
        
        let stack = UIStackView([label, UIView(), switchView])
        stack.alignment = .center
        
        addSubview(stack)
        stack.pinToSuperview(edges: .horizontal, padding: 16).centerToSuperview()
        
        layer.cornerRadius = 12
        constrainToSize(height: 48)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    func updateTheme() {
        backgroundColor = .background3
        label.textColor = .foreground
    }
}

final class SettingsTranslationController: UIViewController, Themeable {
    private let enabledView = SettingsSwitchView("Enable note translation")
    private let providerControl = UISegmentedControl(
        items: NoteTranslationProviderMode.allCases.map(\.title)
    )
    private let languageButton = UIButton(type: .system)
    private let endpointInput = TranslationSettingsInputView(
        title: "LibreTranslate endpoint",
        placeholder: "https://translate.example.com/translate"
    )
    private let apiKeyInput = TranslationSettingsInputView(
        title: "API key",
        placeholder: "Optional",
        isSecure: true
    )
    private lazy var remoteConfigurationStack = UIStackView(axis: .vertical, [
        endpointInput,
        SpacerView(height: 12),
        apiKeyInput
    ])

    private let languages: [(code: String, name: String)] = [
        ("en", "English"),
        ("de", "Deutsch"),
        ("es", "Español"),
        ("fr", "Français"),
        ("it", "Italiano"),
        ("ja", "日本語"),
        ("ko", "한국어"),
        ("pt", "Português"),
        ("ru", "Русский"),
        ("zh", "中文")
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        setup()
    }

    func updateTheme() {
        view.backgroundColor = .background
        navigationItem.leftBarButtonItem = customBackButton
        providerControl.selectedSegmentTintColor = .accent2
        languageButton.backgroundColor = .background3
        languageButton.tintColor = .foreground
    }
}

private extension SettingsTranslationController {
    func setup() {
        title = "Note Translation"

        let providerTitle = sectionLabel("Provider")
        let languageTitle = sectionLabel("Translate notes to")
        let privacy = descriptionLabel(
            "On-device translation never sends note text to a server. Automatic mode uses an installed on-device language first, then your configured LibreTranslate server. Links, Nostr identifiers, hashtags, handles, invoices, and Bitcoin addresses are protected from translation."
        )

        providerControl.addTarget(self, action: #selector(providerChanged), for: .valueChanged)
        languageButton.contentHorizontalAlignment = .leading
        languageButton.configuration = .plain()
        languageButton.configuration?.contentInsets = .init(top: 0, leading: 16, bottom: 0, trailing: 16)
        languageButton.layer.cornerRadius = 12
        languageButton.constrainToSize(height: 48)
        languageButton.showsMenuAsPrimaryAction = true

        endpointInput.textField.keyboardType = .URL
        endpointInput.textField.textContentType = .URL
        endpointInput.textField.autocapitalizationType = .none
        endpointInput.textField.autocorrectionType = .no
        endpointInput.textField.delegate = self
        apiKeyInput.textField.autocapitalizationType = .none
        apiKeyInput.textField.autocorrectionType = .no
        apiKeyInput.textField.delegate = self

        let stack = UIStackView(axis: .vertical, [
            enabledView,
            SpacerView(height: 28),
            providerTitle,
            SpacerView(height: 8),
            providerControl,
            SpacerView(height: 28),
            languageTitle,
            SpacerView(height: 8),
            languageButton,
            SpacerView(height: 28),
            remoteConfigurationStack,
            SpacerView(height: 16),
            privacy
        ])

        let scroll = UIScrollView()
        view.addSubview(scroll)
        scroll.pinToSuperview(edges: .horizontal)
            .pinToSuperview(edges: .vertical, safeArea: true)
        scroll.addSubview(stack)
        stack.pinToSuperview(edges: .horizontal, padding: 20)
            .pinToSuperview(edges: .vertical, padding: 24)
        stack.widthAnchor.constraint(equalTo: view.widthAnchor, constant: -40).isActive = true

        enabledView.switchView.isOn = NoteTranslationSettings.isEnabled
        enabledView.switchView.addTarget(self, action: #selector(enabledChanged), for: .valueChanged)
        providerControl.selectedSegmentIndex = NoteTranslationProviderMode.allCases.firstIndex(
            of: NoteTranslationSettings.providerMode
        ) ?? 0
        endpointInput.textField.text = NoteTranslationSettings.endpointURL?.absoluteString
        apiKeyInput.textField.text = NoteTranslationSettings.apiKey
        rebuildLanguageMenu()
        updateProviderVisibility()
        updateTheme()
    }

    func sectionLabel(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = .foreground
        label.font = .appFont(withSize: 16, weight: .bold)
        return label
    }

    func descriptionLabel(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.textColor = .foreground3
        label.font = .appFont(withSize: 14, weight: .regular)
        label.numberOfLines = 0
        return label
    }

    func rebuildLanguageMenu() {
        let selectedCode = NoteTranslationSettings.targetLanguage
        let actions = languages.map { language in
            UIAction(
                title: language.name,
                state: language.code == selectedCode ? .on : .off
            ) { [weak self] _ in
                NoteTranslationSettings.targetLanguage = language.code
                NoteTranslationService.shared.removeCachedTranslations()
                self?.rebuildLanguageMenu()
            }
        }
        languageButton.menu = UIMenu(children: actions)
        let selectedName = languages.first(where: { $0.code == selectedCode })?.name ?? selectedCode.uppercased()
        languageButton.setTitle(selectedName, for: .normal)
    }

    func updateProviderVisibility() {
        let index = providerControl.selectedSegmentIndex
        guard NoteTranslationProviderMode.allCases.indices.contains(index) else { return }
        remoteConfigurationStack.isHidden = NoteTranslationProviderMode.allCases[index] == .onDevice
    }

    func saveRemoteConfiguration() {
        let endpoint = endpointInput.textField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if endpoint.isEmpty {
            NoteTranslationSettings.endpointURL = nil
            endpointInput.showValidationError(false)
        } else if let url = URL(string: endpoint), url.scheme == "https" {
            NoteTranslationSettings.endpointURL = url
            endpointInput.showValidationError(false)
        } else {
            endpointInput.showValidationError(true)
        }
        NoteTranslationSettings.apiKey = apiKeyInput.textField.text ?? ""
        NoteTranslationService.shared.removeCachedTranslations()
    }

    @objc func enabledChanged() {
        NoteTranslationSettings.isEnabled = enabledView.switchView.isOn
        NoteTranslationService.shared.removeCachedTranslations()
    }

    @objc func providerChanged() {
        let index = providerControl.selectedSegmentIndex
        guard NoteTranslationProviderMode.allCases.indices.contains(index) else { return }
        NoteTranslationSettings.providerMode = NoteTranslationProviderMode.allCases[index]
        NoteTranslationService.shared.removeCachedTranslations()
        updateProviderVisibility()
    }
}

extension SettingsTranslationController: UITextFieldDelegate {
    func textFieldDidEndEditing(_ textField: UITextField) {
        saveRemoteConfiguration()
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }
}

private final class TranslationSettingsInputView: UIView, Themeable {
    let textField = UITextField()
    private let titleLabel = UILabel()

    init(title: String, placeholder: String, isSecure: Bool = false) {
        super.init(frame: .zero)

        titleLabel.text = title
        titleLabel.font = .appFont(withSize: 13, weight: .regular)
        textField.placeholder = placeholder
        textField.font = .appFont(withSize: 15, weight: .regular)
        textField.isSecureTextEntry = isSecure
        textField.clearButtonMode = .whileEditing
        textField.returnKeyType = .done

        let stack = UIStackView(axis: .vertical, [titleLabel, textField])
        stack.spacing = 5
        addSubview(stack)
        stack.pinToSuperview(edges: .horizontal, padding: 16)
            .pinToSuperview(edges: .vertical, padding: 10)
        constrainToSize(height: 68)
        layer.cornerRadius = 12
        updateTheme()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateTheme() {
        backgroundColor = .background3
        titleLabel.textColor = .foreground3
        textField.textColor = .foreground
    }

    func showValidationError(_ show: Bool) {
        layer.borderWidth = show ? 1 : 0
        layer.borderColor = show ? UIColor.systemRed.cgColor : nil
        textField.accessibilityHint = show ? "Enter a valid HTTPS URL." : nil
    }
}
