"""
Fetch initial states of the largest Solar System bodies from NASA/JPL into data/bodies.json.

State vectors come from Horizons: barycentric (500@0), ICRF, TDB, km and km/s.
GM (km^3/s^2) and radius (km) come from the Horizons physical data header for
the Sun, planets and moons, and from SBDB for small bodies. Bodies without a
measured GM get `gm: null` and a `gm_estimate` from radius and assumed density.
Well-known bodies get an approximate true `color` as [r, g, b], others `color: null`.
"""

import argparse
import json
import math
import re
import time
from concurrent.futures import ThreadPoolExecutor
from dataclasses import asdict, dataclass
from functools import partial
from pathlib import Path
from typing import Any

import requests

HORIZONS_URL = "https://ssd.jpl.nasa.gov/api/horizons.api"
SBDB_URL = "https://ssd-api.jpl.nasa.gov/sbdb_query.api"
OUTPUT = Path(__file__).resolve().parents[2] / "data" / "bodies.json"

J2000 = 2451545.0

# km^3 / (kg s^2)
G = 6.6743e-20

# kg / km^3, assumed for gm_estimate
DENSITY = 2.0e12

# Horizons answers 503 under heavier concurrency.
WORKERS = 2
RETRIES = 6

# Extra candidates fetched so that failed requests do not leave the output short.
SPARES = 10

# Sun, planets and Pluto, always included.
PRIMARIES = [10, 199, 299, 399, 499, 599, 699, 799, 899, 999]
KINDS = {10: "star", 999: "dwarf_planet"}

# Large TNOs without diameter or GM in SBDB: spkid, name, radius km, mass kg.
CURATED = [
    (20136199, "Eris", 1163.0, 1.66e22),
    (20136108, "Haumea", 798.0, 4.006e21),
    (20136472, "Makemake", 715.0, None),
    (20225088, "Gonggong", 615.0, 1.75e21),
    (20050000, "Quaoar", 555.0, 1.2e21),
    (20090377, "Sedna", 500.0, None),
    (20090482, "Orcus", 455.0, 6.348e20),
    (20120347, "Salacia", 423.0, 4.922e20),
    (20174567, "Varda", 374.0, 2.45e20),
]

# Approximate true colors for display, keyed by output name. JPL has no such data.
COLORS = {
    "Sun": [255, 236, 170],
    "Mercury": [151, 151, 159],
    "Venus": [227, 206, 155],
    "Earth": [79, 129, 198],
    "Mars": [193, 68, 14],
    "Jupiter": [216, 180, 140],
    "Saturn": [227, 208, 154],
    "Uranus": [172, 229, 238],
    "Neptune": [72, 115, 221],
    "Pluto": [210, 180, 150],
    # Moons.
    "Moon": [190, 190, 190],
    "Phobos": [120, 110, 100],
    "Deimos": [150, 135, 120],
    "Io": [235, 220, 110],
    "Europa": [200, 180, 150],
    "Ganymede": [160, 150, 140],
    "Callisto": [110, 100, 90],
    "Mimas": [180, 180, 180],
    "Enceladus": [240, 245, 250],
    "Tethys": [220, 220, 220],
    "Dione": [200, 200, 200],
    "Rhea": [190, 185, 180],
    "Titan": [230, 170, 80],
    "Iapetus": [160, 140, 120],
    "Miranda": [170, 170, 170],
    "Ariel": [190, 185, 180],
    "Umbriel": [110, 105, 100],
    "Titania": [180, 170, 165],
    "Oberon": [160, 145, 135],
    "Triton": [210, 190, 190],
    "Charon": [150, 140, 135],
    # Dwarf planets and large small bodies.
    "1 Ceres": [140, 135, 130],
    "2 Pallas": [150, 150, 155],
    "4 Vesta": [170, 165, 160],
    "Eris": [240, 240, 240],
    "Haumea": [230, 230, 230],
    "Makemake": [200, 150, 120],
    "Gonggong": [180, 90, 70],
    "Quaoar": [170, 110, 90],
    "Sedna": [190, 80, 60],
    "Orcus": [150, 150, 150],
}

# Horizons header formats vary, e.g. "GM, km^3/s^2 = ", "GM (km^3/s^2) = ",
# "GM (planet) km^3/s^2 = ", and radii can be triaxial: "Radius (km) = 17.2x15.4x10.4".
NUM = r"[0-9]+(?:\.[0-9]*)?(?:[eE][-+]?[0-9]+)?"
GM_RE = re.compile(rf"\bGM(?: \(planet\))?[ ,]*\(?km\^3/s\^2\)?[ \t]*=[ \t]*~?({NUM})")
MEAN_RADIUS_RE = re.compile(rf"mean radius[^=\n]*=[ \t]*~?({NUM})", re.IGNORECASE)
RADIUS_RE = re.compile(rf"\bRadius \(km[^)\n]*\)[ \t]*=[ \t]*~?({NUM}(?:x{NUM})*)")

session = requests.Session()


@dataclass
class Body:
    name: str
    kind: str
    horizons_id: str
    parent: str | None = None
    gm: float | None = None
    gm_estimate: float | None = None
    radius: float | None = None
    pos: list[float] | None = None
    vel: list[float] | None = None
    color: list[int] | None = None


# >------------------------------------------------------------------------ HTTP


def get_json(url: str, params: dict[str, str]) -> Any:
    for attempt in range(RETRIES):
        try:
            response = session.get(url, params=params, timeout=60)
            response.raise_for_status()
            return response.json()
        except (requests.RequestException, ValueError):
            if attempt == RETRIES - 1:
                raise
            time.sleep(2**attempt)


