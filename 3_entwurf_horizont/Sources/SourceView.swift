import SwiftUI

/// Datenquelle und Lizenz: Quellenangabe nach den Nutzungsbedingungen von MeteoSchweiz.
struct SourceView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Wetterdaten").font(.title2.weight(.semibold))
                Text("Quelle: MeteoSchweiz\nBundesamt für Meteorologie und Klimatologie")
                Link(destination: URL(string: "https://opendatadocs.meteoswiss.ch/de/general/terms-of-use")!) { Text("Open Data MeteoSchweiz").underline() }
                Link(destination: URL(string: "https://creativecommons.org/licenses/by/4.0/deed.de")!) { Text("Lizenz: CC BY 4.0").underline() }
                Text("Die Daten werden für diese App bearbeitet: Werte zwischen den vollen Stunden werden berechnet und der kurze Prognosetext daraus abgeleitet. Der Himmel mit Sonne, Mond und Wolken ist eine eigene Darstellung.")
                Text("Horizont ist unabhängig und steht in keiner offiziellen Verbindung zu MeteoSchweiz.")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
        }
    }
}
