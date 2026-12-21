# Warehouse Logistics Greybox Prototype (Godot 4)

A minimal, playable 2D side-scrolling (left-to-right) warehouse logistics greybox prototype built in **Godot 4** using simple colored shapes (`ColorRect` / `Label`) and modular GDScript.

## Core Loop & Mechanics
- **Point-and-click movement**: Click anywhere on the floor to move the player (`CharacterBody2D`) using `move_and_slide()`.
- **Inbound pallet stacking rule**: Click a box on the left inbound pallet to pick it up **only** if it is on the top layer (no box stacked directly above it).
- **Free shelf picking**: Click any box placed on the middle storage shelf to pick it up freely.
- **Transfer & equipment release**:
  - Click a box to equip it onto the player's `HoldPoint`.
  - Click the `PushCart`, any empty `Shelf` slot, or the `Outbound Dock` to transfer the held box.
  - Click the `PushCart` while empty-handed to push it; click **Release Cart** in the HUD before picking up boxes manually, or **Drop Held Box** to set a box on the floor.
- **Weight tracking**: Each of the 3 boxes spawns with a randomized weight (`8–22 kg`). The player has a `25 kg` manual carry cap, while the push cart supports up to `45 kg` (3 boxes) and reduces movement speed proportionally while being pushed.

## How to Run
1. Install **Godot 4** (4.2+ / 4.3+ recommended, Standard edition).
2. Open the Godot Project Manager, click **Import**, and select `project.godot`.
3. Press **F5** (or click the Play button) to run `res://scenes/Main.tscn`.