def horizons(command: str, **params: str) -> str:
    data = get_json(
        HORIZONS_URL, {"format": "json", "COMMAND": f"'{command}'", **params}
    )
    return data["result"]


# >--------------------------------------------------------------------- Parsing


def parse_gm(text: str) -> float | None:
    match = GM_RE.search(text)
    return float(match.group(1)) if match else None


def parse_radius(text: str) -> float | None:
    match = MEAN_RADIUS_RE.search(text) or RADIUS_RE.search(text)
    if not match:
        return None

    axes = [float(a) for a in match.group(1).split("x")]
    return math.prod(axes) ** (1 / len(axes))


def estimate_gm(radius: float) -> float:
    return G * DENSITY * 4 / 3 * math.pi * radius**3


# >----------------------------------------------------------------------- Fetch


def major_bodies() -> dict[int, str]:
    """Horizons major body list, as {id: name}."""
    text = horizons("MB")
    rows = re.findall(r"^\s+(\d+)  (.{34})", text, re.MULTILINE)
    return {int(i): name.strip() for i, name in rows}


def fetch_state(body: Body, epoch: float) -> bool:
    """Fills the state vector, and GM and radius from the header if missing."""
    try:
        text = horizons(
            body.horizons_id,
            EPHEM_TYPE="VECTORS",
            CENTER="'500@0'",
            TLIST=f"'{epoch}'",
            REF_PLANE="FRAME",
            OUT_UNITS="KM-S",
            VEC_TABLE="2",
            CSV_FORMAT="YES",
        )
    except (requests.RequestException, KeyError) as e:
        print(f"skipped {body.name}: {e}")
        return False

    row = re.search(r"\$\$SOE\s*(.*)", text)
    if not row:
        print(f"skipped {body.name}: no state vector")
        return False

    # JDTDB, Calendar Date, X, Y, Z, VX, VY, VZ.
    values = [float(v) for v in row.group(1).split(",")[2:8]]
    body.pos = values[:3]
    body.vel = values[3:]

    if body.gm is None:
        body.gm = parse_gm(text)
    if body.radius is None:
        body.radius = parse_radius(text)

    return True


def fetch_states(bodies: list[Body], epoch: float) -> list[Body]:
    """Fetches all bodies concurrently, returning the ones that succeeded."""
    with ThreadPoolExecutor(WORKERS) as pool:
        fetched = list(pool.map(partial(fetch_state, epoch=epoch), bodies))
    return [body for body, ok in zip(bodies, fetched, strict=True) if ok]


def small_bodies(limit: int) -> list[Body]:
    """Curated TNOs, followed by the largest SBDB bodies by diameter."""
    bodies = [
        Body(name, "small_body", f"DES={spkid};", gm=mass and G * mass, radius=radius)
        for spkid, name, radius, mass in CURATED
    ]

    data = get_json(
        SBDB_URL,
        {
            "fields": "spkid,pdes,name,diameter,GM",
            "sb-cdata": json.dumps({"AND": ["diameter|DF"]}),
            "sort": "-diameter",
            "limit": str(limit),
        },
    )

    curated = {spkid for spkid, *_ in CURATED}
    for spkid, pdes, name, diameter, gm in data["data"]:
        if int(spkid) in curated:
            continue

        bodies.append(
            Body(
                name=f"{pdes} {name}" if name else pdes,
                kind="small_body",
                horizons_id=f"DES={spkid};",
                gm=float(gm) if gm else None,
                radius=float(diameter) / 2,
            )
        )

    return bodies


# >------------------------------------------------------------------------ Main


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--limit", type=int, default=300, help="total number of bodies")
    parser.add_argument(
        "--epoch", type=float, default=J2000, help="JD TDB, default J2000.0"
    )
    args = parser.parse_args()

    limit: int = args.limit
    epoch: float = args.epoch
    names = major_bodies()

    primaries = [Body(names[i], KINDS.get(i, "planet"), str(i)) for i in PRIMARIES]
    primaries = fetch_states(primaries, epoch)

    # Classic moon ids are xNN with NN in 01..98, with the planet at x99. A moon's
    # radius is only known from its Horizons header, so all of them are fetched.
    moons = [
        Body(names[i], "moon", str(i), parent=names.get(i // 100 * 100 + 99))
        for i in names
        if 100 < i < 1000 and 0 < i % 100 < 99
    ]
    moons = fetch_states(moons, epoch)

    # Rank moons and small bodies by radius. Only the top small bodies are fetched.
    candidates = [b for b in moons if b.radius] + small_bodies(limit)
    candidates.sort(key=lambda b: b.radius or 0.0, reverse=True)

    slots = limit - len(primaries)
    top = candidates[: slots + SPARES]
    _ = fetch_states([b for b in top if b.pos is None], epoch)
    bodies = primaries + [b for b in top if b.pos is not None][:slots]

    for body in bodies:
        if body.gm is None and body.radius:
            body.gm_estimate = estimate_gm(body.radius)
        body.color = COLORS.get(body.name)

    output = {
        "epoch_jd_tdb": epoch,
        "frame": "ICRF",
        "center": "500@0",
        "units": "km, km/s, km^3/s^2",
        "bodies": [asdict(b) for b in bodies],
    }

    OUTPUT.parent.mkdir(exist_ok=True)
    OUTPUT.write_text(json.dumps(output, indent=2) + "\n")
    print(f"wrote {len(bodies)} bodies to {OUTPUT}")


if __name__ == "__main__":
    main()
