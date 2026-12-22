# Warehouse Logistics Greybox Prototype (Godot 4)

A playable 2D side-scrolling (left-to-right) warehouse logistics game built in **Godot 4** using simple colored shapes (`ColorRect` / `Label`) and modular GDScript.

## Gameplay Loop
- **Color-Coded SKU Boxes**: `RED` (Tools), `BLU` (Tech), `GRN` (Food), and `GLD` (Parts) boxes arrive on the 2×3 **Inbound Pallet** on the left (automatically and via **Call Delivery**).
- **Live Outbound Orders**: Up to 3 timed shipping orders appear at the top of the screen. Deliver matching SKU boxes to the **Outbound Dock** on the right to earn cash, score, and speed bonuses.
- **Storage Shelf Organization**: Dig through inbound stacks (top-layer picking rule) and organize extra boxes onto the middle **Storage Shelf** for a `+$5` organization bonus and free 1-click retrieval later.
- **Shifts & Upgrade Shop**: Each shift lasts 90+ seconds. Between shifts, spend earned cash on:
  - **Work Boots** (Walk Speed `+40 px/s` per level)
  - **Lifting Belt** (Carry Cap `+8 kg` per level & unlocks high-value `★` Heavy Bonus Crates)
  - **Heavy-Duty Cart** (`+15 kg` & `+1` box slot per level, up to 6 stacked boxes)

## Controls
- **Click floor**: Walk left/right (`move_and_slide()`).
- **Click your character (or the cart empty-handed)**: Toggle grabbing/releasing the **PushCart**.
- **Click top inbound box / any shelf or cart box**: Pick up onto your hold point (release cart first).
- **Click PushCart / Shelf Slot / Outbound Dock while holding a box**: Load, shelve, or ship the box.
- **Drop Held Box / Call Delivery**: Available in the top bar.

## How to Run / Update
1. Install **Godot 4** (4.2+ / 4.3+ recommended, Standard edition).
2. Clone the repo (`git clone https://github.com/michaelsimoes928-bot/Warehouse-game.git`) or pull updates (`git pull`).
3. Open `project.godot` in Godot 4 and press **F5**.
