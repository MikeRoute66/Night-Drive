# Pine Junction

A small Godot 4.5.1 driving sandbox. Explore the mechanic shop on foot, then take the coupe around a paved loop through the pines. Asphalt, concrete, siding, bark, and ground use tiled procedural textures.

## Play

Open `project.godot` in Godot 4.5.1 and press F6 with `main.tscn` open, or press F5 from anywhere in the editor. The web build uses a desktop browser with WebGL 2, a keyboard, and a mouse. Click the scene to capture the mouse.

| Control | On foot | In the coupe |
| --- | --- | --- |
| WASD or arrow keys | Walk | Accelerate, reverse, and steer |
| Mouse | Look | |
| Shift | Run | |
| E | Enter near the coupe | Exit at low speed |
| B | | Brake |
| Space | Toggle Stalin-sort pixels | Toggle Stalin-sort pixels |
| R | | Reset the coupe to the shop |
| Esc | Release the mouse | Release the mouse |

Driving uses a cockpit camera. The pixel effect follows a clockwise square spiral from the center of the view. Pixels turn black when they fall below the running brightness maximum. The filter tolerates larger brightness drops near the center to keep the area in front of the player visible.

## GitHub Pages

Use this folder as the repository root, push it to the repository's `main` branch, and select **GitHub Actions** under **Settings → Pages → Build and deployment → Source**. Run **Deploy Pine Junction** from the Actions tab if the first push happened before enabling Pages. The workflow exports and deploys the game on subsequent pushes to `main`.

To preview a local web export, install the Godot 4.5.1 export templates, create a `docs` folder and export the **Web** preset to `docs/index.html`. Serve that directory over HTTP, for example with `py -m http.server 8000 --directory docs` on Windows, and open http://localhost:8000. The browser export uses Godot's single-threaded Web template, which works on GitHub Pages without cross-origin isolation headers.
