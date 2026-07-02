//
//  NoteTranslationView.swift
//  Primal
//

import UIKit

@MainActor
final class NoteTranslationView: UIStackView, Themeable {
    private let actionButton = UIButton(type: .system)
    private let translatedLabel = UILabel()
    private let detailLabel = UILabel()
    private let errorLabel = UILabel()

    private var noteID = ""
    private var sourceText = ""
    private var translation: NoteTranslationResult?
    private var isShowingTranslation = false
    private var requestTask: Task<Void, Never>?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        requestTask?.cancel()
    }

    func configure(noteID: String, text: String) {
        requestTask?.cancel()
        self.noteID = noteID
        sourceText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        translation = nil
        isShowingTranslation = false

        translatedLabel.text = nil
        detailLabel.text = nil
        errorLabel.text = nil
        translatedLabel.isHidden = true
        detailLabel.isHidden = true
        errorLabel.isHidden = true

        isHidden = !NoteTranslationService.shared.shouldOfferTranslation(for: sourceText)
        actionButton.isEnabled = true
        actionButton.setTitle("Translate", for: .normal)
    }

    func cancelTranslation() {
        requestTask?.cancel()
        requestTask = nil
    }

    func updateTheme() {
        translatedLabel.textColor = .foreground
        detailLabel.textColor = .foreground3
        errorLabel.textColor = .foreground3
        actionButton.tintColor = .accent2
    }
}

private extension NoteTranslationView {
    func setup() {
        axis = .vertical
        alignment = .fill
        spacing = 5
        isHidden = true

        actionButton.contentHorizontalAlignment = .leading
        actionButton.titleLabel?.font = .appFont(
            withSize: FontSizeSelection.current.contentFontSize,
            weight: .regular
        )
        actionButton.addTarget(self, action: #selector(actionTapped), for: .touchUpInside)
        actionButton.accessibilityIdentifier = "note-translation-action"

        translatedLabel.numberOfLines = 0
        translatedLabel.font = .appFont(
            withSize: FontSizeSelection.current.contentFontSize,
            weight: .regular
        )

        detailLabel.numberOfLines = 1
        detailLabel.font = .appFont(withSize: 12, weight: .regular)

        errorLabel.numberOfLines = 0
        errorLabel.font = .appFont(withSize: 12, weight: .regular)

        addArrangedSubview(actionButton)
        addArrangedSubview(translatedLabel)
        addArrangedSubview(detailLabel)
        addArrangedSubview(errorLabel)
        updateTheme()
    }

    @objc func actionTapped() {
        if translation != nil {
            isShowingTranslation.toggle()
            renderTranslation()
            return
        }

        let requestedNoteID = noteID
        actionButton.isEnabled = false
        actionButton.setTitle("Translating…", for: .normal)
        errorLabel.isHidden = true

        requestTask?.cancel()
        requestTask = Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await NoteTranslationService.shared.translate(
                    noteID: requestedNoteID,
                    text: sourceText
                )
                try Task.checkCancellation()
                guard noteID == requestedNoteID else { return }

                translation = result
                isShowingTranslation = true
                actionButton.isEnabled = true
                renderTranslation()
            } catch is CancellationError {
                return
            } catch {
                guard noteID == requestedNoteID else { return }
                translation = nil
                isShowingTranslation = false
                actionButton.isEnabled = true
                actionButton.setTitle("Retry Translate", for: .normal)
                errorLabel.text = (error as? LocalizedError)?.errorDescription ?? "Translation unavailable."
                errorLabel.isHidden = false
            }
        }
    }

    func renderTranslation() {
        guard let translation else { return }

        translatedLabel.text = isShowingTranslation ? translation.translatedText : nil
        translatedLabel.isHidden = !isShowingTranslation

        if isShowingTranslation {
            let source = translation.sourceLanguage?.uppercased()
            detailLabel.text = [source.map { "Translated from \($0)" }, translation.providerName]
                .compactMap { $0 }
                .joined(separator: " · ")
            detailLabel.isHidden = false
            actionButton.setTitle("Show original", for: .normal)
        } else {
            detailLabel.text = nil
            detailLabel.isHidden = true
            actionButton.setTitle("Show translation", for: .normal)
        }
        errorLabel.isHidden = true
    }
}
