# Transport guide

## Choose a flatcar

| Wagon | Length before couplers | Cargo |
| --- | --- | --- |
| `acesaircraft` | 20.58 tiles | One aircraft and up to two uncoupled Core ammunition carts |
| `acesaircraftonly` | 13.97 tiles | One aircraft |

In multiplayer, use Railroader's train command `/rrcar add 1 acesaircraft` or `/rrcar add 1 acesaircraftonly` from the locomotive with the appropriate permission. In solo, use `RR.Cars.attach("acesaircraft")` or `RR.Cars.attach("acesaircraftonly")` from Railroader's debug console.

## Load and secure

1. Stop the consist. Park the aircraft beside the flatcar on the same level, stop the engine and exit. Leave all seats empty.
2. Right-click the deck or nearby ground, or hold **V** beside the wagon. Open **Aircraft flatcar**, then **Load nearby aircraft**. Select the aircraft if several are in reach.
3. To load a Core ammunition cart, park it uncoupled beside the standard flatcar and use the matching rear corner submenu.
4. In Railroaded's sandbox settings, turn on **Visual cargo tie-downs** to apply restraints automatically. Use the cargo menu to release or secure them. These are visual actions and require no inventory item.

The nose can face either end of the wagon. The chosen orientation follows the wagon, independently of the train's direction of travel.

## Unload

Stop the train and stand on the wagon's level. Use the **Aircraft flatcar** ground menu or hold **V** near the wagon. Choose the left side, right side or rear. Leave a continuous, clear floor at that level with room for the full airframe. A blocked placement leaves cargo on the wagon. The matching rear corner submenu unloads an ammunition cart.

## Supported aircraft

| Available on both flatcars | Standard flatcar only |
| --- | --- |
| F-16 Falcon, Rafale B, Cessna 172, PA-18 Super Cub, Midwest Hornet, MiG-29, UH-1B Huey, Kafeena UH-1, MH-92 Nightfang, AH-1 SuperCobra | Chinook, Black Hawk |
| AirBuzz Sparrow, Scrap Minicopter, Little Bird, Gyrocopter, Homemade Gyro, FTZ Hummingbird, Orca and Hellcat in all supported liveries | LV93 Business Jet |

The F-16 starts packed on the standard flatcar and assembled on the short flatcar. Use the aircraft submenu under **V** or the deck context menu to change its transport configuration. This changes the appearance of a loaded aircraft. Unloading restores the original fitted parts. The Rafale carries detached surfaces on the standard flatcar and travels assembled on the short flatcar.

The standard flatcar can also carry a complete static F-16 display from Real USA. Use the same load menu beside the display. Leave room for the footprint and its upper tiles when unloading. It returns as a display in its original orientation.

The MiG-29 is shown on wheel supports on the standard flatcar and as crated cargo on the short flatcar. Helicopter and gyro blades use the stowed positions of their individual transport profiles. Lower retractable landing gear and stop the rotors before loading. Empty any sling or deck payload, clear floor cargo from the Chinook and close its ramp. Use Core 0.0.232 or newer for the latest restoration of liquids, cargo in seats and mounted items.
