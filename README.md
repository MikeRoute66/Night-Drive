# Pine Junction

A small Godot 4.5.1 driving sandbox. Explore the mechanic shop on foot, then take the coupe around an open-ended road through the pines at night. Asphalt, concrete, siding, bark, and ground use tiled procedural textures.

## Play

Open `project.godot` in Godot 4.5.1 and press F6 with `main.tscn` open, or press F5 from anywhere in the editor. The web build uses a desktop browser with WebGL 2, a keyboard, and a mouse. Click the scene to capture the mouse.

| Control | On foot | In the coupe |
| --- | --- | --- |
| WASD or arrow keys | Walk | Accelerate, reverse, and steer |
| Mouse | Look | |
| Shift | Run | |
| E | Interact, sleep, or enter a vehicle | Exit at low speed |
| F | Toggle flashlight | |
| 1 | Draw or holster pistol | |
| Left click | Fire when the pistol is drawn or advance a conversation | |
| B | | Brake |
| H | | Toggle headlights |
| R | | Reset the coupe to the shop |
| Esc | Release the mouse | Release the mouse |

Driving uses a cockpit camera. The road extends in both directions with stretches of straight pavement between bends. Forest chunks load around you and are discarded out of range. Returning to a discarded chunk generates fresh tree placements. The view always uses the pixel effect. It scans each full row from left to right and turns pixels black when they are dimmer than an earlier foreground pixel in the row. Sky pixels stay visible and never affect the sort.

Open the shop's person door to meet the supervisor. Click through the briefing. After the last click, the supervisor remains until you look fully away. The coupe is parked in the garage. Use the inside button to open the garage door.

Speak to travelers at the checkpoint and then press E near the traveler again to inspect their records. A current D12 permit must match the vehicle plate. The cargo must match the manifest and consist of food, clothing, or hand tools. The paperwork lists only the declared cargo. Check the actual items in the open rear compartment before making a final ruling. The barrier only opens for cleared vehicles.

Each night brings ten travelers. Cars start arriving automatically and queue behind the checkpoint. A hostile driver who spends five seconds waiting can leave their car and hunt you at 1.5 times your sprint speed. A correct ruling pays 20 credits. If a driver attacks, shoot them, then enter their vehicle and park it completely off the road. Each impound adds 100 credits to the night's pay. After the tenth traveler is resolved, use the bed in the quarters to collect your pay and start the next night.

## GitHub Pages

Use this folder as the repository root, push it to the repository's `main` branch, and select **GitHub Actions** under **Settings → Pages → Build and deployment → Source**. Run **Deploy Pine Junction** from the Actions tab if the first push happened before enabling Pages. The workflow exports and deploys the game on subsequent pushes to `main`.

To preview a local web export, install the Godot 4.5.1 export templates, create a `docs` folder and export the **Web** preset to `docs/index.html`. Serve that directory over HTTP, for example with `py -m http.server 8000 --directory docs` on Windows, and open http://localhost:8000. The browser export uses Godot's single-threaded Web template, which works on GitHub Pages without cross-origin isolation headers.
