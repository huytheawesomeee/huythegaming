# AI-painted art

Made with DaVinci AI, model NANO_BANANA_3 at 1K. `scripts/import_ai_art.py` turns
these JPGs into the sprites in `art/sprites/`. To change one, generate a new image
with the prompt below, save it here under the same name, and re-run the script.
Steam asks you to disclose AI-generated content on the store page.

- `background.jpg` (21:9): Soft watercolor painting of deep space for a cozy storybook game: a wide dark indigo and violet nebula with warm peach glow on the left, tiny scattered stars, wet-on-wet blooms and paper texture. No planets, no text.
- `planet.jpg` (1:1): Soft watercolor storybook planet, warm peach and coral bands with a golden highlight, centered on a plain pure black background, paper texture, no text.

Generator icons (1:1, `planet.jpg` as the style reference). Each prompt starts:
"Soft watercolor storybook game icon, single object centered, plain pure black
background, no text:" and ends "Same painterly watercolor paper texture as the reference."

- `asteroid_miner.jpg`: a small cute mining drill robot clinging to a grey asteroid, drilling it, with sparkling golden stardust spraying out.
- `orbital_probe.jpg`: a small round satellite probe with two blue solar wings and a golden antenna dish.
- `solar_collector.jpg`: a large tilted solar collector panel array, deep blue cells with golden frame, catching warm sunlight rays.
- `comet_harvester.jpg`: an icy blue-white comet with a glowing tail, and a small spaceship with a scoop net collecting ice from it.
- `nebula_siphon.jpg`: a glass funnel-shaped siphon machine sucking a swirl of pink and violet nebula gas into a round tank.
- `star_forge.jpg`: a cosmic anvil forge with a small bright yellow-white newborn star glowing on it, sparks flying, a hammer beside.
- `dyson_fragment.jpg`: a curved fragment of a golden hexagon-plated Dyson sphere shell wrapping partly around a small glowing orange sun.
- `pulsar_lathe.jpg`: a spinning cyan pulsar star with two bright beams shooting out from its poles, held in a brass lathe machine with gears.
- `galactic_engine.jpg`: a spiral galaxy turning like a giant engine wheel, with golden gears and pistons around its rim.
- `quasar_well.jpg`: a quasar, a dark black hole with a brilliant swirling white-violet accretion disc and two tall bright jets of light, set inside a stone ring well.

## Story chapters

Each chapter is a 16:9 painting (`asteroid_miner.jpg` and `planet.jpg` as references,
so Pip looks the same) animated into a 5 s clip with MiniMax H3 Max Turbo at 480P,
using the painting as the start frame. Clips are in `story/<id>.mp4`; chapter text is
in `data/story.json`. Painting prompts start "Soft watercolor storybook illustration,
wide cinematic scene, no text." and end "Paper texture, same painterly style as the references."

- `the_last_spark`: Pip sits alone on a cold grey asteroid under a fading universe, one golden spark in its hand. Clip: Pip looks up, the spark pulses, faint stars flicker out.
- `not_alone`: Pip beside a pile of golden stardust waves at a probe that blinks back; a faint map of dead stars. Clip: Pip waves, the probe blinks, the map shimmers.
- `kindling`: Pip hammers a cosmic anvil and a new star bursts into light. Clip: the hammer swings, the star flares, sparks fly.
- `into_the_dark`: Pip falls into a black hole full of ghostly memories of earlier robots and universes. Clip: the disc swirls, Pip drifts in, the ghosts fade in and out.
- `the_well`: Pip at an ancient stone well where a quasar shines at the galaxy's center. Clip: the jets pulse, the galaxy turns, Pip gazes up.
- `a_new_dawn`: The Big Bang; Pip, small against the light, holds up its spark. Clip: the light expands, galaxies spin, new stars scatter.

## Title screen and music

- `title.jpg` (16:9, 2K; `asteroid_miner.jpg`, `planet.jpg`, `background.jpg` as references): Soft watercolor storybook title-screen illustration, no text. Pip on an asteroid at the left holds up a golden spark toward a big peach planet with a probe, a solar panel and a comet orbiting; golden stardust swirls. The right half is calm indigo and violet nebula, left open for the menu.
- `audio/music/title.mp3` (Google Lyria 3 Pro, 2 min, Dreamy / Electronic / Slow-Med / Cinematic, instrumental): Main menu theme for a cozy watercolor space idle game about a little robot relighting the stars. Gentle, wondrous and hopeful: celesta and music box, soft warm synth pads, harp arpeggios, glockenspiel sparkles, a slow warm melody. Loops smoothly.
- `audio/music/chapter.mp3` (Google Lyria 3 Pro, 1 min, Funny / Funk / Med-Fast, instrumental): Funny, quirky, bouncy celebration tune for unlocking a story chapter: pizzicato strings, boingy synth bass, kazoo-like lead, xylophone and toy piano, handclaps, slide whistle. The game plays its first 12 seconds.

