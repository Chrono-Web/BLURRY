import UIKit

/// Interface strings in Italian and English, following the system language.
/// No localisation framework: a plain table, as in the Mac app
/// (macos/Sources/Blurry/Strings.swift).
enum L {
    static let italian = Locale.preferredLanguages.first?.hasPrefix("it") ?? false

    /// "telefono" would be wrong on iPad.
    @MainActor private static var onPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private static func t(_ it: String, _ en: String) -> String { italian ? it : en }

    // First screen, and adding files
    static var homeTitle: String { t("Copri i volti prima\ndi condividere", "Cover faces\nbefore you share") }
    static var choosePhotos: String { t("Scegli foto e video", "Choose Photos and Videos") }
    static var chooseFiles: String { t("Prendi dai File", "Take from Files") }
    static var addFiles: String { t("Aggiungi foto o video", "Add photos or videos") }
    @MainActor static var offline: String { t("Tutto resta \(onPad ? "sull'iPad" : "sul telefono"), senza rete", "Everything stays on this device, offline") }
    static var madeBy: String { t("Fatta da Chrono: chi siamo e perché", "Made by Chrono: who we are and why") }
    static func skipped(_ n: Int) -> String {
        italian ? (n == 1 ? "1 file ignorato: formato non supportato." : "\(n) file ignorati: formato non supportato.")
                : (n == 1 ? "1 file skipped: unsupported format." : "\(n) files skipped: unsupported format.")
    }
    static var unreadable: String { t("Un file non si è potuto leggere.", "A file could not be read.") }
    static func photoName(_ n: Int) -> String { italian ? "Foto \(n)" : "Photo \(n)" }
    static func videoName(_ n: Int) -> String { "Video \(n)" }
    static var copying: String { t("Apro i file…", "Opening the files…") }

    // The picture
    static var analyzing: String { t("Cerco i volti…", "Looking for faces…") }
    static func analyzing(_ pct: Int) -> String { t("Cerco i volti… \(pct)%", "Looking for faces… \(pct)%") }
    static func position(_ i: Int, _ n: Int) -> String { italian ? "\(i) di \(n)" : "\(i) of \(n)" }
    static func pictureLabel(_ n: Int) -> String { t("Immagine", "Picture") + ", " + covered(n) }
    static var coveredBox: String { t("Riquadro coperto", "Covered area") }
    static var uncertainBox: String { t("Riquadro coperto, da controllare", "Covered area, to check") }
    static var addBoxHere: String { t("Copri il centro dell'immagine", "Cover the centre of the picture") }
    static var uncover: String { t("Scopri", "Uncover") }
    static var widen: String { t("Allarga", "Widen") }

    // How the file stands
    static var waiting: String { t("In attesa", "Waiting") }
    static var seeAFace: String { t("Vedi un volto scoperto? Toccalo", "See an uncovered face? Tap it") }
    static func covered(_ n: Int) -> String {
        italian ? (n == 1 ? "1 riquadro coperto" : "\(n) riquadri coperti") : (n == 1 ? "1 area covered" : "\(n) areas covered")
    }
    static func byHand(_ n: Int) -> String {
        italian ? (n == 1 ? "1 messo da te" : "\(n) messi da te") : "\(n) added by you"
    }
    static func toCheck(_ n: Int) -> String { italian ? "\(n) da controllare" : "\(n) to check" }
    static var noFaceFound: String { t("Nessun volto trovato", "No face found") }
    static var noFaceHint: String {
        t("Se ne vedi uno, toccalo: resterebbe scoperto.", "If you see one, tap it: it would stay uncovered.")
    }
    static var failed: String { t("Non è riuscito", "It did not work") }
    static var retry: String { t("Riprova", "Try Again") }
    static var check: String { t("Controlla", "Check") }
    static var removeAudio: String { t("Togli audio", "Remove sound") }
    static func fileLabel(_ n: Int, state: String) -> String { "File \(n), \(state)" }
    static var removeFile: String { t("Togli dalla lista", "Remove from the List") }
    static func state(_ item: Item) -> String {
        switch item.status {
        case .waiting: waiting
        case .analyzing: t("Analisi", "Analysing")
        case .ready: t("Pronto", "Ready")
        case .review: t("Da controllare", "To check")
        case .noFaces: t("Nessun volto", "No face")
        case .exporting: t("Esportazione", "Exporting")
        case .exported: t("Esportato", "Exported")
        case .error: t("Errore", "Error")
        }
    }

    // Tools
    static var look: String { t("Aspetto", "Look") }
    static var original: String { t("Originale", "Original") }
    static var originalHint: String { t("Tieni premuto per vederlo", "Hold to see it") }
    static var undo: String { t("Annulla", "Undo") }
    static var close: String { t("Chiudi", "Close") }
    static var cancel: String { t("Annulla", "Cancel") }
    static var leaveTitle: String { t("Uscire senza esportare?", "Leave without exporting?") }
    static var leaveText: String {
        t("Blurry non tiene niente: i riquadri andranno persi. Gli originali restano dove sono.",
          "Blurry keeps nothing: the covered areas will be lost. The originals stay where they are.")
    }
    static var leave: String { t("Esci", "Leave") }

    // The picked box
    static var boxHint: String {
        t("Trascinalo per spostarlo, o dagli angoli per cambiarne la misura.",
          "Drag it to move it, or drag its corners to resize it.")
    }
    static var trackHint: String {
        t("Segue questo volto per tutto il video.", "It follows this face through the whole video.")
    }
    static var startHere: String { t("Inizia qui", "Start Here") }
    static var endHere: String { t("Finisci qui", "End Here") }
    static func span(_ a: String, _ b: String) -> String { italian ? "Copre da \(a) a \(b)" : "Covers \(a) to \(b)" }
    static var doneEditing: String { t("Fatto", "Done") }

    // Video
    static var play: String { t("Riproduci l'anteprima", "Play the preview") }
    static var pause: String { t("Ferma", "Stop") }
    static var position: String { t("Punto del video", "Position in the video") }

    // Checking the uncertain ones
    static var toCheckTitle: String { t("Da controllare", "To check") }
    static var isItAFace: String { t("È un volto?", "Is it a face?") }
    static var isItAFaceHint: String {
        t("Nel dubbio Blurry lo tiene coperto. Qui lo vedi scoperto per decidere.",
          "When in doubt, Blurry keeps it covered. Here it is uncovered so that you can decide.")
    }
    static var notAFace: String { t("No, scoprilo", "No, uncover it") }
    static var aFace: String { t("Sì, coprilo", "Yes, cover it") }
    static var keepAll: String { t("Tieni coperti tutti", "Keep All Covered") }
    static var backToPicture: String { t("Torna all'immagine", "Back to the picture") }

    // Look
    static var cover: String { t("Copertura", "Cover") }
    static var modeSolid: String { t("Nero", "Black") }
    static var modeSolidHint: String {
        t("Il nero è il più sicuro: sotto non resta niente.", "Black is the safest: nothing is left underneath.")
    }
    static var modePixel: String { t("Pixel", "Pixels") }
    static var modePixelHint: String {
        t("Con i pixel una persona si può ancora riconoscere.", "With pixels a person may still be recognised.")
    }
    static var margin: String { t("Margine attorno al volto", "Margin around the face") }
    static var search: String { t("Ricerca dei volti", "Search for faces") }
    static func levelLabel(_ key: String) -> String {
        switch key {
        case "base": t("Leggera", "Light")
        case "medium": t("Standard", "Standard")
        default: t("Massima", "Maximum")
        }
    }
    static func levelDescription(_ key: String) -> String {
        switch key {
        case "base": t("Solo i volti evidenti, visti di fronte.", "Only clear faces, seen from the front.")
        case "medium": t("Una via di mezzo: può perdere i volti piccoli.", "A middle way: it can miss small faces.")
        default: t("Cerca anche i volti piccoli o mezzi nascosti. Consigliata.", "Also looks for small or partly hidden faces. Recommended.")
        }
    }

    // Export
    static var export: String { t("Esporta", "Export") }
    static var thisPhoto: String { t("Questa foto", "This Photo") }
    static var thisVideo: String { t("Questo video", "This Video") }
    static func allFiles(_ n: Int) -> String { italian ? "Tutti e \(n)" : "All \(n)" }
    static var metadataRemoved: String {
        t("Posizione, data e modello del telefono tolti", "Position, date and phone model removed")
    }
    static var originalStays: String { t("L'originale resta com'era", "The original stays as it was") }
    static var audioGone: String { t("Audio tolto", "Sound removed") }
    static var audioStays: String { t("L'audio resta: una voce si può riconoscere", "The sound stays: a voice can be recognised") }
    static var lookAgain: String {
        t("Blurry può non vedere un volto. Guarda bene l'immagine prima di condividere.",
          "Blurry can miss a face. Look at the picture carefully before you share.")
    }
    static var lookAgainAll: String {
        t("Blurry può non vedere un volto. Guardali uno per uno prima di condividere.",
          "Blurry can miss a face. Look at each one before you share.")
    }
    static func checkDoubts(_ n: Int) -> String {
        italian ? (n == 1 ? "Controlla il dubbio" : "Controlla i \(n) dubbi") : (n == 1 ? "Check the Doubt" : "Check the \(n) Doubts")
    }
    static var exportAnyway: String { t("Esporta lo stesso", "Export Anyway") }
    static var saveToFiles: String { t("Salva in File", "Save to Files") }
    static var share: String { t("Condividi", "Share") }
    static var preparing: String { t("Preparo il file…", "Preparing the file…") }
    static func exporting(_ pct: Int) -> String { t("Esportazione \(pct)%", "Exporting \(pct)%") }
    static var saved: String { t("Salvato", "Saved") }
    static var shared: String { t("Condiviso", "Shared") }

    // In the background (iOS 26): on the Lock Screen and in the Dynamic Island.
    // Never a file name there.
    static var bgTitle: String { "Blurry" }
    static func bgAnalyzing(_ i: Int, _ n: Int) -> String {
        n == 1 ? t("Cerco i volti", "Looking for faces")
               : (italian ? "Cerco i volti: file \(i) di \(n)" : "Looking for faces: file \(i) of \(n)")
    }
    static var bgExporting: String { t("Preparo il file pulito", "Preparing the clean file") }
    static var interrupted: String {
        t("Il lavoro si è fermato perché Blurry non era aperto. Tienilo aperto finché finisce.",
          "The work stopped because Blurry was not open. Keep it open until it is done.")
    }

    // Before the first file
    static var welcomeTitle: String { t("Blurry copre, tu controlli", "Blurry covers, you check") }
    static var welcomePicture: String {
        t("Una foto di gruppo: a sinistra i volti si vedono, a destra sono coperti di nero.",
          "A group photo: on the left the faces show, on the right they are covered in black.")
    }
    static var before: String { t("Prima", "Before") }
    static var after: String { t("Dopo", "After") }
    static var welcomeCheckTitle: String { t("Può sfuggirgli un volto", "It can miss a face") }
    static var welcomeCheck: String {
        t("Guarda sempre il risultato: per coprirne un altro basta toccarlo.",
          "Always look at the result: to cover another one, just tap it.")
    }
    @MainActor static var welcomePrivacyTitle: String { t("Niente esce \(onPad ? "dall'iPad" : "dal telefono")", "Nothing leaves this device") }
    static var welcomePrivacy: String {
        t("Nessuna rete, nessun account. Posizione, data e audio si tolgono da soli.",
          "No network, no account. Position, date and sound are removed for you.")
    }
    static var welcomeLimitsTitle: String { t("Il volto non è tutto", "A face is not everything") }
    static var welcomeLimits: String {
        t("Vestiti, tatuaggi, voci e luoghi possono ancora far riconoscere una persona.",
          "Clothes, tattoos, voices and places can still give a person away.")
    }
    static var understood: String { t("Ho capito", "Got It") }

    // Settings
    static var settingsTitle: String { t("Impostazioni", "Settings") }
    static var defaults: String { t("Come coprire", "How to Cover") }
    static var settingsEffect: String {
        t("Blurry ricorda queste scelte. Puoi cambiarle anche da «Aspetto», guardando la foto.",
          "Blurry remembers these choices. You can also change them from “Look”, while seeing the picture.")
    }
    static var restoreDefaults: String { t("Ripristina valori consigliati", "Restore Recommended Values") }
    static var privacyTitle: String { t("Privacy", "Privacy") }
    static var settingsPrivacy: String {
        t("Nessun account e nessuna statistica. Blurry ricorda solo queste impostazioni e se hai visto l'introduzione: mai i tuoi file.",
          "No account and no statistics. Blurry remembers only these settings and whether you have seen the introduction: never your files.")
    }
    static var aboutTitle: String { t("Informazioni", "About") }
    static var restartGuide: String { t("Rivedi l'introduzione", "Show the Introduction Again") }
    static var updates: String { t("Aggiornamenti", "Updates") }
    static var updatesDescription: String {
        t("Si apre in Safari: Blurry non cerca aggiornamenti da solo.",
          "It opens in Safari: Blurry does not look for updates by itself.")
    }
    static var version: String { t("Versione", "Version") }

    // Who made it
    static var aboutPage: String { t("Chi ha fatto Blurry", "Who Made Blurry") }
    static var aboutHeading: String { t("Blurry è un'app di Chrono", "Blurry is made by Chrono") }
    static var aboutWhoTitle: String { t("Chi siamo", "Who we are") }
    static var aboutWho: String {
        t("Chrono è un collettivo di informazione indipendente. Non ha padroni né pubblicità: lo sostiene chi lo attraversa.",
          "Chrono is an independent news collective from Italy. It has no owners and no advertising: the people who take part keep it going.")
    }
    static var aboutWhyTitle: String { t("Perché l'abbiamo fatta", "Why we made it") }
    static var aboutWhy: String {
        t("Pubblichiamo anche immagini di piazze e cortei, e una foto può esporre chi c'era. Per questo copriamo i volti e togliamo i dati nascosti prima di pubblicare. Blurry nasce dallo strumento che usiamo noi: l'abbiamo resa un'app per chiunque ne abbia bisogno.",
          "We also publish pictures of squares and demonstrations, and a photo can expose the people in it. That is why we cover faces and remove hidden data before publishing. Blurry comes from the tool we use ourselves: we made it an app for anyone who needs it.")
    }
    static var aboutHowTitle: String { t("Gratis e aperta", "Free and open") }
    static var aboutHow: String {
        t("Non costa niente, non chiede un account e non usa la rete. Il codice è pubblico: chiunque può controllare che cosa fa.",
          "It costs nothing, asks for no account and does not use the network. The code is public: anyone can check what it does.")
    }
    static var visitChrono: String { t("Vai su chronocol.com", "Go to chronocol.com") }
    static var readSource: String { t("Leggi il codice", "Read the Code") }
    static var linksNote: String { t("I link si aprono in Safari.", "Links open in Safari.") }
    static var photoCredit: String {
        t("La foto dell'introduzione è della NASA (ISS038-E-054970), di pubblico dominio.",
          "The photo in the introduction is by NASA (ISS038-E-054970), in the public domain.")
    }
}
