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
    odin build cmd/{{ cmd }} {{ flags }} -o:speed -out:build/{{ cmd }}

# Type-check the core packages and every scenario
check:
    odin check core/sim {{ flags }} -no-entry-point
    odin check core/render {{ flags }} -no-entry-point
    for d in cmd/*/; do odin check "$d" {{ flags }}; done

# Clean build artifacts.
clean:
    rm -rf build
