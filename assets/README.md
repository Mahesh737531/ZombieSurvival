# assets/ — where real art goes

This folder is empty on purpose. **The project ships no realistic models, PBR texture sets or
HDRIs** — everything in `scenes/Street.tscn` is built from primitives and the generated
textures in `textures/`, so the download stays small and nothing needs a licence.

Drop your own assets here and Godot imports them automatically:

```
assets/
  models/        *.glb / *.gltf (buildings, props, characters)
  textures/      albedo / normal / roughness / metallic maps (PNG, JPG, EXR)
  hdr/           *.hdr / *.exr sky panoramas
```

## Where to get CC0 art

- **Poly Haven** (polyhaven.com) — HDRIs, PBR texture sets, some models. All CC0.
- **Kenney** (kenney.nl) — low-poly and semi-realistic kits, CC0.
- **Quaternius** (quaternius.com) — CC0 low-poly packs.
- **ambientCG** (ambientcg.com) — PBR textures, CC0.

## After dropping files in

1. **Textures**: select them in the FileSystem dock → Import dock → *Compress Mode =
   VRAM Compressed*, *Mipmaps = On*, then **Reimport**. (The textures in `textures/` already
   use these settings.)
2. **Meshes**: Import dock → *Generate LODs* is on by default for `.glb`; keep it on.
   For lightmapping, add UV2 (`MeshInstance3D` → *Create UV2*) or use the LightmapGI's
   generated probes.
3. **HDRI**: create a `PanoramaSkyMaterial`, put your `.hdr` in *Panorama*, make a `Sky` with
   that material, and assign it to the `WorldEnvironment` in `Street.tscn` in place of the
   `ProceduralSkyMaterial`.
4. Swap a box building for an imported one: replace the `_box(...)` call for that building in
   `scripts/street.gd` with an instantiated scene, or delete the node and place the model in
   the editor.
