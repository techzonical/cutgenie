# Timeline work of 10 December 2026

All code changes made on this day for the timeline: linked sound, trims, magnetic (Final Cut) and non-magnetic (Premiere) behaviour, track headers, glide animation, ⌘B / blade, trim to playhead, tool strip. The owner approved the result as "perfect".

- `timeline-changes.patch`: the full code diff from 211ac5d to 1bbedce (Sources and tests).
- Behaviour description: [TIMELINE-BEHAVIOUR.md](../../TIMELINE-BEHAVIOUR.md).
- Git tag of the approved state: `timeline-locked-26.2-final`.

To see one change: `git show <commit>`. To compare the current code with the approved state: `git diff timeline-locked-26.2-final -- Sources`.

## Commits, oldest first

- `c67f336` Trimming a V1 clip trims its linked sound recording the same way
- `3c4beeb` Linked sound follows its V1 picture for every edit (trim, roll, slip, slide) and while dragging
- `35dae54` Blade cuts linked sound again when its edges don't line up with the picture
- `5b64492` Trim tool ripple-trims on a cut when magnetic is on; ⇧ rolls
- `4d42094` Magnetic start trim ripples everything after the trim point, V2+ clips above the clip included
- `f469368` Dragging a linked sound's edge no longer sticks to its picture; the V1 picture follows on screen
- `9e362c1` Track lines resize one track each; header double-click and Size menu; magnetic V1 drag shows the reorder live
- `e9205f7` Magnetic timeline keeps V1 gap-free; track resize lines easier to grab on slim tracks
- `1933112` Changelog: magnetic shortcut is P
- `b2b7629` Magnetic on carries connected items with V1 clips (Final Cut); off overwrites on drop (Premiere)
- `e561ed5` Magnetic: a V1 clip dragged with its sound snaps back alone, without pulling V2/V3 and other sound left
- `b0ec92e` Magnetic off: a V1 clip dragged with its sound overwrites instead of jumping back; dragged clip drawn on top
- `15e3cec` No flash after dropping a group: dragged items stay where dropped until the edit lands
- `7a30291` Timeline glide: clips slide and resize smoothly into place after edits and while making room in a magnetic drag
- `392a0d1` Tool strip hover tips show again; document the locked timeline behaviour
- `3a80cb6` Tool strip: drop cut-at-playhead and leave-gap buttons; trim to playhead works without a selection
- `519fe3e` Trim start to playhead parks the playhead on the clip's new start
- `2d39f05` Trim start to playhead glides like Final Cut: kept part slides left from the playhead, playhead rides along
- `e2a3976` Cuts (⌘B, blade) stay still: no glide on the left half of a split
- `f42806b` Cut stays still even when the new piece reuses a deleted clip's name; export badge shows just Exported
- `1bbedce` Timeline document: trim start glide and still cuts
