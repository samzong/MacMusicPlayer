# Search and play a local song

Run `make build` from the repository root on macOS. Use a test account with an empty library or a separate copy with a unique bundle ID. Keep the picker in front during the run.

1. Prepare 5,000 playable files named `Band BB - Song NNNN.m4a`. Use numbers 0000 through 4999. Set BB to the two-digit remainder of NNNN divided by 26.
2. Open `build/MacMusicPlayer.app` with that folder as the current library. Start with no saved track.
3. Time startup from launch until all 5,000 rows exist and the first seven show both title and artist.
4. Type `4980` one digit at a time. Press Return. The picker closes and Song 4980 plays.
5. Reopen the same app. Make sure that the picker shows Song 4980 and the Pause button.
6. Type `498`. Make sure that the picker lists 15 results and selects Song 0498.
7. Click Next, Pause, then Play. Make sure that Song 4981 plays and Song 0498 stays selected.
8. Press Down, then Pause. Make sure that Song 1498 stays selected.
9. Clear the search. Search for `14 - sOnG 4980`. Only Song 4980 matches. Append `z` for no results, then delete it to restore the match.
10. Quit the test instance. Remove only the test files and the temporary app copy.

On December 19, 2026, the macOS Accessibility API confirmed these states on the release build with the picker changes. The baseline was `1cf5bc8`. Accessibility button timings include AppKit's press animation. The run used silent audio and did not measure sound output.
