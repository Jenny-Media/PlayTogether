"""Screen native, centered visionOS board round trips for flashes and lost details.

Pass continuous landscape excerpts including both mode changes but no app
launch or termination. A finding is a reason to inspect the source frames.
No simulator, reference images or system settings are modified.
"""
import argparse
import subprocess
from pathlib import Path

SAMPLES = 64 * 64
# In native captures a missing board print measured 15–54 and an
# unintended single-frame return to flat chess pieces measured 9.6.
REVIEW = 7.0
OPENING_DETAIL = 6.0
# Six-player Star fixture. The two missing-symbol frames retained 176–179
# light pixels. The dimmest intact frame across eight clips had 750.
STAR_INK = 400
# A return with missing Junqi tile backs measured 50, compared to 622
# on its adjacent frames and at least 250 on twelve other returns.
JUNQI_INK = 150
# A partially see-through field can keep its printed stars. In the same
# crop these entry frames had at most 6,700 dark samples vs over 12,000.
JUNQI_BODIES = 9000


def excursion(previous, current, following):
    """A bright or dark excursion whose neighbours agree, in grayscale levels."""
    difference = sum(abs(a-c) for a, c in zip(previous, following, strict=True))
    spike = sum(max(0, min(abs(b-a), abs(b-c)) - abs(a-c))
                for a, b, c in zip(previous, current, following, strict=True))
    # A genuine tilt can move a high-contrast tile across the sample in
    # a single frame. Only flag reversals stronger than the motion between
    # the neighbouring frames, not a continuing change in perspective.
    return spike / len(current) if spike > difference else 0.0


def inspect(frames):
    previous = current = None
    worst = (0.0, 0)
    count = 0
    for count, following in enumerate(frames, start=1):
        if len(following) != SAMPLES:
            raise ValueError("Incomplete frame")
        if previous is not None:
            value = excursion(previous, current, following)
            if value > worst[0]:
                worst = (value, count - 2)  # middle frame, zero-based
        previous, current = current, following
    if count < 3:
        raise ValueError("Need at least three frames")
    return count, *worst


def rank_detail(frame):
    """Average horizontal edge strength inside the two opening black ranks.

    On the centered 16:9 YashiFlowTests chess fixture each square spans
    32 samples. Skip grid lines, shadows and the outer edges of each cell.
    A slab with only shadows can pass the whole-board flash detector.
    """
    total = samples = 0
    for row in range(6, 64, 2):
        if not 6 <= row % 32 < 26:
            continue
        for column in range(7, 256, 32):
            start = row * 256 + column
            strip = frame[start:start+18]
            total += sum(abs(a-b) for a, b in zip(strip, strip[1:]))
            samples += len(strip) - 1
    return total / samples


def inspect_symbols(frames):
    """Count light pixels in all three channels so the yellow wood doesn't qualify.

    An absolute test also catches two consecutive frames with no symbols.
    A temporal spike detector alone misses that case.
    """
    lowest = (float("inf"), 0)
    flagged = []
    for index, frame in enumerate(frames):
        if len(frame) != 250 * 115 * 3:
            raise ValueError("Incomplete Star frame")
        channels = zip(frame[::3], frame[1::3], frame[2::3], strict=True)
        pixels = sum(1 for r, g, b in channels if b >= 174 and g >= 174 and r >= 174)
        lowest = min(lowest, (pixels, index))
        if pixels < STAR_INK:
            flagged.append(index)
    if lowest[0] == float("inf"):
        raise ValueError("No frames in Star clip")
    return (*lowest, flagged)


