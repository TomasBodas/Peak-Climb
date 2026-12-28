# Peak Climb

A vertical 2D mobile climbing game. Made with Free GPT Codex on Godot 4.8

# Play in the browser

[Play Peak Climb on GitHub Pages](https://tomasbodas.github.io/Peak-Climb/)

## Open
Import project.godot in Godot 4.8 and press F5.

## Levels
1. First Ascent — jumping, stamina and perfect jumps.
2. Glacier — slippery ice.
3. Highland Birds — birds and the parry collectible.
4. Strong Winds — lateral gusts and a snowy mountain.
5. Cracking Rock — white, breakable snow rock.
6. Wild Summit — rockfalls and all previous mechanics.

Touch the flag to complete a level. You have three lives for the entire run. Falling offscreen costs one life. After the last life, starting over returns you to level 1. Retrying with lives left preserves the current mountain layout. Level progress lasts for the current session.

## Controls
- Hold to grip rock.
- Drag down and release to launch upward. Drag sideways to move in the opposite direction.
- Each launch costs one of three stamina charges. Recover charges on the ground or solid rock.
- Release in the green timing zone for a perfect jump.
- Gold energy bars restore one stamina charge.
- From level 3, collect the parry token. Jump near a hazard to spend its single use and deflect an impact within 0.30 seconds.
- On PC, use the mouse. R starts a new run from level 1.

## Project
Each level generates a mountain when entered. Physics, generation and drawing are in climber.gd. Audio effects are temporary synthesized sounds.

For mobile builds, install Godot export templates and configure the Android or iOS tools. Export presets and signing credentials are not included.

## Time records
The timer starts with the first touch and runs during gameplay across all six levels. It pauses on level-complete and retry screens. The fastest full run is saved locally in user://best_time.cfg. The final summit screen displays NEW HIGH SCORE! when you beat the record.


## Victory audio
The final summit plays a unique synthesized victory fanfare. Earlier levels use the short level-complete sound.

## Updating the web build

1. Install the Godot 4.8 export templates using **Editor > Manage Export Templates**.
2. Open **Project > Export**, select the **Web** preset and export to `docs/index.html`.
3. Commit and push the updated `docs/` files to `main`. GitHub Pages publishes them automatically.