Menu icons (1:1, `planet.jpg` as the style reference), in `ui/`, same opening and
ending as the generator icons:
- `story.jpg`: an old open storybook with glowing golden pages and a few stars floating up from it.
- `help.jpg`: a small brass compass with a glowing golden star as its needle.
- `home.jpg`: a tiny cozy round house with a warm glowing window, sitting on a little floating rock.
- `dark_matter.jpg`: a swirling deep violet and indigo orb of dark matter with a thin glowing purple ring around it.
- `shard.jpg`: a single glowing pale blue and gold star-shaped crystal shard, faceted, with a soft glow.

Star Capsule and robot friends (1:1, `asteroid_miner.jpg` and `planet.jpg` as references).
`capsule.jpg` uses the icon opening; portraits in `companions/` start "Soft watercolor
storybook character portrait, single character centered, plain pure black background,
no text:" and end "...same cute style as the robot in the reference. Same painterly
watercolor paper texture as the references."
- `capsule.jpg`: a round glass and brass space capsule, like a little egg-shaped time capsule with riveted copper bands, glowing soft golden light leaking from a seam around its middle, a few sparkles.
- `bolt.jpg`: a tiny cheerful round copper robot with one big drill arm and a small headlamp, waving.
- `dot.jpg`: a tiny floating spherical silver robot with a satellite dish antenna and two small solar-panel wings, curious big round eye.
- `frost.jpg`: a small icy blue robot with a frosted glass dome head and a little scarf, riding a tiny comet with a sparkling ice tail.
- `ember.jpg`: a sturdy small blacksmith robot made of dark iron with glowing orange furnace belly and a tiny hammer, warm sparks around it.
- `echo.jpg`: an ancient gentle robot from an older universe, weathered teal and bronze with moss and tiny stars on its shoulders, a long antenna with a softly pulsing light, wise kind eyes, faint ghostly violet glow.
- `nova.jpg`: a tiny magical robot whose head is a small bright newborn star, white and gold body with flowing light ribbons, radiant golden glow and sparkles all around.
- `pebble.jpg` and `wisp.jpg` used FLUX_3_KLEIN with `bolt.jpg` and `dot.jpg` as references, same opening and ending:
  - `pebble.jpg`: a small sturdy robot shaped like a turtle, its shell a dome of dark solar panels, a sleepy happy face.
  - `wisp.jpg`: a small round brass robot with a glass backpack that sips a swirl of colorful nebula gas through a curly straw, playful eyes.

## Sheets

Several paintings in one picture, on black; `scripts/import_ai_art.py` knows where each one is.

- `sheets/friends.jpg` (FLUX_3_KLEIN, 16:9, 1K; `bolt.jpg`, `dot.jpg`, `asteroid_miner.jpg` as references): Soft watercolor storybook character sheet on plain pure black, no text, eight separate characters in two rows of four with wide gaps: a toaster robot with two slices of toast, a brass alarm clock robot, a robot with a goldfish bowl head, a tiny round black hole with an orange ring, a rubber duck in a captain's hat, a ginger cat in an astronaut helmet, a blue space whale, a purple flying saucer with a green alien. Same ink outlines, style and paper texture as the references.
- `sheets/outfits.jpg` (GPT Image 2.6 through vidIQ, 16:9; `sheets/friends.jpg` as the reference): Soft watercolor storybook prop sheet on plain pure black, no text or characters, twelve separate props seen from the front in three rows of four: red clown nose, googly eyes, pink striped party hat, handlebar moustache; red bow tie, tortoiseshell sunglasses, propeller cap, white beard; monocle on a chain, purple wizard hat, tilted golden planetary ring, gold crown. Same style as the reference.

## Dance party songs

Lyrics and style prompts are in `data/songs.json`. Sung by ACE-Step 1.5 (turbo model, MIT licence) with
`scripts/make_songs.py`, which runs on your own computer and costs nothing.
