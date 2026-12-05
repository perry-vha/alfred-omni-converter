import Foundation

public enum UnitCategory: String, CaseIterable {
    case angle = "Angle"
    case area = "Area"
    case concentration = "Concentration"
    case duration = "Duration"
    case electricCharge = "Electric Charge"
    case electricCurrent = "Electric Current"
    case electricPotential = "Electric Potential"
    case electricResistance = "Electric Resistance"
    case energy = "Energy"
    case frequency = "Frequency"
    case fuelEfficiency = "Fuel Efficiency"
    case informationStorage = "Data Storage"
    case length = "Length"
    case mass = "Mass"
    case power = "Power"
    case pressure = "Pressure"
    case speed = "Speed"
    case temperature = "Temperature"
    case volume = "Volume"
}

public struct UnitDef {
    public let symbol: String
    public let name: String
    public let category: UnitCategory
    /// Converts `value` from this unit into the category's base unit.
    public let toBase: (Double, Bool) -> Double
    /// Converts `value` from the category's base unit into this unit.
    public let fromBase: (Double, Bool) -> Double

    public init(
        symbol: String,
        name: String,
        category: UnitCategory,
        factor: Double
    ) {
        self.symbol = symbol
        self.name = name
        self.category = category
        self.toBase = { v, _ in v * factor }
        self.fromBase = { v, _ in v / factor }
    }

    public init(
        symbol: String,
        name: String,
        category: UnitCategory,
        toBase: @escaping (Double, Bool) -> Double,
        fromBase: @escaping (Double, Bool) -> Double
    ) {
        self.symbol = symbol
        self.name = name
        self.category = category
        self.toBase = toBase
        self.fromBase = fromBase
    }

    /// Helper wrapping Apple's `Foundation.Dimension`
    public init<D: Dimension>(
        symbol: String,
        name: String,
        category: UnitCategory,
        dimension: D
    ) {
        self.symbol = symbol
        self.name = name
        self.category = category
        self.toBase = { v, _ in
            Measurement(value: v, unit: dimension).converted(to: D.baseUnit()).value
        }
        self.fromBase = { v, _ in
            Measurement(value: v, unit: D.baseUnit()).converted(to: dimension).value
        }
    }
}

public final class UnitRegistry {
    public static let shared = UnitRegistry()

    public static let popularUnitSymbols: [String] = [
        "km", "mi", "m", "ft", "in", "cm",
        "kg", "lb", "oz", "g",
        "°C", "°F",
        "L", "gal", "mL", "cup",
        "GB", "MB", "TB", "GiB",
        "hr", "min", "day", "km/h", "mph"
    ]

    private static let unitsIcon = AlfredIcon(path: "images/domains/units.png")

    public let allUnits: [UnitDef]
    public let popularOrderedUnits: [UnitDef]
    public let byExactSymbol: [String: UnitDef]
    public let byLowerSymbol: [String: [UnitDef]]
    public let byLowerName: [String: UnitDef]
    public let byCategory: [UnitCategory: [UnitDef]]

