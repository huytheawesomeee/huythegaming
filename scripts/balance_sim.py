#!/usr/bin/env python3
"""Balance simulator for Pip's Pocket Cosmos.

Plays the game with a simple strategy and reports how long each run takes.
The formulas mirror core/game_state.gd, so numbers match the real game
closely but are not identical (time steps are coarser, and the strategy is
a model of a patient player, not a real one).

Strategy: at each step, save up for whichever purchase has the lowest
cost per extra stardust per second (generators, upgrades, and the value of
milestones). Buy it as soon as it is affordable. Collapse as soon as
prestige is available. After each collapse, buy the cheapest affordable
Dark Matter perks (offline perks have no effect here). Once The Big Bang (the
finale) is unlocked, stop buying and collapsing and save for it; buying it
ends the simulation.

Usage:
    python3 scripts/balance_sim.py                 # report to stdout
    python3 scripts/balance_sim.py --runs 6 --dt 0.5   # stop after 6 runs
    python3 scripts/balance_sim.py --runs 0            # run until The Big Bang
"""

import argparse
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"
MAX_RUN_SECONDS = 48 * 3600


def load(name):
    with open(DATA / name, encoding="utf-8") as f:
        return json.load(f)


class Sim:
    def __init__(self, generators, upgrades, milestones, threshold, dm_bonus, starting_stardust, growth,
                 perks=()):
        self.finale = next((u for u in upgrades if u.get("type") == "finale"), None)
        upgrades = [u for u in upgrades if u.get("type") != "finale"]
        self.finished_at = None
        self.total_time = 0.0
        self.perks = sorted(perks, key=lambda p: p["cost"])
        self.bought_perks = set()
        self.dm_spent = 0.0
        self.starting_stardust = starting_stardust
        self.growth = growth
        self.gens = generators
        self.upgrades = upgrades
        self.milestones = milestones
        self.threshold = threshold
        self.dm_bonus = dm_bonus
        # Persistent across runs.
        self.dark_matter = 0.0
        self.achieved = set()
        self.collapses = 0
        self.run_log = []
        self.first_run_events = []

    def current_threshold(self):
        return self.threshold * self.growth ** self.collapses

    def prestige_gain(self):
        return math.floor(math.sqrt(self.run_earned / self.current_threshold()))

    def perk_sum(self, effect):
        return sum(p["value"] for p in self.perks if p["effect"] == effect and p["id"] in self.bought_perks)

    def perk_product(self, effect):
        f = 1.0
        for p in self.perks:
            if p["effect"] == effect and p["id"] in self.bought_perks:
                f *= p["value"]
        return f

    def buy_perks(self):
        for p in self.perks:
            if p["id"] not in self.bought_perks and self.dark_matter - self.dm_spent >= p["cost"]:
                self.bought_perks.add(p["id"])
                self.dm_spent += p["cost"]

    def upgrade_cost(self, u):
        return u["cost"] * self.perk_product("upgrade_cost")

    def reset_run(self):
        self.currency = float(self.starting_stardust) + self.perk_sum("starting_stardust")
        self.run_earned = 0.0
        self.t = 0.0
        self.owned = {g["id"]: 0 for g in self.gens}
        self.purchased = set()
        self.events = []

    def global_mult(self):
        return 1.0 + (self.dm_bonus + self.perk_sum("dark_matter_bonus")) * self.dark_matter

    def gen_mult(self, gen_id):
        f = 1.0
        for u in self.upgrades:
            if u["id"] in self.purchased and u["target"] in (gen_id, "all"):
                if u.get("type", "multiplier") == "synergy":
                    f *= 1.0 + u["bonus_per_source"] * self.owned[u["source"]]
                else:
                    f *= u["multiplier"]
        for m in self.milestones:
            if m["id"] in self.achieved and m["generator"] == gen_id:
                f *= m["multiplier"]
        return f

    def pps(self):
        total = 0.0
        for g in self.gens:
            n = self.owned[g["id"]]
            if n:
                total += g["base_production"] * n * self.gen_mult(g["id"])
        return total * self.global_mult()

    def upgrade_unlocked(self, u):
        if "requires_generator" in u and self.owned[u["requires_generator"]] < u["requires_owned"]:
            return False
        if "requires_source_owned" in u and self.owned[u["source"]] < u["requires_source_owned"]:
            return False
        if "requires_types_owned" in u and sum(1 for n in self.owned.values() if n > 0) < u["requires_types_owned"]:
            return False
        return True

    def cost_gen(self, g):
        return g["base_cost"] * self.perk_product("generator_cost") * g["cost_growth"] ** self.owned[g["id"]]

    def candidates(self):
        """Yields (ratio, kind, item, cost, gain_pps)."""
        total = self.pps()
        gm = self.global_mult()
        for g in self.gens:
            gid = g["id"]
            n = self.owned[gid]
            cost = self.cost_gen(g)
            gain = g["base_production"] * self.gen_mult(gid) * gm
            # A milestone that this purchase reaches also adds its bonus.
            for m in self.milestones:
                if m["generator"] == gid and m["id"] not in self.achieved and n + 1 == m["owned"]:
                    gain += g["base_production"] * (n + 1) * self.gen_mult(gid) * (m["multiplier"] - 1) * gm
            yield (cost / gain, "generator", gid, cost, gain)
        for u in self.upgrades:
            if u["id"] in self.purchased:
                continue
            if not self.upgrade_unlocked(u):
                continue
            if u["target"] == "all":
                base = total
            else:
                base = self.target_pps(u["target"])
            if u.get("type", "multiplier") == "synergy":
                gain = base * u["bonus_per_source"] * self.owned[u["source"]]
            else:
                gain = base * (u["multiplier"] - 1)
            if gain <= 0:
                continue
            cost = self.upgrade_cost(u)
            yield (cost / gain, "upgrade", u["id"], cost, gain)

    def target_pps(self, gen_id):
        g = next(x for x in self.gens if x["id"] == gen_id)
        return g["base_production"] * self.owned[gen_id] * self.gen_mult(gen_id) * self.global_mult()

    def best(self):
        return min(self.candidates(), key=lambda c: c[0])

    def buy_best(self):
        bought_any = False
        while True:
            _, kind, item, cost, _gain = self.best()
            if self.currency < cost:
                return bought_any
            self.currency -= cost
            if kind == "generator":
                self.owned[item] += 1
                label = f"generator {item} #{self.owned[item]}"
            else:
                self.purchased.add(item)
                label = f"upgrade {item}"
            for m in self.milestones:
                if m["id"] not in self.achieved and self.owned[m["generator"]] >= m["owned"]:
                    self.achieved.add(m["id"])
                    label2 = f"milestone {m['id']}"
                    self.events.append((self.t, label2))
            self.events.append((self.t, label))
            bought_any = True

    def run(self, dt, run_index):
        self.reset_run()
        while self.t < MAX_RUN_SECONDS:
            gained = self.pps() * dt
            self.currency += gained
            self.run_earned += gained
            self.t += dt
            f = self.finale
            if f and self.upgrade_unlocked(f):
                # Once the ending is in reach, save for it instead of buying or collapsing.
                if self.currency >= self.upgrade_cost(f):
                    self.currency -= self.upgrade_cost(f)
                    self.finished_at = self.total_time + self.t
                    self.events.append((self.t, "THE BIG BANG"))
                    break
                continue
            self.buy_best()
            gain = self.prestige_gain()
            if gain >= 1:
                break
        gain = self.prestige_gain()
        summary = {
            "run": run_index,
            "minutes": self.t / 60.0,
            "dark_matter_gained": gain,
            "pps_at_end": self.pps(),
            "generators_bought": sum(self.owned.values()),
            "upgrades_bought": len(self.purchased),
            "milestones": len(self.achieved),
            "dm_before": self.dark_matter,
            "perks": len(self.bought_perks),
        }
        if run_index == 1:
            self.first_run_events = list(self.events)
        self.total_time += self.t
        summary["finished"] = self.finished_at is not None
        if summary["finished"]:
            summary["dark_matter_gained"] = 0
            self.run_log.append(summary)
            return summary
        self.dark_matter += gain
        self.collapses += 1
        self.buy_perks()
        self.run_log.append(summary)
        return summary


