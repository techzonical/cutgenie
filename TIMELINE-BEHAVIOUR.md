# Timeline behaviour (locked)

The owner approved this timeline behaviour on 10 December 2026 as "the perfect behaviour". It is tagged in git as
`timeline-locked-26.2-final` (earlier lock points `timeline-locked-26.2-glide` and `timeline-locked-26.2` is the same without the glide). If a later change breaks any of it, compare with that tag or restore from it, and ask the owner
before changing it on purpose.

## Two modes

The magnet button in the tool strip (shortcut ⌥P) switches between them.

### Magnetic on: works like Final Cut Pro

- **V1 has no gaps.** Every edit that would leave a gap closes it, whether a delete, move, trim or drop, and
  everything after it moves up together. `Editor.closeGaps`, run in `mutate`.
- **A dragged clip that snaps back moves alone.** A V1 clip dragged with its sound and dropped back into the same slot
  snaps into place with only its own sound and attached graphics. Nothing else on the timeline moves.
- **Moving a V1 clip reorders it.** The clip drops before the first clip whose middle is past the drop point. While
  you drag, the other V1 clips glide aside live. `drag_edit` move (magnetic), `Editor.magneticShuffle`.
- **Connected items ride along.** These stay attached to the V1 clip under their start and move with it:
  - V2 and higher clips
  - extra sound on A2 and higher
  - loose graphics, titles and markers

  `Editor.carryConnected`. Locked tracks stay put.
- **Ripple trims.** Trimming the start or end of a V1 clip moves everything after the trim point, including V2+ clips
  above the clip.
- **Trim tool (T) on a cut.** It ripple-trims the edge you grab. Holding ⇧ rolls the cut instead.

### Magnetic off: works like Premiere Pro

- **Moves land exactly where dropped.** A moved V1 clip, with or without its sound selected, goes exactly where you
  drop it and overwrites whatever is underneath. A clip it covers is cut back, split or removed, and so is that
  clip's linked sound. `drag_edit` move (non-magnetic), and `move_items` for one V1 clip with its own sound.
- **Gaps stay** where you leave them.
- **Trim tool (T) on a cut** rolls the cut.

## Linked sound (both modes)

A sound recording linked to a V1 clip (`audioClips[].link`) stays in sync with its picture through every edit:
- trim (select tool or trim tool), roll, slip and slide
- blade
- move and reorder

The rule lives in `Editor.followPicture`, applied by `reconcileLinks`:
- An edge of the sound that lined up with the picture's edge keeps lining up.
- An edge that didn't line up keeps its place against the picture's media.

Dragging the sound's edge or body does the same edit to the picture, live on screen. The sound never snaps to its own
picture's edges.

## Track headers

- **Resizing.** Each line between tracks resizes one track only:
  - Video tracks resize from their top line and grow upward.
  - Audio tracks resize from their bottom line and grow downward.

  The grab area is 10 pt and straddles the line. The track that will change is outlined while the pointer is on its
  line.
- **Double-click a header** to switch between small and large.
- **Right-click a header, then Size** for small, medium or large, to set all video (or all audio) tracks to this size,
  or to reset the size.
- **V1 can be moved** by dragging its header, like the other tracks.

## Smoothness (drawing only, editing unaffected)

- **Glide.** After an edit, clips slide and resize into their new place in 0.22 s with an ease-out:
  - delete
  - ripple trim
  - roll
  - gap closing
  - undo
- **Live glide while dragging.** Clips making room in a magnetic drag glide into their slots.
- **Mid-glide edits.** Each clip animates on its own, from where it is drawn, so an edit during a glide carries on
  smoothly.
- **What follows the pointer exactly:** the dragged clip, its linked sound and trim edges. `Glide` in
  `EditorWindow.swift`.
- **Trim start to playhead (⌥[ or the button), magnetic on.** The part left of the playhead goes. The kept part and its
  sound slide left from the playhead, and the playhead rides along to the clip's new start, which is the frame you
  trimmed to. Trim end leaves the playhead on the cut.
- **Cuts stay still.** ⌘B, the blade tool and ⇧B never glide: a split is recognised (left half shorter, new piece
  starting at its end), and items that are gone are forgotten so a reused clip name can't glide in. `Glide.prepare`.
- **No flash on drop.** Dropped items stay drawn where they were dropped until the edit has landed (`commit`,
  `groupDtRaw` / `groupBase`). The dragged clip is drawn above the clips it passes.

## Tests

`python3 tests/smoke.py` covers parts of this behaviour:

| Check | What it covers |
| --- | --- |
| `linktrim` | Linked sound through trim, roll, slip and blade, plus V2 clips rippling with a start trim |
| `modes` | Magnetic carries V2 clips; non-magnetic moves overwrite |
| `v1move` | Moving V1 by its header |
| `linkmove` | Linked sound when moving between tracks |

Run them after any timeline change. All of them must pass.
