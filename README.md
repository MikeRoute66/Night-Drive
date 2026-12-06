# Pine Junction

A small Godot 4.5.1 driving sandbox. Explore the mechanic shop on foot, then take the coupe around an open-ended road through the pines at night. Asphalt, concrete, siding, bark, and ground use tiled procedural textures.

## Play

Open `project.godot` in Godot 4.5.1 and press F6 with `main.tscn` open, or press F5 from anywhere in the editor. The web build uses a desktop browser with WebGL 2, a keyboard, and a mouse. Click the scene to capture the mouse.

| Control | On foot | In the coupe |
| --- | --- | --- |
| WASD or arrow keys | Walk | Accelerate, reverse, and steer |
| Mouse | Look | |
| Shift | Run | |
| E | Interact with doors or the pump, or enter the coupe | Exit at low speed |
| B | | Brake |
| H | | Toggle headlights |
| Space | Toggle Stalin-sort pixels | Toggle Stalin-sort pixels |
| R | | Reset the coupe to the shop |
| Esc | Release the mouse | Release the mouse |

Driving uses a cockpit camera. The road extends in both directions with stretches of straight pavement between bends. Forest chunks load around you and are discarded out of range. Returning to a discarded chunk generates fresh tree placements. The pixel effect scans each full row from left to right and turns pixels black when they are dimmer than an earlier foreground pixel in the row. Sky pixels stay visible and never affect the sort.

Open the shop's person door to meet the manager. Click to advance each conversation page and click again at the end to resume walking. Use the button just inside the shop to raise or lower the garage door. Sedans and pickups pass through in both directions, and customers occasionally pull up to the fuel pump. Talk to a customer to hear their order. Press E at the pump to pick up the nozzle, then press E while looking at the car's fuel port to insert it. The meter stops at the amount requested. Remove the nozzle and return it to the pump so the customer can leave.

## GitHub Pages

Use this folder as the repository root, push it to the repository's `main` branch, and select **GitHub Actions** under **Settings → Pages → Build and deployment → Source**. Run **Deploy Pine Junction** from the Actions tab if the first push happened before enabling Pages. The workflow exports and deploys the game on subsequent pushes to `main`.

To preview a local web export, install the Godot 4.5.1 export templates, create a `docs` folder and export the **Web** preset to `docs/index.html`. Serve that directory over HTTP, for example with `py -m http.server 8000 --directory docs` on Windows, and open http://localhost:8000. The browser export uses Godot's single-threaded Web template, which works on GitHub Pages without cross-origin isolation headers.
