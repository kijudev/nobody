# Nobody

Nobody is a work-in-progress 3D n-body simulation of the Solar System, with a trajectory planner for interplanetary transfers built on top of it.
I aspire to build a system that could discover gravity assits from first principles.

## Roadmap

- [x] Naive data-oriented varlet-based simulation engine.
- [x] Basic Raylib renderer.
- [ ] Seed the simulation with the actual solar system data.
- [ ] Vectorize the hell out of the solver.
- [ ] Optimized shader-based redering with SDL3 GPU and Slang.
- [ ] Corrections, many of them.
- [ ] Hierarchical timesteps.
- [ ] Better integration methods.
- [ ] Saving Solar System evolution as Chebyshev polynomial segments.
- [ ] Load and run the simulation and visulisation from python.
- [ ] Neural network in `core` (forward pass).
- [ ] Evolutionary genetic algorithms in the python frontend.
- [ ] Implement the learning loop.

## Scope

- High-precision numerical simulation of the Solar System using hierarchical timesteps.
- A binary format for storing the simulation output as Chebyshev polynomial segments, similar to JPL ephemerides (we will see about that).
- Real-time 3D visualization.
- A trajectory planner for interplanetary transfers.
- A toy neuroevolution model (a neural network trained with a genetic algorithm) for finding trajectories.

The performance-critical core is written in Odin. The glue code is written in Python, which calls into Odin through its C ABI.

## Numerical simulation

Everything is integrated numerically. There are no analytical solutions with correction terms layered on top.

The Solar System spans a huge range of scales, so the simulation has to handle both far-field interactions and close encounters, efficiently and precisely. Nobody does not use approximate methods such as FMM or Barnes-Hut. Instead, it sums interactions directly between every pair of bodies, which is O(n^2). This stays affordable because only a few dozen bodies are massive. Spacecraft, small asteroids and dust are massless test particles, so the cost for them is O(n*m).

- **Far field:** symplectic integrators (e.g. Wisdom-Holman).
- **Close encounters:** high-order adaptive integrators (e.g. IAS15 or RK8(7)).

## Conventions

- Barycentric reference frame (ICRF), with time in **Barycentric Dynamical Time (TDB)**.
- Gravitational parameters (GM) are used directly, since they are known far more precisely than G and M separately.

## Physical effects

### Gravitational

- **Post-Newtonian corrections (1PN)**, using the Einstein-Infeld–Hoffmann (EIH) equations.
- **Oblateness**: zonal harmonics (J2, J3, ...), or in full, a spherical harmonic expansion of the gravity field.
- **Mascons**: local mass concentrations. These matter for low lunar orbits.
- **Tidal deformation and dissipation**.
- **Solar mass loss** (long-term runs).
- **Galactic tide** (long-term runs, Oort cloud).

### Non-gravitational

- **Solar radiation pressure (SRP)**, including eclipses.
- **Yarkovsky effect**: thermal recoil thrust on small asteroids.
- **Cometary outgassing**, using the Marsden model.
- **Poynting–Robertson drag**: makes dust spiral inward.
- **Solar wind pressure**: on dust.

# APIs

- **NASA / JPL Horizons API:** https://ssd-api.jpl.nasa.gov/doc/horizons.html

# Sources

- **WHFast** simplectic integrator article: https://arxiv.org/abs/1506.01084
- **IAS15** adaptive integrator article: https://arxiv.org/abs/1409.4779
- https://blog.otoro.net/2017/10/29/visual-evolution-strategies/
- https://openai.com/index/evolution-strategies/
