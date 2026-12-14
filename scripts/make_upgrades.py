#!/usr/bin/env python3
"""Writes data/upgrades.json from data/generators.json.

Edit the tables here and re-run, rather than editing the JSON by hand:

    python3 scripts/make_upgrades.py

Three kinds of upgrade:
- tier: x2 to one generator, unlocked by owning TIER_COUNTS of it. Costs
  TIER_COST_FACTOR times the generator's price at that count.
- synergy: one generator gets +SYNERGY_BONUS per generator of the one before it.
- global: x GLOBAL_MULTIPLIER to every generator, unlocked by owning
  GLOBAL_TYPES different generator types.
- finale: The Big Bang, which ends the game. Placed by the balance simulator
  at about 4 hours (see docs/balance_notes.md).
"""

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"

TIER_COUNTS = [10, 25, 50, 100, 150]
TIER_COST_FACTOR = 5.0
SYNERGY_OWNED = 50
SYNERGY_BONUS = 0.01
SYNERGY_COST_FACTOR = 10.0
GLOBAL_TYPES = [1, 3, 5, 7, 9]
GLOBAL_COST_FACTOR = 1000.0
GLOBAL_MULTIPLIER = 1.5
FINALE = {
    "id": "big_bang",
    "name": "The Big Bang",
    "description": "Pour everything into one point and start a new universe. Ends the game; you can keep playing after.",
    "type": "finale",
    "cost": 5e12,
    "requires_generator": "quasar_well",
    "requires_owned": 5,
}

# Tier names per generator. The first id and name of each are kept from the
# original upgrades, so existing saves keep them.
TIER_NAMES = {
    "asteroid_miner": [("sharper_drills", "Sharper Drills"), "Diamond Drills", "Magnetic Sorters", "Swarm Mining", "Belt Cracker"],
    "orbital_probe": [("probe_vectoring", "Probe Vectoring"), "Deep Antennas", "Probe Swarms", "Gravity Slings", "Self-Building Probes"],
    "solar_collector": [("mirror_panels", "Mirror Panels"), "Photon Traps", "Sun Sails", "Corona Taps", "Star Lattice"],
    "comet_harvester": [("ion_harvesters", "Ion Harvesters"), "Tail Nets", "Ice Refineries", "Comet Herding", "Oort Reapers"],
    "nebula_siphon": [("stellar_gravity", "Stellar Gravity"), "Gas Lenses", "Dust Spinners", "Pillar Pumps", "Nursery Wells"],
    "star_forge": [("fusion_hearts", "Fusion Hearts"), "White Anvils", "Neutron Bellows", "Twin Forges", "Supergiant Furnace"],
    "dyson_fragment": [("shell_weaving", "Shell Weaving"), "Mirror Swarms", "Ringworld Struts", "Closed Shells", "Matryoshka Brain"],
    "pulsar_lathe": [("resonant_cores", "Resonant Cores"), "Beam Polishers", "Spin Governors", "Magnetar Chucks", "Millisecond Lathes"],
    "galactic_engine": [("event_horizon_mapping", "Event Horizon Mapping"), "Spiral Pistons", "Bar Drives", "Halo Turbines", "Cluster Gearbox"],
    "quasar_well": [("quasar_lensing", "Quasar Lensing"), "Jet Collimators", "Accretion Pumps", "Blazar Taps", "Core Ignition"],
}

GLOBAL_NAMES = [
    ("cosmic_alignment", "Cosmic Alignment"),
    ("galactic_harmony", "Galactic Harmony"),
    ("dark_flow", "Dark Flow"),
    ("cosmic_web", "Cosmic Web"),
    ("unified_field", "Unified Field"),
]


def slug(name):
    return "".join(c if c.isalnum() else "_" for c in name.lower()).strip("_")


def round_cost(x):
    """Rounds to 2 significant figures so prices read cleanly."""
    if x <= 0:
        return 0
    digits = len(str(int(x))) - 2
    return float(round(x / 10 ** digits) * 10 ** digits) if digits > 0 else float(round(x))


def price_at(gen, owned):
    return gen["base_cost"] * gen["cost_growth"] ** owned


def main():
    generators = json.loads((DATA / "generators.json").read_text(encoding="utf-8"))
    upgrades = []

    for gen in generators:
        names = TIER_NAMES[gen["id"]]
        for tier, count in enumerate(TIER_COUNTS):
            entry = names[tier]
            uid, name = entry if isinstance(entry, tuple) else (slug(entry), entry)
            upgrades.append({
                "id": uid,
                "name": name,
                "description": f"{gen['name']}s produce twice as much.",
                "type": "multiplier",
                "cost": round_cost(price_at(gen, count) * TIER_COST_FACTOR),
                "target": gen["id"],
                "multiplier": 2,
                "requires_generator": gen["id"],
                "requires_owned": count,
            })

    for source, target in zip(generators, generators[1:]):
        upgrades.append({
            "id": f"{source['id']}_to_{target['id']}",
            "name": f"{source['name']} Link",
            "description": f"{target['name']}s gain +{SYNERGY_BONUS * 100:g}% per {source['name']} owned.",
            "type": "synergy",
            "cost": round_cost(price_at(target, SYNERGY_OWNED) * SYNERGY_COST_FACTOR),
            "target": target["id"],
            "source": source["id"],
            "bonus_per_source": SYNERGY_BONUS,
            "requires_generator": target["id"],
            "requires_owned": SYNERGY_OWNED,
            "requires_source_owned": SYNERGY_OWNED,
        })

    for (uid, name), types in zip(GLOBAL_NAMES, GLOBAL_TYPES):
        upgrades.append({
            "id": uid,
            "name": name,
            "description": f"Every generator produces {(GLOBAL_MULTIPLIER - 1) * 100:g}% more.",
            "type": "multiplier",
            "cost": round_cost(generators[types - 1]["base_cost"] * GLOBAL_COST_FACTOR),
            "target": "all",
            "multiplier": GLOBAL_MULTIPLIER,
            "requires_types_owned": types,
        })

    upgrades.append(FINALE)

    lines = ",\n".join("\t" + json.dumps(u) for u in upgrades)
    (DATA / "upgrades.json").write_text("[\n" + lines + "\n]\n", encoding="utf-8")
    print(f"Wrote {len(upgrades)} upgrades to data/upgrades.json")


if __name__ == "__main__":
    main()
