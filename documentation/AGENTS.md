# LinCity Rebuilt project goals

LinCity Rebuilt is a modern implementation of LinCity, a city-building and resource management game. Use the bundled LinCity 1.12.0 release at `resources/lincity-1.12.0.tar.gz` as the reference for the simulation and game rules.

Record each agreed departure from the original game in the [decision log](decisions.md), including its rationale, affected requirements and acceptance cases. Keep proposals distinct from approved changes.

## Platforms and toolchain

- Use Swift 6.4 and organize targets, signing and distribution in `LinCity.xcodeproj`.
- Write modern, idiomatic Swift that other programmers can learn from. Prefer clear names, small focused types and explicit ownership. Explain surprising game rules in comments and demonstrate them in tests.
- Apply feature and behavior changes to both Mac and iPad wherever they make sense. Use each platform’s native input and controls.
- Develop macOS 27 first, followed by iPadOS 27. Expect most play on iPad and give its touch experience independent design and testing.
- iPhone support is a possible later goal.

## Simulation and game rules

- Preserve the behavior of the underlying simulation and the original game rules as the interface evolves.
- Build the simulation as a standalone Swift module. Keep rendering, platform controls, file storage and iCloud outside the engine. See [decision D19](decisions.md) and the [implementation plan](simulation.md#implementation-and-test-plan).
- Pause stops simulation steps and gameplay timers until the player resumes. Keep building, bulldozing and inspection available while paused.

## Map and interface

- Replace the original fixed-resolution interface with a scalable, scrollable map that takes advantage of the available window or display space.
- Fill the main window with the map. Provide independently hideable left and right sidebars and a separate bottom-center pane for play speed and the event log.
- Use native controls and show building icons in the picker. Optimize layout and interaction for each platform. Share simulation behavior and saves while letting Mac and iPad workflows differ.
- Use Metal for the map and its overlays and SwiftUI for the surrounding interface as the current architectural direction. Revisit that split if prototyping points to a better fit.

## Saved games

- Make simulation results deterministic across Mac and iPad. Save and restore the full random number generator state and all other state needed for exact continuation. See [decision D08](decisions.md).
- Use a native, versioned Swift save format. The game must neither read nor write original LinCity save or scenario files.
- Save locally first, then synchronize automatically through the player's private iCloud account. Preserve both conflicting versions and let the player choose which to continue or keep both as separate cities. See [World and persistence](world-and-persistence.md).
