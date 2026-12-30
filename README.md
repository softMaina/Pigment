# Pigment

A portrait paint studio for touchscreens and desktop. Mix seven materials, solve six color challenges and collect reusable shades.

<img src="previews/glitter.png" width="235" alt="Glitter"> <img src="previews/slime.png" width="235" alt="Slime"> <img src="previews/sand.png" width="235" alt="Kinetic sand">

Import project.godot in Godot 4.7.2 and press F5. With Godot on your path, you can also run these commands from the repository root.

    godot --headless --editor --import
    godot --path .

## Free play

Drag through the bowl with a finger or mouse. Tap a swatch to dispense a color or drag it into the bowl. The slider changes the stirring radius. The back arrow restores up to ten previous paint states, including after clearing the bowl. The trash button empties the bowl.

The seven buttons change the whole bowl's finish and how subsequent strokes and drops behave. Try fresh drops after switching.

- Cream holds raised banks and combed grooves.
- Powder scatters grains and breaks into mottled clumps.
- Watercolor lays down a translucent wash and blends over a wider area.
- Metallic uses the thick base with reflective highlights.
- Glitter adds tiny sparkling flakes that catch the light.
- Slime stretches a wider, glossy ribbon with each stroke.
- Kinetic sand piles up in ridges with crumbly edges.

## Sound

Wet and dry rubbing sounds follow your strokes. Faster movement raises their level and pitch. Tap the speaker icon to mute or restore all effects. The mono loops and pop are edited from a Sound-generated foley recording.

## Challenges

Each of six untimed challenges starts with two colors. Match the target chip by stirring inside the ring. Lift your finger to score. Add more of either ingredient to adjust the shade. The score measures how closely individual dye proportions across the ring match the goal. Empty spots reduce the score. A score of 80% unlocks Next. Skip moves on at any time. The trash button restarts the current challenge. After Lilac, the sequence loops.

Free play retains its paint, undo history and medium when switching modes. Returning to challenges restarts the current target. The current bowl resets on relaunch.

## Collection

Earn a shade by matching its challenge. Choose a locked shade to jump to its challenge or tap an unlocked shade to add its recipe to free play. Unlocks and the mute setting are saved locally in `user://collection.cfg`.

<img src="previews/album.png" width="235" alt="Completed collection">

## Rendering and tests

The GPU alternates between two 640 × 640 surfaces storing red, yellow and blue pigment coordinates and thickness. The lighting shader estimates normals from thickness. The model approximates paint and grain motion. It does not conserve fluid volume or simulate pigment spectra. Neutral mixtures can skew brown.

Run the desktop smoke test with a graphical Godot executable.

    godot --script check.gd --disable-vsync

It checks clear, undo, primary pairs, six challenges, free-play restoration, collectible reload, mute, playback and medium selection. Screenshots go to Godot's user data folder. Sample renders are in previews. Fredoka is bundled under the [SIL Open Font License](Fredoka-LICENSE.txt).