    private init() {
        var list: [UnitDef] = []

        // MARK: - Angle (base: degrees)
        list += [
            UnitDef(symbol: "°", name: "Degrees", category: .angle, dimension: UnitAngle.degrees),
            UnitDef(symbol: "ʹ", name: "Arc Minutes", category: .angle, dimension: UnitAngle.arcMinutes),
            UnitDef(symbol: "ʺ", name: "Arc Seconds", category: .angle, dimension: UnitAngle.arcSeconds),
            UnitDef(symbol: "rad", name: "Radians", category: .angle, dimension: UnitAngle.radians),
            UnitDef(symbol: "grad", name: "Gradians", category: .angle, dimension: UnitAngle.gradians),
            UnitDef(symbol: "rev", name: "Revolutions", category: .angle, dimension: UnitAngle.revolutions),
        ]

        // MARK: - Area (base: square meters)
        list += [
            UnitDef(symbol: "Mm²", name: "Square Megameters", category: .area, dimension: UnitArea.squareMegameters),
            UnitDef(symbol: "km²", name: "Square Kilometers", category: .area, dimension: UnitArea.squareKilometers),
            UnitDef(symbol: "m²", name: "Square Meters", category: .area, dimension: UnitArea.squareMeters),
            UnitDef(symbol: "cm²", name: "Square Centimeters", category: .area, dimension: UnitArea.squareCentimeters),
            UnitDef(symbol: "mm²", name: "Square Millimeters", category: .area, dimension: UnitArea.squareMillimeters),
            UnitDef(symbol: "µm²", name: "Square Micrometers", category: .area, dimension: UnitArea.squareMicrometers),
            UnitDef(symbol: "nm²", name: "Square Nanometers", category: .area, dimension: UnitArea.squareNanometers),
            UnitDef(symbol: "in²", name: "Square Inches", category: .area, dimension: UnitArea.squareInches),
            UnitDef(symbol: "ft²", name: "Square Feet", category: .area, dimension: UnitArea.squareFeet),
            UnitDef(symbol: "yd²", name: "Square Yards", category: .area, dimension: UnitArea.squareYards),
            UnitDef(symbol: "mi²", name: "Square Miles", category: .area, dimension: UnitArea.squareMiles),
            UnitDef(symbol: "ac", name: "Acres", category: .area, dimension: UnitArea.acres),
            UnitDef(symbol: "a", name: "Ares", category: .area, dimension: UnitArea.ares),
            UnitDef(symbol: "ha", name: "Hectares", category: .area, dimension: UnitArea.hectares),
        ]

        // MARK: - Concentration (base: g/L)
        list += [
            UnitDef(symbol: "g/L", name: "Grams Per Liter", category: .concentration, dimension: UnitConcentrationMass.gramsPerLiter),
            UnitDef(symbol: "mg/dL", name: "Milligrams Per Deciliter", category: .concentration, dimension: UnitConcentrationMass.milligramsPerDeciliter),
        ]

        // MARK: - Duration (base: seconds — extended beyond Apple's Hours to include day/week/month/year!)
        list += [
            UnitDef(symbol: "ps", name: "Picoseconds", category: .duration, factor: 1e-12),
            UnitDef(symbol: "ns", name: "Nanoseconds", category: .duration, factor: 1e-9),
            UnitDef(symbol: "µs", name: "Microseconds", category: .duration, factor: 1e-6),
            UnitDef(symbol: "ms", name: "Milliseconds", category: .duration, factor: 1e-3),
            UnitDef(symbol: "s", name: "Seconds", category: .duration, factor: 1.0),
            UnitDef(symbol: "min", name: "Minutes", category: .duration, factor: 60.0),
            UnitDef(symbol: "hr", name: "Hours", category: .duration, factor: 3600.0),
            UnitDef(symbol: "day", name: "Days", category: .duration, factor: 86400.0),
            UnitDef(symbol: "week", name: "Weeks", category: .duration, factor: 604800.0),
            UnitDef(symbol: "month", name: "Months", category: .duration, factor: 2_629_746.0),   // 365.2425 / 12 days
            UnitDef(symbol: "year", name: "Years", category: .duration, factor: 31_556_952.0),    // 365.2425 days
        ]

        // MARK: - Electric Charge
        list += [
            UnitDef(symbol: "C", name: "Coulombs", category: .electricCharge, dimension: UnitElectricCharge.coulombs),
            UnitDef(symbol: "MAh", name: "Megaampere Hours", category: .electricCharge, dimension: UnitElectricCharge.megaampereHours),
            UnitDef(symbol: "kAh", name: "Kiloampere Hours", category: .electricCharge, dimension: UnitElectricCharge.kiloampereHours),
            UnitDef(symbol: "Ah", name: "Ampere Hours", category: .electricCharge, dimension: UnitElectricCharge.ampereHours),
            UnitDef(symbol: "mAh", name: "Milliampere Hours", category: .electricCharge, dimension: UnitElectricCharge.milliampereHours),
            UnitDef(symbol: "µAh", name: "Microampere Hours", category: .electricCharge, dimension: UnitElectricCharge.microampereHours),
        ]

        // MARK: - Electric Current
        list += [
            UnitDef(symbol: "MA", name: "Megaamperes", category: .electricCurrent, dimension: UnitElectricCurrent.megaamperes),
            UnitDef(symbol: "kA", name: "Kiloamperes", category: .electricCurrent, dimension: UnitElectricCurrent.kiloamperes),
            UnitDef(symbol: "A", name: "Amperes", category: .electricCurrent, dimension: UnitElectricCurrent.amperes),
            UnitDef(symbol: "mA", name: "Milliamperes", category: .electricCurrent, dimension: UnitElectricCurrent.milliamperes),
            UnitDef(symbol: "µA", name: "Microamperes", category: .electricCurrent, dimension: UnitElectricCurrent.microamperes),
        ]

        // MARK: - Electric Potential
        list += [
            UnitDef(symbol: "MV", name: "Megavolts", category: .electricPotential, dimension: UnitElectricPotentialDifference.megavolts),
            UnitDef(symbol: "kV", name: "Kilovolts", category: .electricPotential, dimension: UnitElectricPotentialDifference.kilovolts),
            UnitDef(symbol: "V", name: "Volts", category: .electricPotential, dimension: UnitElectricPotentialDifference.volts),
            UnitDef(symbol: "mV", name: "Millivolts", category: .electricPotential, dimension: UnitElectricPotentialDifference.millivolts),
            UnitDef(symbol: "µV", name: "Microvolts", category: .electricPotential, dimension: UnitElectricPotentialDifference.microvolts),
        ]

        // MARK: - Electric Resistance
        list += [
            UnitDef(symbol: "MΩ", name: "Megaohms", category: .electricResistance, dimension: UnitElectricResistance.megaohms),
            UnitDef(symbol: "kΩ", name: "Kiloohms", category: .electricResistance, dimension: UnitElectricResistance.kiloohms),
            UnitDef(symbol: "Ω", name: "Ohms", category: .electricResistance, dimension: UnitElectricResistance.ohms),
            UnitDef(symbol: "mΩ", name: "Milliohms", category: .electricResistance, dimension: UnitElectricResistance.milliohms),
            UnitDef(symbol: "µΩ", name: "Microohms", category: .electricResistance, dimension: UnitElectricResistance.microohms),
        ]

        // MARK: - Energy (base: Joules — includes Calculate Anything's MJ, Wh, MWh, Nm, ftlb, MeV!)
        list += [
            UnitDef(symbol: "J", name: "Joules", category: .energy, factor: 1.0),
            UnitDef(symbol: "kJ", name: "Kilojoules", category: .energy, factor: 1_000.0),
            UnitDef(symbol: "MJ", name: "Megajoules", category: .energy, factor: 1_000_000.0),
            UnitDef(symbol: "cal", name: "Calories", category: .energy, factor: 4.184),
            UnitDef(symbol: "kCal", name: "Kilocalories", category: .energy, factor: 4_184.0),
            UnitDef(symbol: "Wh", name: "Watt Hours", category: .energy, factor: 3_600.0),
            UnitDef(symbol: "kWh", name: "Kilowatt Hours", category: .energy, factor: 3_600_000.0),
            UnitDef(symbol: "MWh", name: "Megawatt Hours", category: .energy, factor: 3_600_000_000.0),
            UnitDef(symbol: "Nm", name: "Newton Meters", category: .energy, factor: 1.0),
            UnitDef(symbol: "ftlb", name: "Foot Pounds", category: .energy, factor: 1.3558179483314004),
            UnitDef(symbol: "MeV", name: "Mega Electron Volts", category: .energy, factor: 1.602176634e-13),
        ]

        // MARK: - Frequency
        list += [
            UnitDef(symbol: "THz", name: "Terahertz", category: .frequency, dimension: UnitFrequency.terahertz),
            UnitDef(symbol: "GHz", name: "Gigahertz", category: .frequency, dimension: UnitFrequency.gigahertz),
            UnitDef(symbol: "MHz", name: "Megahertz", category: .frequency, dimension: UnitFrequency.megahertz),
            UnitDef(symbol: "kHz", name: "Kilohertz", category: .frequency, dimension: UnitFrequency.kilohertz),
            UnitDef(symbol: "Hz", name: "Hertz", category: .frequency, dimension: UnitFrequency.hertz),
            UnitDef(symbol: "mHz", name: "Millihertz", category: .frequency, dimension: UnitFrequency.millihertz),
            UnitDef(symbol: "µHz", name: "Microhertz", category: .frequency, dimension: UnitFrequency.microhertz),
            UnitDef(symbol: "nHz", name: "Nanohertz", category: .frequency, dimension: UnitFrequency.nanohertz),
        ]

        // MARK: - Fuel Efficiency
        list += [
            UnitDef(symbol: "L/100km", name: "Liters Per 100 Kilometers", category: .fuelEfficiency, dimension: UnitFuelEfficiency.litersPer100Kilometers),
            UnitDef(symbol: "mpg", name: "Miles Per Gallon", category: .fuelEfficiency, dimension: UnitFuelEfficiency.milesPerGallon),
            UnitDef(symbol: "imperial mpg", name: "Miles Per Imperial Gallon", category: .fuelEfficiency, dimension: UnitFuelEfficiency.milesPerImperialGallon),
        ]

        // MARK: - Information Storage (base: bits; supports binaryMode toggle for kB..YB!)
        func storageUnit(_ symbol: String, _ name: String, decFactor: Double, binFactor: Double) -> UnitDef {
            UnitDef(
                symbol: symbol,
                name: name,
                category: .informationStorage,
                toBase: { v, binaryMode in v * (binaryMode ? binFactor : decFactor) },
                fromBase: { v, binaryMode in v / (binaryMode ? binFactor : decFactor) }
            )
        }
        list += [
            UnitDef(symbol: "bit", name: "Bits", category: .informationStorage, factor: 1.0),
            UnitDef(symbol: "nibble", name: "Nibbles", category: .informationStorage, factor: 4.0),
            UnitDef(symbol: "B", name: "Bytes", category: .informationStorage, factor: 8.0),
            UnitDef(symbol: "kb", name: "Kilobits", category: .informationStorage, factor: 1e3),
            UnitDef(symbol: "Mb", name: "Megabits", category: .informationStorage, factor: 1e6),
            UnitDef(symbol: "Gb", name: "Gigabits", category: .informationStorage, factor: 1e9),
            UnitDef(symbol: "Tb", name: "Terabits", category: .informationStorage, factor: 1e12),
            UnitDef(symbol: "Pb", name: "Petabits", category: .informationStorage, factor: 1e15),
            UnitDef(symbol: "Eb", name: "Exabits", category: .informationStorage, factor: 1e18),
            UnitDef(symbol: "Zb", name: "Zettabits", category: .informationStorage, factor: 1e21),
            UnitDef(symbol: "Yb", name: "Yottabits", category: .informationStorage, factor: 1e24),
            UnitDef(symbol: "Kib", name: "Kibibits", category: .informationStorage, factor: pow(2.0, 10)),
            UnitDef(symbol: "Mib", name: "Mebibits", category: .informationStorage, factor: pow(2.0, 20)),
            UnitDef(symbol: "Gib", name: "Gibibits", category: .informationStorage, factor: pow(2.0, 30)),
            UnitDef(symbol: "Tib", name: "Tebibits", category: .informationStorage, factor: pow(2.0, 40)),
            UnitDef(symbol: "Pib", name: "Pebibits", category: .informationStorage, factor: pow(2.0, 50)),
            UnitDef(symbol: "Eib", name: "Exbibits", category: .informationStorage, factor: pow(2.0, 60)),
            UnitDef(symbol: "Zib", name: "Zebibits", category: .informationStorage, factor: pow(2.0, 70)),
            UnitDef(symbol: "Yib", name: "Yobibits", category: .informationStorage, factor: pow(2.0, 80)),
            storageUnit("kB", "Kilobytes", decFactor: 8e3, binFactor: 8.0 * pow(2.0, 10)),
            storageUnit("MB", "Megabytes", decFactor: 8e6, binFactor: 8.0 * pow(2.0, 20)),
            storageUnit("GB", "Gigabytes", decFactor: 8e9, binFactor: 8.0 * pow(2.0, 30)),
            storageUnit("TB", "Terabytes", decFactor: 8e12, binFactor: 8.0 * pow(2.0, 40)),
            storageUnit("PB", "Petabytes", decFactor: 8e15, binFactor: 8.0 * pow(2.0, 50)),
            storageUnit("EB", "Exabytes", decFactor: 8e18, binFactor: 8.0 * pow(2.0, 60)),
            storageUnit("ZB", "Zettabytes", decFactor: 8e21, binFactor: 8.0 * pow(2.0, 70)),
            storageUnit("YB", "Yottabytes", decFactor: 8e24, binFactor: 8.0 * pow(2.0, 80)),
            UnitDef(symbol: "KiB", name: "Kibibytes", category: .informationStorage, factor: 8.0 * pow(2.0, 10)),
            UnitDef(symbol: "MiB", name: "Mebibytes", category: .informationStorage, factor: 8.0 * pow(2.0, 20)),
            UnitDef(symbol: "GiB", name: "Gibibytes", category: .informationStorage, factor: 8.0 * pow(2.0, 30)),
            UnitDef(symbol: "TiB", name: "Tebibytes", category: .informationStorage, factor: 8.0 * pow(2.0, 40)),
            UnitDef(symbol: "PiB", name: "Pebibytes", category: .informationStorage, factor: 8.0 * pow(2.0, 50)),
            UnitDef(symbol: "EiB", name: "Exbibytes", category: .informationStorage, factor: 8.0 * pow(2.0, 60)),
            UnitDef(symbol: "ZiB", name: "Zebibytes", category: .informationStorage, factor: 8.0 * pow(2.0, 70)),
            UnitDef(symbol: "YiB", name: "Yobibytes", category: .informationStorage, factor: 8.0 * pow(2.0, 80)),
        ]

        // MARK: - Length (base: meters — includes Hand `h`)
        list += [
            UnitDef(symbol: "Mm", name: "Megameters", category: .length, dimension: UnitLength.megameters),
            UnitDef(symbol: "km", name: "Kilometers", category: .length, dimension: UnitLength.kilometers),
            UnitDef(symbol: "hm", name: "Hectometers", category: .length, dimension: UnitLength.hectometers),
            UnitDef(symbol: "dam", name: "Decameters", category: .length, dimension: UnitLength.decameters),
            UnitDef(symbol: "m", name: "Meters", category: .length, dimension: UnitLength.meters),
            UnitDef(symbol: "dm", name: "Decimeters", category: .length, dimension: UnitLength.decimeters),
            UnitDef(symbol: "cm", name: "Centimeters", category: .length, dimension: UnitLength.centimeters),
            UnitDef(symbol: "mm", name: "Millimeters", category: .length, dimension: UnitLength.millimeters),
            UnitDef(symbol: "µm", name: "Micrometers", category: .length, dimension: UnitLength.micrometers),
            UnitDef(symbol: "nm", name: "Nanometers", category: .length, dimension: UnitLength.nanometers),
            UnitDef(symbol: "pm", name: "Picometers", category: .length, dimension: UnitLength.picometers),
            UnitDef(symbol: "in", name: "Inches", category: .length, dimension: UnitLength.inches),
            UnitDef(symbol: "ft", name: "Feet", category: .length, dimension: UnitLength.feet),
            UnitDef(symbol: "yd", name: "Yards", category: .length, dimension: UnitLength.yards),
            UnitDef(symbol: "mi", name: "Miles", category: .length, dimension: UnitLength.miles),
            UnitDef(symbol: "smi", name: "Scandinavian Miles", category: .length, dimension: UnitLength.scandinavianMiles),
            UnitDef(symbol: "ly", name: "Light Years", category: .length, dimension: UnitLength.lightyears),
            UnitDef(symbol: "NM", name: "Nautical Miles", category: .length, dimension: UnitLength.nauticalMiles),
            UnitDef(symbol: "ftm", name: "Fathoms", category: .length, dimension: UnitLength.fathoms),
            UnitDef(symbol: "fur", name: "Furlongs", category: .length, dimension: UnitLength.furlongs),
            UnitDef(symbol: "ua", name: "Astronomical Units", category: .length, dimension: UnitLength.astronomicalUnits),
            UnitDef(symbol: "pc", name: "Parsecs", category: .length, dimension: UnitLength.parsecs),
            UnitDef(symbol: "thou", name: "Thousandths Of An Inch", category: .length, factor: 0.0000254),
            UnitDef(symbol: "h", name: "Hands", category: .length, factor: 0.1016),
        ]

        // MARK: - Mass (base: kilograms — includes UK Long Ton `ukt`)
        list += [
            UnitDef(symbol: "kg", name: "Kilograms", category: .mass, dimension: UnitMass.kilograms),
            UnitDef(symbol: "hg", name: "Hectograms", category: .mass, factor: 0.1),
            UnitDef(symbol: "g", name: "Grams", category: .mass, dimension: UnitMass.grams),
            UnitDef(symbol: "dg", name: "Decigrams", category: .mass, dimension: UnitMass.decigrams),
            UnitDef(symbol: "cg", name: "Centigrams", category: .mass, dimension: UnitMass.centigrams),
            UnitDef(symbol: "mg", name: "Milligrams", category: .mass, dimension: UnitMass.milligrams),
            UnitDef(symbol: "µg", name: "Micrograms", category: .mass, dimension: UnitMass.micrograms),
            UnitDef(symbol: "ng", name: "Nanograms", category: .mass, dimension: UnitMass.nanograms),
            UnitDef(symbol: "pg", name: "Picograms", category: .mass, dimension: UnitMass.picograms),
            UnitDef(symbol: "oz", name: "Ounces", category: .mass, dimension: UnitMass.ounces),
            UnitDef(symbol: "lb", name: "Pounds", category: .mass, dimension: UnitMass.pounds),
            UnitDef(symbol: "st", name: "Stones", category: .mass, dimension: UnitMass.stones),
            UnitDef(symbol: "t", name: "Metric Tons", category: .mass, dimension: UnitMass.metricTons),
            UnitDef(symbol: "ton", name: "Short Tons", category: .mass, dimension: UnitMass.shortTons),
            UnitDef(symbol: "ukt", name: "UK Long Tons", category: .mass, factor: 1016.0469088),
            UnitDef(symbol: "ct", name: "Carats", category: .mass, dimension: UnitMass.carats),
            UnitDef(symbol: "oz t", name: "Ounces Troy", category: .mass, dimension: UnitMass.ouncesTroy),
            UnitDef(symbol: "slug", name: "Slugs", category: .mass, dimension: UnitMass.slugs),
        ]

        // MARK: - Power
        list += [
            UnitDef(symbol: "TW", name: "Terawatts", category: .power, dimension: UnitPower.terawatts),
            UnitDef(symbol: "GW", name: "Gigawatts", category: .power, dimension: UnitPower.gigawatts),
            UnitDef(symbol: "MW", name: "Megawatts", category: .power, dimension: UnitPower.megawatts),
            UnitDef(symbol: "kW", name: "Kilowatts", category: .power, dimension: UnitPower.kilowatts),
            UnitDef(symbol: "W", name: "Watts", category: .power, dimension: UnitPower.watts),
            UnitDef(symbol: "mW", name: "Milliwatts", category: .power, dimension: UnitPower.milliwatts),
            UnitDef(symbol: "µW", name: "Microwatts", category: .power, dimension: UnitPower.microwatts),
            UnitDef(symbol: "nW", name: "Nanowatts", category: .power, dimension: UnitPower.nanowatts),
            UnitDef(symbol: "pW", name: "Picowatts", category: .power, dimension: UnitPower.picowatts),
            UnitDef(symbol: "fW", name: "Femtowatts", category: .power, dimension: UnitPower.femtowatts),
            UnitDef(symbol: "hp", name: "Horsepower", category: .power, dimension: UnitPower.horsepower),
        ]

        // MARK: - Pressure (base: N/m² = Pa)
        list += [
            UnitDef(symbol: "Pa", name: "Pascals", category: .pressure, dimension: UnitPressure.newtonsPerMetersSquared),
            UnitDef(symbol: "GPa", name: "Gigapascals", category: .pressure, dimension: UnitPressure.gigapascals),
            UnitDef(symbol: "MPa", name: "Megapascals", category: .pressure, dimension: UnitPressure.megapascals),
            UnitDef(symbol: "kPa", name: "Kilopascals", category: .pressure, dimension: UnitPressure.kilopascals),
            UnitDef(symbol: "hPa", name: "Hectopascals", category: .pressure, dimension: UnitPressure.hectopascals),
            UnitDef(symbol: "inHg", name: "Inches Of Mercury", category: .pressure, dimension: UnitPressure.inchesOfMercury),
            UnitDef(symbol: "bar", name: "Bars", category: .pressure, dimension: UnitPressure.bars),
            UnitDef(symbol: "mbar", name: "Millibars", category: .pressure, dimension: UnitPressure.millibars),
            UnitDef(symbol: "mmHg", name: "Millimeters Of Mercury", category: .pressure, dimension: UnitPressure.millimetersOfMercury),
            UnitDef(symbol: "psi", name: "Pounds Per Square Inch", category: .pressure, dimension: UnitPressure.poundsForcePerSquareInch),
            UnitDef(symbol: "atm", name: "Standard Atmospheres", category: .pressure, factor: 101_325.0),
        ]

        // MARK: - Speed (base: m/s — includes fps!)
        list += [
            UnitDef(symbol: "m/s", name: "Meters Per Second", category: .speed, dimension: UnitSpeed.metersPerSecond),
            UnitDef(symbol: "km/h", name: "Kilometers Per Hour", category: .speed, dimension: UnitSpeed.kilometersPerHour),
            UnitDef(symbol: "mph", name: "Miles Per Hour", category: .speed, dimension: UnitSpeed.milesPerHour),
            UnitDef(symbol: "kn", name: "Knots", category: .speed, dimension: UnitSpeed.knots),
            UnitDef(symbol: "fps", name: "Feet Per Second", category: .speed, factor: 0.3048),
        ]

        // MARK: - Temperature (base: Kelvin)
        list += [
            UnitDef(symbol: "K", name: "Kelvin", category: .temperature, dimension: UnitTemperature.kelvin),
            UnitDef(symbol: "°C", name: "Degrees Celsius", category: .temperature, dimension: UnitTemperature.celsius),
            UnitDef(symbol: "°F", name: "Degrees Fahrenheit", category: .temperature, dimension: UnitTemperature.fahrenheit),
        ]

        // MARK: - Volume (base: Liters — includes hectoliters `hL`)
        list += [
            UnitDef(symbol: "ML", name: "Megaliters", category: .volume, dimension: UnitVolume.megaliters),
            UnitDef(symbol: "kL", name: "Kiloliters", category: .volume, dimension: UnitVolume.kiloliters),
            UnitDef(symbol: "hL", name: "Hectoliters", category: .volume, factor: 100.0),
            UnitDef(symbol: "L", name: "Liters", category: .volume, dimension: UnitVolume.liters),
            UnitDef(symbol: "dL", name: "Deciliters", category: .volume, dimension: UnitVolume.deciliters),
            UnitDef(symbol: "cL", name: "Centiliters", category: .volume, dimension: UnitVolume.centiliters),
            UnitDef(symbol: "mL", name: "Milliliters", category: .volume, dimension: UnitVolume.milliliters),
            UnitDef(symbol: "km³", name: "Cubic Kilometers", category: .volume, dimension: UnitVolume.cubicKilometers),
            UnitDef(symbol: "m³", name: "Cubic Meters", category: .volume, dimension: UnitVolume.cubicMeters),
            UnitDef(symbol: "dm³", name: "Cubic Decimeters", category: .volume, dimension: UnitVolume.cubicDecimeters),
            UnitDef(symbol: "cm³", name: "Cubic Centimeters", category: .volume, dimension: UnitVolume.cubicCentimeters),
            UnitDef(symbol: "mm³", name: "Cubic Millimeters", category: .volume, dimension: UnitVolume.cubicMillimeters),
            UnitDef(symbol: "in³", name: "Cubic Inches", category: .volume, dimension: UnitVolume.cubicInches),
            UnitDef(symbol: "ft³", name: "Cubic Feet", category: .volume, dimension: UnitVolume.cubicFeet),
            UnitDef(symbol: "yd³", name: "Cubic Yards", category: .volume, dimension: UnitVolume.cubicYards),
            UnitDef(symbol: "mi³", name: "Cubic Miles", category: .volume, dimension: UnitVolume.cubicMiles),
            UnitDef(symbol: "af", name: "Acre Feet", category: .volume, dimension: UnitVolume.acreFeet),
            UnitDef(symbol: "bsh", name: "Bushels", category: .volume, dimension: UnitVolume.bushels),
            UnitDef(symbol: "tsp", name: "Teaspoons", category: .volume, dimension: UnitVolume.teaspoons),
            UnitDef(symbol: "tbsp", name: "Tablespoons", category: .volume, dimension: UnitVolume.tablespoons),
            UnitDef(symbol: "fl oz", name: "Fluid Ounces", category: .volume, dimension: UnitVolume.fluidOunces),
            UnitDef(symbol: "cup", name: "Cups", category: .volume, dimension: UnitVolume.cups),
            UnitDef(symbol: "pt", name: "Pints", category: .volume, dimension: UnitVolume.pints),
            UnitDef(symbol: "qt", name: "Quarts", category: .volume, dimension: UnitVolume.quarts),
            UnitDef(symbol: "gal", name: "Gallons", category: .volume, dimension: UnitVolume.gallons),
            UnitDef(symbol: "imperial tsp", name: "Imperial Teaspoons", category: .volume, dimension: UnitVolume.imperialTeaspoons),
            UnitDef(symbol: "imperial tbsp", name: "Imperial Tablespoons", category: .volume, dimension: UnitVolume.imperialTablespoons),
            UnitDef(symbol: "imperial fl oz", name: "Imperial Fluid Ounces", category: .volume, dimension: UnitVolume.imperialFluidOunces),
            UnitDef(symbol: "imperial pt", name: "Imperial Pints", category: .volume, dimension: UnitVolume.imperialPints),
            UnitDef(symbol: "imperial qt", name: "Imperial Quarts", category: .volume, dimension: UnitVolume.imperialQuarts),
            UnitDef(symbol: "imperial gal", name: "Imperial Gallons", category: .volume, dimension: UnitVolume.imperialGallons),
            UnitDef(symbol: "metric cup", name: "Metric Cups", category: .volume, dimension: UnitVolume.metricCups),
        ]

        self.allUnits = list

        var exact: [String: UnitDef] = [:]
        var lower: [String: [UnitDef]] = [:]
        var names: [String: UnitDef] = [:]
        var cats: [UnitCategory: [UnitDef]] = [:]

        for u in list {
            exact[u.symbol] = u
            lower[u.symbol.lowercased(), default: []].append(u)
            names[u.name.lowercased()] = u
            cats[u.category, default: []].append(u)
        }

        var popular: [UnitDef] = []
        var seenSymbols = Set<String>()
        for sym in Self.popularUnitSymbols {
            if let u = exact[sym], !seenSymbols.contains(sym) {
                popular.append(u)
                seenSymbols.insert(sym)
            }
        }
        for u in list where !seenSymbols.contains(u.symbol) {
            popular.append(u)
            seenSymbols.insert(u.symbol)
        }
        self.popularOrderedUnits = popular

        self.byExactSymbol = exact
        self.byLowerSymbol = lower
        self.byLowerName = names
        self.byCategory = cats
    }

