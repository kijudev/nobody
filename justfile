flags := "-vet"

default: run

# Build and run a scenario from cmd/
run cmd="solar_system" *args="": (build cmd)
    ./build/{{ cmd }} {{ args }}

# Build a scenario from cmd/ into build/
build cmd="solar_system":
    @mkdir -p build
    odin build cmd/{{ cmd }} {{ flags }} -out:build/{{ cmd }}

# Optimised build
release cmd="solar_system":
    @mkdir -p build
    odin build cmd/{{ cmd }} {{ flags }} -o:speed -microarch:native -out:build/{{ cmd }}

# Type-check the core packages and every scenario
check:
    odin check core/sim {{ flags }} -no-entry-point
    odin check core/render {{ flags }} -no-entry-point
    odin check core/visual {{ flags }} -no-entry-point
    for d in $(dirname cmd/*/*.odin | sort -u); do odin check "$d" {{ flags }} || exit 1; done

# Clean build artifacts.
clean:
    rm -rf build

# Fetch initial states of the largest Solar System bodies from JPL into data/
fetch *args="":
    python3 cmd/fetch_bodies/main.py {{ args }}
