# Titan Panel [Call the Shots]

Raid markers, world markers and pings in a popout from your Titan Panel bar, for World of Warcraft: Forever. It
opens in combat too.

## Using it

Left-click the skull on your Titan bar to open the popout. It closes after you use a button, when you click the
skull again, or a second after the mouse leaves it.

The popout looks like the game's tooltips and has two rows: the eight raid marks and Clear, then the four pings.

- Left-click a mark to put it on your target, and again to take it off.
- Right-click a mark to place the world marker with the same symbol, then click the ground. Right-click it again to
  remove that world marker. A gold line under a mark shows its world marker is down.
- Clear: left-click takes your target's mark off, Shift-left-click takes every mark off, right-click removes every
  world marker.
- Left-click a ping (Attack, Warning, Assist, On My Way) to ping your target. Pings fade while you have no target.
- Right-click a ping to put it on the ground: the popout closes, the ping's name rides on your cursor, and your next
  click pings that spot. Right-click or Esc cancels.

Right-click always means "on the ground": world markers for the marks, ground pings for the pings. Hover any button
for what it does.

Right-click the skull for Titan's menu, with **Keep open after a click** for marking a whole pack in one go.

Use **Center on bar** in the same menu to put the skull in the middle of its Titan bar. Turn it off to
return to the side you chose in Titan. If Titan's **Center Text** is on, the other left-side plugins line
up on the left while the skull uses the center. With Titan Panel [Arranger], use its **Display in Centre**
option or move the skull into the center group while arranging. The popout opens centered on the skull in both setups.

A key binding opens and closes the popout too: Options, Keybindings, AddOns, Titan Panel [Call the Shots].

## In combat

The game does not let addons show marking or ping buttons during combat, and Titan's own buttons are not allowed to
do it. So the click on the skull lands on a secure layer laid over it, which opens the popout, and every button in
the popout runs the game's own marking and ping actions. Ground pings work the same way: the screen-wide layer that
waits for your click is secure too, and pings with the game's `/ping [@cursor]`, which looks past the interface to
the world under the mouse.

While a ground ping waits for your click, the mouse cannot turn the camera or click other buttons; the mouse wheel
still zooms.

That layer can only move out of combat. If Titan shifts the skull during a fight (a plugin beside it on the same
side grows or shrinks, like a clock or an FPS counter), the clickable spot stays where the skull was when the fight
began, until the fight ends. Centering the skull on its own or placing it at an end of its bar side avoids
movement caused by neighboring buttons.

## Notes

- In a group, marking needs leader or assistant, as it always does.
- Your target's current mark is not highlighted: the game keeps it hidden from addons.
- With Titan Panel [Arranger], arranging works as usual; the layer steps aside while you arrange.
- The first time it loads, the skull goes on the right side of your first Titan bar. After that it stays where you
  put it, and Titan's menus can hide or move it like any plugin.

## Requirements

World of Warcraft: Forever and Titan Panel (tested with 9.3.7). Titan Panel [Arranger] is optional.

## Tests

`tests/run.sh` runs the scenarios on forever_sim, the headless Forever client from cjber/forever-core, with the real
Titan Panel (fetched at test time) and, if it is next to this folder, Titan Panel [Arranger]. The sim does not load
the game's secure snippet code, so `tests/restricted.lua` stands in for it, following the game's own source.

See [releasing](docs/releasing.md) for the GitHub Actions workflow.

## License

MIT. See `LICENSE`.