    public func convert(_ value: Double, from: UnitDef, to: UnitDef, binaryMode: Bool) -> Double? {
        guard from.category == to.category else { return nil }
        let base = from.toBase(value, binaryMode)
        return to.fromBase(base, binaryMode)
    }

    /// Resolves a unit token with case-sensitive symbol matching FIRST, then lexicon aliases,
    /// then unambiguous case-insensitive symbol/name fallback.
    public func resolve(_ rawToken: String, lexicon: Lexicon, allowTempShorthand: Bool = false) -> UnitDef? {
        let aliased = lexicon.applyCustomAlias(rawToken)
        let token = aliased.trimmingCharacters(in: .whitespaces)
        guard !token.isEmpty else { return nil }

        let lower = token.lowercased()

        // 1. Single-letter temperature shorthand (`f`, `c`, `k`) when both sides are temperatures
        // Must run before exact symbol match because `C` is also Coulombs.
        if allowTempShorthand {
            if lower == "f" || lower == "°f" { return byExactSymbol["°F"] }
            if lower == "c" || lower == "°c" { return byExactSymbol["°C"] }
            if lower == "k" { return byExactSymbol["K"] }
        }

        // 2. Exact case-sensitive symbol match (preserves Nm vs nm, B vs b, m vs M)
        if let exact = byExactSymbol[token] {
            return exact
        }

        // 3. Lexicon alias match (handles multi-language words like `metros`, `días`, `ftlb`, `kph`)
        if let mapped = lexicon.unitAliases[lower], let u = byExactSymbol[mapped] {
            return u
        }

        // 4. Exact unit name match (case-insensitive)
        if let byName = byLowerName[lower] {
            return byName
        }

        // 5. Case-insensitive symbol fallback ONLY when unambiguous (1 matching unit)
        if let candidates = byLowerSymbol[lower], candidates.count == 1 {
            return candidates[0]
        }

        // 6. Special case: `kb`/`mb`/`gb`/`tb` typed lowercase in natural language (Calculate Anything compat)
        // If someone types `100gb to mb`, lowercase `gb`/`mb` are ambiguous only between bits (`Gb`) and bytes (`GB`),
        // and in natural language lowercase `kb`/`mb`/`gb`/`tb` mean bytes (kilobytes/megabytes/gigabytes/terabytes).
        let storageByteLower: [String: String] = [
            "kb": "kB", "mb": "MB", "gb": "GB", "tb": "TB", "pb": "PB", "eb": "EB", "zb": "ZB", "yb": "YB",
            "kib": "KiB", "mib": "MiB", "gib": "GiB", "tib": "TiB", "pib": "PiB", "eib": "EiB", "zib": "ZiB", "yib": "YiB"
        ]
        if let byteSym = storageByteLower[lower], let u = byExactSymbol[byteSym] {
            return u
        }

        return nil
    }

