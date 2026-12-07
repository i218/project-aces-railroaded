# AceProject - Railroaded

[Player wiki](https://github.com/i218/Aces_Project_Railroaded/wiki) · [Wiki source](docs/wiki/Home.md) · [Contributors](CONTRIBUTORS.md)

Enable AceProject - Railroaded alongside Railroader and Project Aces Core. Use Core 0.0.232 or newer for the latest seat cargo, liquids and mounted item restoration. Enable Railroaded on the server and its clients. Transport works without Zombie Buddy. If Core's Java support is active on the authority, new cargo uses the full stock vehicle snapshot and unloading waits for the saved vehicle receipt.

From 0.0.16, the mod ID is `AceProjectRailroaded`. For an existing solo save, select AceProject - Railroaded again in that save's mod list. On a server, replace `AcesRailCargo` with `AceProjectRailroaded` in `Mods=` and keep Workshop item `3847314390`. Stored aircraft and carts use the same world data.

Cargo loaded under Railroaded 0.0.13 or earlier still uses its original file format. Enable Zombie Buddy and approve Railroaded's Java module on the server or in solo to unload those aircraft and carts. The next load uses the current format.

An interrupted unload keeps its receipt locked when the server cannot prove whether the vehicle was created. On a normal failed restore the candidate is removed before the same receipt can be retried. Backups should include the world save and the cache's `Lua/AcesRailCargoPlacements` folder.

Each aircraft pack is optional. The transport guide lists the current profiles and flatcar restrictions. The Rafale rides with its wings, canards and fin stowed on the standard flatcar and fitted on the short flatcar. The MiG-29 rides on an extended wheel support on the standard flatcar and appears as crated cargo on the short one. Third-party aircraft and helicopters use the installed pack's models. When those assets are unavailable to a client, its wagon displays a crate. See the [complete aircraft list](docs/wiki/Transport.md#supported-aircraft).

On Railroader 3.2.0, use `/rrcar add 1 acesaircraft` from the locomotive on a multiplayer server with the permissions for that Railroader command. In solo, Railroader's debug console accepts `RR.Cars.attach("acesaircraft")` while driving a stopped locomotive. Use `acesaircraftonly` for the shorter aircraft-only wagon. The existing `acesf16` and `acesf16only` aliases also work.

Park a supported aircraft near the wagon, shut down the engine and step out. Open Aircraft flatcar by right-clicking the deck or nearby ground, or hold V beside the wagon. A submenu lists the aircraft in reach. In multiplayer, the server supplies the current cargo status. If the menu is waiting for a reply, reopen it once the reply arrives. If an aircraft pack is disabled while its aircraft is stored, enable it again before unloading.

Press V near a loaded flatcar or use its ground context menu to unload to the left, right or behind it. The consist must be stopped and you must be on its level. Park the aircraft in either orientation before loading. It faces the same way relative to the wagon when unloaded. Leave room for the wings, nose and tail. A continuous floor at the same level must support the aircraft, including on custom elevated or basement tracks. A failed placement leaves the aircraft in the cargo manifest. The static F-16 on the deck stands on its landing gear on a transport pallet.

The standard F-16 flatcar is 20.58 tiles long before couplers. The F-16 wing assemblies stack on a low dolly under the nose, and the detached fin and stabilizers sit in a cradle under the tail in either loading direction. With visual tie-downs enabled, the assemblies are removed when the load is automatically secured. With tie-downs disabled, they are removed when the aircraft is placed on the deck. Releasing a cable leaves the assemblies stowed. Unloading restores the complete aircraft. The 13.97-tile aircraft-only flatcar carries the F-16 with its wings and tail assemblies fitted. On both cars the cockpit is covered in canvas.

The two aft-corner submenus each accept one uncoupled Core ammunition cart. Park the cart beside the stopped wagon and load it from the matching submenu. Unload it from the same submenu. Its stored cargo travels with the cart. Aft and left/right are fixed to the deck, regardless of aircraft orientation, locomotive position or direction of travel.

Lashing eyes are always visible. On both wagons the aircraft cables pass over the fuselage. Wheel chocks sit in front of and behind each tyre when loaded and are stowed in a tray at the front-left corner when empty. Enable [Visual cargo tie-downs] in the AceProject - Railroaded sandbox page to show cables automatically on loaded cargo. Secure or release the cables for each slot from the flatcar menu. This uses no inventory items and only affects appearance.

Back up the save as a whole. Current cargo manifests are stored in world ModData. Older manifests are in the AcesRailCargo subdirectory of the save. Keep a loaded wagon in the consist or a standing cut until its aircraft has been unloaded.

## Source and installation

For a local Workshop draft, use the folder name `AceProject - Railroaded`. The in-game Workshop uploader displays that folder name and requires its `preview.png` to be exactly 256 × 256 pixels.

Copy `Contents/mods/AceProjectRailroaded` to your Project Zomboid `mods` directory to install it locally. The Java source and model build script are in `src` and `tools`. The runtime folder contains the built Java module and game assets.

Rebuild the Java module with a JDK supported by Build 42 and the installed game's `projectzomboid.jar` and `ZombieBuddy.jar`:

```powershell
./tools/Build-Java.ps1 -GameDirectory '<Project Zomboid directory>'
```

The Blender builder reads cart meshes from a sibling `ZomboidAcesCore` checkout and wheel-reference meshes from a sibling `ZomboidAcesCore-F16cm-B40` checkout. The `--cart-models` and `--aircraft-models` options override those input directories. Both wagons read the F-16 transport assembly and its textures from `../artwork/F16-Transport/F16-Transport.blend`, with `--transport-asset` as an override. Both wagons also read `../artwork/Rafale-Transport/Rafale-Transport.blend`, with `--rafale-transport-asset` as an override. With the inputs available, run the script once per wagon body:

```text
blender -b --python tools/build-rail-flatcar.py -- Contents/mods/AceProjectRailroaded/42/media
blender -b --python tools/build-rail-flatcar.py -- --aircraft-only Contents/mods/AceProjectRailroaded/42/media
```

To rebuild cargo attachments, pass the Highway source checkout to `tools/build-transport-visuals.py`. To rebuild the packed Rafale, open the transport assembly in background Blender and run `tools/build-packed-rafale.py` with the Highway checkout and Railroaded's `42/media` folder as arguments after `--`. These build inputs come from [AceProject - Highway](https://github.com/i218/AceProject-Highway).

To rebuild the alternate F-16 configurations, open `F16-Transport.blend` in background Blender and run `tools/build-f16-options.py` with the same two arguments.

## Permissions

You may download, install and play Railroaded. Ask the Project Aces authors
before redistributing it, including it in a modpack, or publishing a patch or
modified version using original Project Aces materials. Third-party assets
retain their own licenses. See [permissions and credits](Contents/mods/AceProjectRailroaded/common/info.license)
for the full terms and where to ask.

## GitHub releases

Each push to `main` is checked before a release is published. Download the ZIP
without `-sources` to install Railroaded. The release also includes a separate
source ZIP, SHA-256 checksums and a per-file manifest.
