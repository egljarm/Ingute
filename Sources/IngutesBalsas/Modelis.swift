// Ingutės modelis. Buvo bandyti ir du suspausti (8 bitų) variantai — greitis beveik nepasikeitė
// (66 → 54 ms), todėl paliktas tik originalas (2026-11-24). Juos pagaminti — Scripts/suspausk_modeli.py.
//
// Robertas & Claude, 2026. GPL-3.0.

import Foundation

public enum Modelis: String, CaseIterable {
    case originalas
    /// Tas pats modelis, bet frazė kuriama grupėmis po kelis žodžius (Eglė, 2026-12-04).
    case grupemis

    /// Pakatalogis plėtinio Modeliai kataloge („“ — pačiame Modeliai).
    public var katalogas: String { "" }

    /// Balso vardas iOS balsų sąraše.
    public var vardas: String { self == .grupemis ? "Ingutė grupėmis" : "Ingutė" }

    /// Balso ID, kurį plėtinys perduoda iOS.
    public var teikejoID: String { self == .grupemis ? IngutesBalsas.teikejoBalsoID + ".grupes" : IngutesBalsas.teikejoBalsoID }

    /// Po kiek žodžių kuriama grupėmis (0 — visa frazė iš karto).
    public var grupemisPoZodzius: Int { self == .grupemis ? 3 : 0 }

    /// Kurį variantą iOS prašo pagal balso ID (seni bandymų ID — originalas).
    public static func pagalID(_ id: String) -> Modelis {
        id.hasSuffix(Modelis.grupemis.teikejoID) ? .grupemis : .originalas
    }

    public func katalogasIn(_ modeliai: URL) -> URL { modeliai }
}