    /// Resolves a pair of (origin, target) tokens, enabling temperature shorthand (`-25F to C`, `1120f c`)
    /// when both sides are temperature indicators.
    public func resolvePair(_ originToken: String, _ targetToken: String, lexicon: Lexicon) -> (UnitDef, UnitDef)? {
        let tempTokens: Set<String> = ["f", "c", "k", "°f", "°c", "fahrenheit", "celsius", "centigrade", "kelvin"]
        let bothTemp = tempTokens.contains(originToken.lowercased()) && tempTokens.contains(targetToken.lowercased())
        guard let from = resolve(originToken, lexicon: lexicon, allowTempShorthand: bothTemp),
              let to = resolve(targetToken, lexicon: lexicon, allowTempShorthand: bothTemp),
              from.category == to.category else {
            return nil
        }
        return (from, to)
    }

    /// Prefix/substring search for interactive `conv` mode.
    public func search(_ query: String, inCategory category: UnitCategory? = nil) -> [UnitDef] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let pool = category.flatMap { byCategory[$0] } ?? allUnits
        guard !q.isEmpty else { return pool }

        return pool.filter { u in
            u.symbol.lowercased().hasPrefix(q) ||
            u.name.lowercased().contains(q)
        }
    }

    /// Builds an AlfredItem for a completed unit conversion.
    public func makeResultItem(
        value: Double,
        from: UnitDef,
        to: UnitDef,
        settings: Settings,
        locale: Locale
    ) -> AlfredItem? {
        guard let converted = convert(value, from: from, to: to, binaryMode: settings.dataStorageBinaryMode) else {
            return nil
        }

        let formattedNumber: String
        let displayTitle: String
        if to.symbol == "ft" && settings.splitFeet {
            formattedNumber = Formatting.formatSplitFeet(converted, settings: settings, locale: locale)
            displayTitle = formattedNumber
        } else {
            formattedNumber = Formatting.formatDouble(
                converted,
                maxFractionDigits: settings.unitDecimalPlaces,
                settings: settings,
                locale: locale
            )
            displayTitle = "\(formattedNumber) \(to.symbol)"
        }

        let copyArg = settings.copyIncludeUnit ? displayTitle : formattedNumber
        let rawArg = Formatting.formatRawDouble(converted, maxFractionDigits: max(settings.unitDecimalPlaces, 6))

        var rateArg: String? = nil
        var rateSub: String? = nil
        if from.category != .temperature, let unitRate = convert(1.0, from: from, to: to, binaryMode: settings.dataStorageBinaryMode) {
            let rStr = Formatting.formatDouble(unitRate, maxFractionDigits: max(settings.unitDecimalPlaces, 4), settings: settings, locale: locale)
            rateArg = rStr
            rateSub = "Copy single-unit rate (1 \(from.symbol) = \(rStr) \(to.symbol))"
        }

        let inputFormatted = Formatting.formatDouble(value, maxFractionDigits: settings.unitDecimalPlaces, settings: settings, locale: locale, allowScientific: false)
        let largeType = "\(inputFormatted) \(from.symbol) = \(displayTitle)\n\(from.name) → \(to.name)"
        return AlfredItem(
            uid: "\(from.symbol)->\(to.symbol)",
            title: displayTitle,
            subtitle: "\(inputFormatted) \(from.name) → \(to.name)",
            arg: copyArg,
            autocomplete: "\(inputFormatted) \(from.symbol) to \(to.symbol)",
            valid: true,
            icon: Self.unitsIcon,
            text: AlfredText(copy: nil, largetype: largeType),
            mods: Formatting.buildMods(
                formattedArg: copyArg,
                rawArg: rawArg,
                unitRateArg: rateArg,
                unitRateSubtitle: rateSub
            )
        )
    }
}
