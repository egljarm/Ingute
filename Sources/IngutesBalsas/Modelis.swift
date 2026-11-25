// Ingutės modelis. Buvo bandyti ir du suspausti (8 bitų) variantai — greitis beveik nepasikeitė
// (66 → 54 ms), todėl paliktas tik originalas (2026-11-24). Juos pagaminti — Scripts/suspausk_modeli.py.
//
// Robertas & Claude, 2026. GPL-3.0.

import Foundation

public enum Modelis: String, CaseIterable {
    case originalas

    /// Pakatalogis plėtinio Modeliai kataloge („“ — pačiame Modeliai).
    public var katalogas: String { "" }

    /// Balso vardas iOS balsų sąraše.
    public var vardas: String { "Ingutė" }

    /// Balso ID, kurį plėtinys perduoda iOS.
    public var teikejoID: String { IngutesBalsas.teikejoBalsoID }

    /// Kurį variantą iOS prašo pagal balso ID — dabar visada originalas (ir seniems bandymų ID).
    public static func pagalID(_ id: String) -> Modelis { .originalas }

    public func katalogasIn(_ modeliai: URL) -> URL { modeliai }
}