def fmt_time(seconds):
    if seconds < 3600:
        return f"{seconds / 60:.1f} min"
    return f"{seconds / 3600:.2f} h"


def fmt_num(x):
    for unit, size in (("T", 1e12), ("B", 1e9), ("M", 1e6), ("K", 1e3)):
        if abs(x) >= size:
            return f"{x / size:.2f}{unit}"
    return f"{x:.1f}"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--runs", type=int, default=0,
                        help="runs to simulate; 0 means until The Big Bang (at most 60)")
    parser.add_argument("--dt", type=float, default=0.5)
    parser.add_argument("--timeline", type=int, default=40,
                        help="number of purchases to list for the first run")
    parser.add_argument("--no-perks", action="store_true", help="never buy Dark Matter perks")
    parser.add_argument("--growth", type=float, default=None,
                        help="threshold multiplier per collapse (default: from config.json)")
    args = parser.parse_args()

    config = load("config.json")
    sim = Sim(
        load("generators.json"),
        load("upgrades.json"),
        load("milestones.json"),
        float(config["prestige_threshold"]),
        float(config["dark_matter_bonus"]),
        float(config["starting_stardust"]),
        args.growth if args.growth is not None else float(config.get("prestige_threshold_growth", 1.0)),
        [] if args.no_perks else load("perks.json"),
    )

    print("# Balance report")
    print()
    print("Generated by `scripts/balance_sim.py` from `data/*.json`. Re-run it after changing")
    print("content. The simulated player always buys the purchase with the lowest cost per")
    print("stardust-per-second gain, and collapses as soon as it can. Real players will vary.")
    print()
    print(f"Prestige threshold: {fmt_num(sim.threshold)} stardust for the first collapse, "
          f"x{sim.growth:g} after each collapse. "
          f"Dark matter bonus: +{sim.dm_bonus * 100:.0f}% per dark matter.")
    print()
    print("| Run | Length | Dark Matter gained | Total DM after | Perks owned during run | Generators bought | Upgrades | Milestones | Production/s at end |")
    print("|---|---|---|---|---|---|---|---|---|")
    limit = args.runs if args.runs > 0 else 60
    for i in range(1, limit + 1):
        s = sim.run(args.dt, i)
        print(f"| {s['run']} | {fmt_time(s['minutes'] * 60)} | {s['dark_matter_gained']} | "
              f"{sim.dark_matter:.0f} | {s['perks']} | {s['generators_bought']} | {s['upgrades_bought']} | "
              f"{s['milestones']} | {fmt_num(s['pps_at_end'])} |")
        if s["finished"]:
            break

    print()
    if sim.finished_at is not None:
        print(f"**Time to The Big Bang: {fmt_time(sim.finished_at)}** (run {len(sim.run_log)}).")
    else:
        print(f"The Big Bang was not reached in {len(sim.run_log)} runs ({fmt_time(sim.total_time)}).")

    print()
    print("## First run purchase timeline")
    print()
    print("| Time | Purchase |")
    print("|---|---|")
    for t, label in sim.first_run_events[:args.timeline]:
        print(f"| {fmt_time(t)} | {label} |")
    remaining = len(sim.first_run_events) - args.timeline
    if remaining > 0:
        print(f"| ... | {remaining} more purchases not shown |")


if __name__ == "__main__":
    main()