def inspect_backs(frames):
    """Count bright strokes bounded by the dark tile on both sides.

    Check body coverage throughout the trip. The star sample is calibrated
    for the return half of the centered, face-down Junqi round trip.
    The broad unprinted wood between the pieces is bright too.
    """
    scores, bodies = [], []
    for frame in frames:
        if len(frame) != 160 * 200:
            raise ValueError("Incomplete Junqi frame")
        bodies.append(sum(b < 100 for b in frame))
        scores.append(sum(1 for j, b in enumerate(frame)
                          if b > 183 and 5 <= j % 160 < 155
                          and frame[j-5] < 105 and frame[j+5] < 105))
    if not scores:
        raise ValueError("No frames in Junqi clip")
    scores_on_return = list(enumerate(scores))[len(scores) // 2:]
    low, index = min((v, i) for i, v in scores_on_return)
    faded = [i for i, v in enumerate(bodies) if v < JUNQI_BODIES]
    return low, index, [i for i, v in scores_on_return if v < JUNQI_INK], faded


def wood_pixels(rgb):
    channels = zip(rgb[::3], rgb[1::3], rgb[2::3], strict=True)
    return sum(r - b >= 63 and g - b > 22 and g >= 110 for r, g, b in channels)


def lost_front_edge(frame, reference):
    """Both sides of the front rail should stay dark while the board is flat.

    In the six centered tabletop fixtures the front edge falls between
    rows 48 and 60 of the 64-square crop. Sample both ends, away from
    the moving controls. One or two dropped frames can leave the whole
    playing surface intact, changing the overall brightness very little.
    """
    for row in range(48, 61):
        for x in (2, 56):
            start = row * 64 + x
            base = sum(reference[start:start + 6])
            # Missing depth exposed the room at both ends, at least 73
            # levels brighter than settled wood in the affected recordings.
            if base >= 85 * 6 or sum(frame[start:start + 6]) - base < 55 * 6:
                break
        else:
            return True
    return False


def inspect_stationary_switch(frames, *, round_trip):
    """A stationary switch should always resemble one of its two full poses.

    A blank board or floating labels can persist for several frames. The
    single-frame excursion check cannot distinguish that from a genuine cut.
    Use this take's own settled poses, never a new reference image.
    """
    frames = list(frames)
    if len(frames) < 3 or any(len(frame) != SAMPLES for frame in frames):
        raise ValueError("Need a complete stationary switch")

    def difference(a, b):
        return sum(abs(x - y) for x, y in zip(a, b, strict=True))

    window = frames[0]
    tabletop = frames[len(frames) // 2] if round_trip else frames[-1]
    span = difference(window, tabletop)
    if span < 10 * SAMPLES:
        raise ValueError("Expected distinct window and tabletop poses")
    if round_trip and difference(window, frames[-1]) * 2 >= span:
        raise ValueError("Expected window, tabletop at midpoint, then window")
    # There must be exactly one tabletop interval. A brief return to
    # the intact window would pass the per-frame similarity check alone.
    bad, tables, windows = [], [], []
    for i, frame in enumerate(frames):
        w, t = difference(window, frame), difference(tabletop, frame)
        if 2 * min(w, t) >= span:
            bad.append(i)
        elif t < w:
            tables.append(i)
            if lost_front_edge(frame, tabletop):
                bad.append(i)
        else:
            windows.append(i)
    bad.extend(i for i in windows if tables[0] < i < tables[-1])
    return sorted(bad)


def inspect_stationary(frames):
    """The center of the blocked Xiangqi lift must contain wood in both poses.

    A single cut changes the projection, but it must not drop the board.
    The reproduced missing mesh left just the live labels over the gray room.
    """
    scores = []
    for frame in frames:
        if len(frame) != SAMPLES * 3:
            raise ValueError("Incomplete Xiangqi frame")
        scores.append(wood_pixels(frame))
    if len(scores) < 3:
        raise ValueError("Need at least three Xiangqi frames")
    return min(scores), [i for i, score in enumerate(scores) if score < SAMPLES // 2]


def inspect_stationary_edge(frames):
    """Detect the change of pose from the playing surface, independently of the rim.

    In eight centered clips, light wood filled under 39% of this band in the
    window and over 85% on the tabletop. About 24% of the front band had a
    dark green channel on thin frames, versus over 71% with the rail present.
    """
    stride = 256 * 3
    first = None
    thin = []
    count = 0
    for count, frame in enumerate(frames, start=1):
        if len(frame) != stride * 90:
            raise ValueError("Incomplete Xiangqi edge frame")
        if first is None:
            if wood_pixels(frame[:25*stride]) < 256 * 25 * 0.60:
                continue
            first = count - 1
        green = frame[58*stride+1:80*stride:3]
        if sum(v < 100 for v in green) < len(green) * 0.50:
            thin.append(count - 1)
    if first is None or first == 0 or count - first < 2:
        raise ValueError("Expected a window followed by a stationary Xiangqi board")
    return first, thin


def check_stationary_edge(path):
    # At 1920×1080 the crop starts at (448, 730) and spans 1024×180.
    return scan(path, "crop=ih*128/135:ih/6:(iw-ow)/2:ih*73/108,scale=256:90,format=rgb24",
                256 * 90 * 3, inspect_stationary_edge)


def inspect_ranks(frames):
    lowest = (float("inf"), 0)
    for index, frame in enumerate(frames):
        if len(frame) != 256 * 256:
            raise ValueError("Incomplete chess frame")
        lowest = min(lowest, (rank_detail(frame), index))
    if lowest[0] == float("inf"):
        raise ValueError("No frames in chess clip")
    return lowest


def scan(path, region, size, inspect_frames):
    # Keep every input frame even when the simulator records at a variable rate.
    command = ["ffmpeg", "-nostdin", "-v", "error", "-xerror", "-i", str(path),
               "-map", "0:v:0", "-vf", region, "-fps_mode", "passthrough",
               "-enc_time_base", "demux", "-f", "rawvideo", "-"]
    with subprocess.Popen(command, stdout=subprocess.PIPE) as proc:
        result = inspect_frames(iter(lambda: proc.stdout.read(size), b""))
        if proc.wait() != 0:
            raise subprocess.CalledProcessError(proc.returncode, command)
    return result


def check_opening(path):
    # The centered window grid is 460 px wide at 1920 x 1080, y ≈ 353.
    return scan(path, "crop=ih*23/54:ih*23/54:(iw-ow)/2:ih*53/162,scale=256:256,format=gray",
                256 * 256, inspect_ranks)


def check_star(path):
    # x=710…1209, y=416…645 at 1920 x 1080. The band includes the four
    # side camps in both poses and stays clear of the glass controls.
    return scan(path, "crop=ih*25/54:ih*23/108:(iw-ow)/2:ih*52/135,scale=250:115,format=rgb24",
                250 * 115 * 3, inspect_symbols)


def check_junqi(path):
    return scan(path, "crop=ih*8/27:ih*10/27:(iw-ow)/2:ih*61/180,scale=160:200,format=gray",
                160 * 200, inspect_backs)


def check_clip(path):
    return scan(path, "crop=ih*29/54:ih*29/54:(iw-ow)/2:ih*5/18,scale=64:64,format=gray",
                SAMPLES, inspect)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("clips", type=Path, nargs="+")
    stationary = parser.add_mutually_exclusive_group()
    stationary.add_argument("--reduce-motion", action="store_true",
                            help="check both stationary cuts in each fixed-camera round trip")
    stationary.add_argument("--stationary-entry", action="store_true",
                            help="check the stationary fallback from window to tabletop, before returning")
    parser.add_argument("--chess-opening", type=Path,
                        help="also inspect the centered 16:9 chess opening from testAttachedStripChess")
    parser.add_argument("--star-opening", type=Path,
                        help="also inspect the six-player opening from testAttachedStripStar")
    parser.add_argument("--junqi-opening", type=Path,
                        help="also inspect tile backs returning to the window in testAttachedStripJunqi")
    parser.add_argument("--stationary-xiangqi", type=Path,
                        help="inspect the centered blocked lift in testBlockedXiangqiLiftPlacesOnePlayableBoard")
    args = parser.parse_args()
    flagged = False
    for clip in args.clips:
        count, peak, index = check_clip(clip)
        print(f"{clip.name}: {count} frames, peak {peak:.2f} at frame {index}")
        flagged |= peak >= REVIEW
        if args.reduce_motion or args.stationary_entry:
            missing = scan(clip, "crop=iw/2:ih*20/27,scale=64:64,format=gray",
                           SAMPLES, lambda frames: inspect_stationary_switch(frames, round_trip=args.reduce_motion))
            print(f"{clip.name} incomplete or out-of-order frames: {missing}")
            flagged |= bool(missing)
    if args.chess_opening:
        detail, index = check_opening(args.chess_opening)
        # Reproduced shadows-only frames scored 3.1–4.8. Real positions,
        # including a tilted view, measured at least 7.7 on this fixture.
        print(f"Chess opening: least detail {detail:.2f} at frame {index}")
        flagged |= detail < OPENING_DETAIL
    if args.star_opening:
        pixels, index, missing = check_star(args.star_opening)
        print(f"Star opening: least ink {pixels} at frame {index}, frames below {STAR_INK}: {missing}")
        flagged |= bool(missing)
    if args.junqi_opening:
        pixels, index, missing, faded = check_junqi(args.junqi_opening)
        print(f"Junqi return: least ink {pixels} at frame {index}, frames below {JUNQI_INK}: {missing}")
        print(f"Junqi bodies: frames below {JUNQI_BODIES}: {faded}")
        flagged |= bool(missing or faded)
    if args.stationary_xiangqi:
        wood, missing = scan(args.stationary_xiangqi, "crop=iw/6:ih/4,scale=64:64,format=rgb24",
                             SAMPLES * 3, inspect_stationary)
        print(f"Stationary Xiangqi: least wood {wood}/{SAMPLES}, frames missing board: {missing}")
        first, thin = check_stationary_edge(args.stationary_xiangqi)
        print(f"First detected tabletop frame: {first}, thin front edge: {thin}")
        flagged |= bool(missing or thin)
    if flagged:
        raise SystemExit("Inspect flagged frames for abrupt changes or missing artwork.")
