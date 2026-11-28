do -- dahood.lua
-- ============================================================================
--  Da Hood     the target ragebot
--
--  One cycle, run on every marked player: wait far from the map, come out for
--  one strike when the target can be hurt, stomp the body once it lies still,
--  leave, and wait for the respawn.
--
--  Every number in this file was measured on the live server (2026-10-10, place
--  version 3267, two accounts in one server, the shooter driven and the target
--  watched from its own screen). The comment beside each one says what was seen.
--  None is a guess; measure again before changing one.
--
--  What the server does with a shot ("ShootGun", handle, origin, hit position,
--  hit part, normal; a shotgun adds the server's time, a spread number and a
--  pellet number, one call a pellet):
--    * The origin has to be within 17 studs of where the server has the body
--      (17 taken, 20 refused), the body within the gun's Range of the hit with
--      nothing solid between, and the hit within 22 studs of the part (22
--      taken, 26 refused).
--    * The server has the body late. After a hop of more than about ten studs
--      nothing is taken from the new place for a while, and that while drifts:
--      0.10 to 0.15 s one hour, 0.13 to 0.23 s another. So it is not timed: one
--      shot is sent, and sent again, until the server answers (the ammo count
--      drops, about 0.03 s after it took one). A shot it refuses costs nothing.
--      A stay shorter than about 0.12 s is never seen at all.
--    * A shot that arrives inside its gun's own cooldown is not thrown away. It
--      is held and fired when the cooldown ends, and nothing is looked at
--      again: two Rifle shots sent together were taken 1.3 s apart with the
--      body 3,000 studs away for the second, and the second knocked a target
--      that had by then gone 4,400 studs off. So one answered shot is followed
--      by the held ones, and the stay ends there.
--    * A reload begun before a held shot fires cancels it. A different gun may
--      fire 0.14 s after another (48 of 48); inside a tenth of a second of
--      another gun's shot, held ones included, one of the two is lost.
--  What it does to a body:
--    * While there is armor a hit takes its whole value from the armor and
--      22.5% of it from health; with none, health takes it all. One
--      Double-Barrel shell at the head is five pellets of 46.2: it knocked
--      100 health and 130 armor in one.
--    * Knocked, the root is anchored where it stood and the rest of the body
--      is the server's: it falls (380 studs in 2.1 s) and its own client cannot
--      move it. So there is no hiding once knocked, and a stomp has to wait for
--      the body to land.
--  What is seen of another player is about a tenth of a second behind what the
--  server will take: a target that hops can be hit at the new place 0.10 to
--  0.125 s after, and is drawn there 0.21 s after.
--
--  This game gets its own tabs and, of Universal, the Visuals tab only (ESP):
--  aim, movement, flight, the void and the rest never start here.
-- ============================================================================
local B = (...) or B or (type(getgenv) == "function" and getgenv().BASED) or _G.BASED
local S, util, Motion, UI, Config, Window, Controls = B.S, B.util, B.Motion, B.UI, B.Config, B.Window, B.Controls

local ARRIVE = 0.1           -- s at a new place before the first shot is tried: nothing was ever taken sooner
local RETRY = 0.04           -- s between tries while the server has not answered; a refused shot costs nothing
local TRIES = 14             -- tries before a place is given up (0.56 s: the longest wait seen was 0.23 s)
local LAG = 0.16             -- s the server is taken to need until it has been timed here: 0.10 to 0.23 s seen
local LAG_MOST = 0.32        -- and the most it is ever taken to need
local RELOAD_MOST = 2.8      -- s a reload is taken to need until that gun's has been timed here (the Rifle's took 2.65, the others 1.57)
local RELOAD_IDLE = 0.5      -- s a target has to have been out of reach before a dry gun is reloaded with it still up
local REACH = 15             -- studs the body may move and still be "there": the origin is taken 17 from where the server has it
local HIT_SLACK = 20         -- studs the hit position may sit off the part: 22 taken, 26 refused
local SEEN_LATE = 0.145      -- s by which what is drawn of a player trails what the server holds it to, at 22 ms each way
local LEAD_BASE = 0.1        -- that, less the round trip. Measured on a target flying a path tied to the server's clock, at
                             -- 240 and at 480 studs a second: what is drawn of it was 0.215 to 0.255 s old, and a hit was
                             -- taken when claimed where it had been 0.04 to 0.16 s before the shot was sent (0.09 in the middle)
local APART = 31             -- studs between two places one shot is said to come from. The server takes an origin within 17
                             -- of the one place it has for the body: nearer together than this two could both be taken,
                             -- farther apart and a place between them is covered by neither
local MARK_APART = 43        -- the same for the places a hit is claimed at: its slack is 22 studs either way
local CLAIMS = 8             -- the most a single shot is claimed (origins times hits): a shell is five calls each time
local RIDE_MAX = 600         -- studs a second the body goes with a target at most (495 was ridden; faster was not tried)
local FLY_MAX = 1500         -- studs a second: anything "moving" faster than this is hopping, not flying
local ROUGH = 0.02           -- s: what is drawn of a flyer is not drawn evenly. At 480 studs a second the samples sat up to
                             -- 8.6 studs off the smooth curve through them (5 in the middle): that much a second of its speed is allowed
local RATE_MARGIN = 0.015    -- added to a gun's own cooldown: AUG (0.05) sent every 0.065 s, all nine counted
local SWITCH_GAP = 0.14      -- between two guns: 48 of 48 taken at 0.14 s, 0.125 s was not always
local SWITCH_GAP_SLOW = 0.52 -- the game's SwitchCooldown: 0.5 s between any two of Deagle / Rifle / Glock / Silencer
local LINGER = 0.3           -- s a strike stays on for another gun's turn before it would rather come back
local BLEED = 0.225          -- the share of a hit health takes while there is armor: 5 pellets of 23.1 took 115 armor and 26 health
local KNOCK = 0.5            -- a body is knocked at this much health: 229.5 of 230 was dealt and it dropped
local SURE = 5               -- health to spare before a knock is counted on
local STOMP_UP = 8           -- the highest a stomp is made from. Measured over a body lying still, one offset after another:
                             -- it counted from 1.5 to 9.5 studs above the torso (1.0 and 10 did nothing), and from 2 studs to
                             -- one side and 2.5 along the body (2.5 to the side did nothing). Over one still on its feet 3.5
                             -- and 4 killed at once.
local STOMP_LOW = 3.5        -- and the lowest: the least that was seen to count on a body still upright
local STOMP_MISS = 0.6       -- a stomp that misses costs about 0.55 s before another counts
local OVER_SLACK = 0.6       -- studs the body may drift and still be "straight above"
local REST_FALL = 30         -- studs a second downwards: where it is knocked a body sinks 3 studs at up to 20 a second; faster than this it is falling from a height
local SHOW = 0.25            -- s after a knock is seen until what is drawn of the body is the body. Until then all of it is
                             -- drawn at the root, which the server anchors where it had it. One knocked flying at 480 studs a
                             -- second then showed 21 to 40 studs from there, 0.22 to 0.27 s after the knock, and fell from
                             -- that place; one knocked hovering was seen to start falling 0.25 to 0.27 s after it
local SHOW_LATE = 0.45       -- s a body that was moving is waited for to show away from its root, before it is taken to be there
local SHOW_FALL = 15         -- studs a second downwards: a body seen falling faster than this has shown
local STILL = 6              -- studs a second: slower than this when it was knocked, a body is where its root is (within half a stud)
local PACE_WINDOW = 0.35     -- s of a target's path looked at for that
local AIR_CLEAR = 8          -- studs of nothing under a knocked body: it is in the air, and will fall
local AIR_MINE = 0.085       -- s: how old the server's place for this body is (0.06 to 0.12 was measured, riding)
local AIR_AHEAD = 0.2        -- s from finding a falling body to a stomp on it being judged, at the most: it must still be in the air then
local AIR_BASE = 0.23        -- s the body is put ahead of what is drawn of one that falls, plus the round trip: that, and the
                             -- 0.06 to 0.12 s the server's place for this body is old. Sent 0.17 and 0.27 s into the fall that is
                             -- drawn, stomps counted 5 of 6 with 0.26 s and 4 of 6 with 0.29 at 21 ms each way, never with 0.32
local AIR_UP = 6.25          -- studs over where a falling body is taken to be: the middle of what counts whichever way up it is
local AIR_SLACK = 2.75       -- and how far off that the body may have been
local AIR_FLAT = 1.8         -- studs to the side it may have been (a stomp counted 2 studs to the side). A falling body is
                             -- taken at its middle, by weight, and led the way that has been going: its torso swings about
                             -- as it tumbles (the speed it reports went 8 studs a second one way and then the other while it
                             -- stayed within a stud), but the middle of one knocked in flight drifted a steady 10 a second
local AIR_DWELL = 0.14       -- s the body has to have been in step with the fall: the server's place for it is 0.06 to 0.12 s old
local AIR_LOOK = 0.3         -- s of a falling body's path its drift is read off, at the most
local AIR_MOST = 100         -- studs a second of fall past which it is not tried: the server's place for this body may be 0.03 s
                             -- older or newer than is taken, which is then all of what there is to spare. Stomps sent with a
                             -- body falling 70 to 76 a second counted 5 of 6, at 90 to 95 4 of 6
local AIR_SIDE = 30          -- studs a second sideways past which it is not: a stud to the side is all there is to spare
local FLOOR = 1.5            -- the health a knocked body is left with (1 was seen): it shows 0.04 to 0.09 s before the flag that says it is down
local NEAR = 110             -- studs: a hop shorter than this reaches the server sooner than a long one (0.05 to 0.12 s against 0.10 to 0.16)
local NEAR_SPARE = 0.03      -- s on top of the wait learned from long hops, for the clock that says the server has the body after a short one
local SWARM_MIN = 60         -- studs: the least a swarm reaches each way, which is room enough for the two rules below
local SWARM_HOLD = 0.1      -- s in each place of a swarm
local SWARM_EARLY = 0.9      -- s sooner a swarm is at a target whose shield is running out: shields went 4.0 to 4.8 s after they
                             -- were first seen, and a shot aimed at where a swarm is seen is never on it while it waits
local SWARM_SHAKE = 2        -- studs the body shakes either side of a place of a swarm, somewhere new every frame: inside what
                             -- the server takes for one place, and allowed for in the two distances below
local SWARM_STEP = 38        -- studs at least between a place of a swarm and each of the two before it: farther than two places
                             -- one shot could be taken from (17 each way, and the shake), so the server never has the body twice in one
local SWARM_CLEAR = 27       -- and from each of the five before those: over the slack on a hit (22, and the shake). What anyone
                             -- sees of the body is 0.2 to 0.3 s old and a shot at it takes a tenth or two more: at a tenth of a
                             -- second a place, that is where it was three to five places ago
local SWARM_KEPT = 7         -- places of a swarm remembered for that
local HUNT_KEEP = 20         -- s whoever carried a marked body off stays wanted after they were last seen with it
local SWARM_FAR = 80         -- studs at most from the place before. A hop of 57 studs left no moment at which the server had
                             -- neither place; one of more than a hundred does, and a shot sent in it is taken from nowhere
                             -- (live, with places up to 120 studs apart, a third of the first tries were not taken)
local HOVER_MAX = 250        -- "Around" may stand this far off, less for a gun that does not reach (the Rifle reaches 250)
-- Strafes: the body goes round the target on a path of its own the whole stay, instead of standing
-- or hopping. Never faster than it rides (600 studs a second was ridden and shot from: 495 was
-- measured), so to the server it is one body moving and never a hop that has to be waited out;
-- the shot is claimed from the places it has just been (`muzzles`), one of which the server has.
local STRAFE_FAST = 560
local STRAFES = { orbit = true, spiral = true, helix = true, figure8 = true, wave = true }
-- Salvo: a gun's next shot, held by the server behind the one it is firing, sent at another target
-- from the same place. Measured: a held shot is taken where it was claimed when it arrived, and
-- fired a cooldown later at whatever was hit, wherever the target is by then (one knocked a body
-- that had gone 4,400 studs off). So one that stands is shot this way up to this long ahead:
local SALVO_WAIT = 1.4       -- s (the Rifle's 1.3 s cooldown, and a little)
-- s: a knocked body that will not be ready for its stomp sooner than this is left a moment for one
-- that can be shot. Not less: a stay elsewhere and the hop back cost two arrivals (0.2 s each), and in
-- the spec a crowd of walkers (bodies that show 0.45 s late) went down a third slower at 0.3 s.
local PIPE_WAIT = 0.9
local CLOSE = { 30, 20, 12, 7 } -- studs: the rings a body indoors is looked for a place on, when nothing farther has a clear
                             -- line. Most of the shop pads are behind walls and under a roof (79 pads looked at: 12 walls
                             -- of 12 round most of them, a roof 5 to 20 up). Live, the alt standing in the armor shop was
                             -- never shot at: 38 s of 40 "no clear line", nothing sent
local BLIND_FOR = 1.5         -- s a target that nothing has a clear line to is put behind the others, before it is looked at
                             -- again (it was picked every frame, first of all: shut in, it held up every other target)
local INDOOR_KEEP = 20       -- s a target found indoors is taken to be there still (it is not gone to early: see `early`)
local CLOSE_SIDE = 1         -- studs a place indoors keeps from a wall,
local CLOSE_HEAD = 1.5       -- and from a ceiling
local ROOMY = { Vector3.new(CLOSE_SIDE, 0, 0), Vector3.new(-CLOSE_SIDE, 0, 0), Vector3.new(0, 0, CLOSE_SIDE), Vector3.new(0, 0, -CLOSE_SIDE), Vector3.new(0, CLOSE_HEAD, 0) }
local VOID_MAX = 1e9         -- held 1.2 s at 1e6, 1e7, 1e8 and 1e9 studs out: every part intact, full health, back in one hop
local SHOP_REACH = 15        -- studs from a pad's Head: 18 bought, 21 did not (the detector itself says 9)
local BUY_GAP = 0.135        -- clicks 0.13 s apart bought every time (10 of 10), 0.12 s apart 8 of 10, 0.10 s every other one (2026-10-21): the server takes one each 0.125 s
local SHIELD = 4.7           -- s of ForceField after a respawn (4.78 measured), which itself comes 3.7 s after the stomp
local VOID_FLOOR = 2000      -- the void is ABOVE the map: an account pinned 700 studs under it had its body taken by the server
local HEAD = 2               -- a head hit does twice the damage (AUG: 15 torso, 30 head)
local WINDOW = 0.6           -- s of a target's path kept to tell where it is
local HAUNT_SPAN = 1.6       -- s of it kept to tell where a target that is on no path keeps to
local HAUNT_LEAST = 0.7      -- s of it there has to be
local HAUNT_MOST = 110       -- studs: the most such a region may reach from its middle and still be shot into
local HAUNT_MEMORY = 6       -- s of where it has been that the places to claim at are picked from,
local HAUNT_STEP = 0.05      -- one place this often
local HAUNT_AGO = 0.45       -- s: where it was less than this long ago is not claimed while there is older to pick from.
                             -- Measured on a body moving as this hub's own swarm does (a new place every 0.1 s, never
                             -- near the last few): one shot claimed at 8 of the places it had been 0.5 to 1.6 s before
                             -- was taken 18 times in 30, and at 8 places picked blind inside its ball 27 times in 34
local HAUNT_APART = 20       -- studs between two of those places
local HAUNT_COVER = 18       -- studs of slack a place is counted on to have when they are picked (22 is taken)
local HAUNT_MARKS = 16       -- the most of them in one claim, and
local HAUNT_SHELLS = 8       -- for a shotgun, whose shell is five calls a place. Worked out for that same body
                             -- (scratchpad flak_sim2.py): 8 places are right about one time in two, 12 three
                             -- times in four, 16 five in six. More than 40 calls a try was never sent live
local HAUNT_HOPS = 3         -- hops in HAUNT_SPAN that make a target one that hops
local HOP_SPAN = 0.05        -- s: a hop that is drawn as a glide is told by how far the target is from where it was this
local HOP_LOW = 8            -- long ago: under this many studs it is all but still (a swarm shakes 2 either way),
local HOP_HIGH = 25          -- and over this many, straight after that, it has hopped (a walk is 1 stud in that time)
local HAUNT_UNREAD = 0.25    -- s a target that does not hop has to have been on no path before it is shot at that way:
                             -- one that flies is on a path nearly all the time, and is better ridden with (measured on
                             -- one going round at 600 studs a second: 1 claim in 14 at where it had been was taken)
local HAUNT_STILL = 0.28     -- s a target that hops has to stand before it is taken to have stopped, at the least
local HAUNT_STOOD = 0.55     -- and at the most: how long anything has stood is only read off the last 0.6 s of it
local STAY_MEMORY = 10       -- s for which how long a hopper stayed anywhere is remembered
-- The lure. Measured against this hub as it was published (it waits in the void and strikes a body
-- it sees standing, from a swarm about it), two accounts, the same server:
--   shown for 0.3 s and then 0.35 s at one place 90 studs up: shot both times it came
--   shown for 0.2 s and then 0.3 s at one place 170 up: shot (0.36 s after getting there: it is
--     shot from where the striker already is, a tenth of a second after it sees the new place)
--   shown for 0.22 s, gone, then 0.2 s at one place 150 up: not shot in 18 goes; it came 7 times
--   shown for 0.22 s and then 0.42 s in a swarm 130 up, claiming at 12 places it had been seen to
--     come to, from the two places the body had last been: it came 17 times in 18, 23 claims in
--     72 were taken, and of the 92 shots it sent back 2 were. It is first seen 0.49 to 0.62 s
--     after the body shows, and most of the time it is there it is right over where the body stood
local LURE_SHOW = 0.22       -- s the body stands where it can be seen
local LURE_FROM = 0.3        -- s after it showed that the first claim is made
local LURE_FIRE = 0.42       -- s it then swarms overhead, claiming
local LURE_REST = 1.2        -- s, give or take, in the void before the next; half as long again for every lure nobody
local LURE_IDLE = 12         -- came to, up to this many (two of this build, each hunting the other, made 50 apiece in 100 s)
local LURE_FIRST = 4         -- s for the first body shown to a target: one that shows itself first (this hub's own lure
                             -- does, a second in) is pounced on instead and never shown one (LURE_HUSH); a duel with the
                             -- build published before, which ambushes a lure, cost the body a Rifle hit on its first one
local LURE_AFTER = 1          -- s a target has to have been unreadable before anything is shown to it: one that has only
                             -- just been looked at for the first time is not hiding (seen live: a lure in the first frames
                             -- against a target that was standing 620 studs off, and the first knock at 2.6 s for it)
local LURE_FAR = 1500        -- studs from home across the map,
local LURE_DEEP = 500        -- or above it,
local LURE_UNDER = 80        -- or under it (the game destroys a body 500 under): a target farther off than any of these
                             -- is off the map, hiding, and only such a one is lured. (Seen live: with 350 studs any way,
                             -- a target hopping about 600 studs off on the map was shown a body seven times in 100 s,
                             -- each one a second in which it was not shot.)
local LURE_HIGH = 90         -- studs over home that the body shows itself, at the least: nobody walks by up there
local LURE_RISE = 60         -- and up to this much higher,
local LURE_ROAM = 220        -- anywhere within this far of home across the map: a new place each time. (Where a hider
                             -- shows itself, and the room it goes into, can be learnt and shot into: see the ambush.
                             -- Measured against the build that showed over home every time: 5 of 7 showings shot.)
local LURE_OPEN = 30         -- studs of nothing all round the place it shows at, and
local LURE_FLOOR = 80        -- under it: in the open sky. (Measured: shown anywhere at all, a place in four had a roof
                             -- close under it or a wall beside it, and the build before this one, which strikes what
                             -- it sees standing, killed the lure twice in 100 s; over open ground only, never.)
local LURE_BALL = 45         -- studs: how far out from over the spot it swarms afterwards,
local LURE_LOW = 30          -- from this far above the spot (nearer, and a shot at the spot would still be on it)
local LURE_TOP = 150         -- to this far, or as far as the shortest gun still reaches back down
local LURE_SEEN = 130        -- studs from where the body showed: where the striker is seen inside this is remembered,
local LURE_KEPT = 240        -- this many places of it
local LURE_BURNT = 8          -- s without a lure after one was shot at; four times as long for each one more that was, up to
local LURE_SHUN = 300        -- this long: a target that shoots the lure is not one to show a body to
-- The ambush. A hider that shows itself (this hub's own lure does) is off the map again inside a
-- second: nothing that waits to see it stand can shoot it. But it goes, each time, into the same
-- room about the same spot. So where it was while it showed is remembered, and the next time it
-- comes out a shot is claimed all through that room, from farther off than its own claims go.
-- Measured against this hub as it was published (2026-10-12, two accounts): see the README.
local DEN_MEMORY = 300       -- s for which where a hider went when it showed itself is remembered
local DEN_KEPT = 360         -- places of it, at the most
local DEN_SPAN = 2.5         -- s out of hiding after which it is not showing itself any more: it is back on the map
local DEN_LEFT = 15          -- studs from where it came out: nearer than this it has not gone anywhere yet
local AMBUSH_SPAN = 0.9      -- s after it comes out in which a shot can still be in time
local AMBUSH_LEAST = 6       -- places it has to have been seen at in showings before this one
local AMBUSH_GRID = 28       -- studs between the places a shot is claimed at through that room, at the least: a hit is taken 22 off
local AMBUSH_ROOM = 4        -- studs the room is taken to reach past the outermost place it was seen at
local AMBUSH_MARKS = 24      -- the most places in one claim (one call each; a shotgun's are five, and it keeps to HAUNT_SHELLS)
local AMBUSH_RANGE = 180     -- studs: guns that reach this far are used alone, from where the hider's own claims do not go
local AMBUSH_RETRY = 0.05    -- s between tries: the room is there for a third of a second
local AMBUSH_STAY = 0.33     -- s at the most in the place it is shot from: one that strikes what it sees standing needs
                             -- 0.36 s and more to get a shot taken (seen live against the build before the lure: an
                             -- ambush that stood 0.7 s was knocked there and killed)
local DEN_MINE = 80          -- studs from where the body has just been: one that comes out this near has come for the
                             -- body, not to show itself, and that is not a showing (a striker's swarm is 60 to 72 out)
-- The pounce: the ambush with a gun one turn of which knocks, from beside the room. Measured against
-- this hub as published (2026-10-14 evening, two accounts, a minute of it hunting this one): it came
-- out to show itself seven times, each time somewhere new (300 studs and more apart), stood 0.14 to
-- 0.18 s as seen here, went up into the can over where it stood (as seen: up to 40 studs out, 10 to
-- 110 up; its own code: 45 out, 30 to 112 up), and was gone again 0.70 to 0.74 s after it was first
-- seen. The ambush, which kept where it went as places on the map, was made four times and taken none.
local POUNCE_LOW = 24        -- studs over where it came out: the can's floor, while nothing of where it goes has been seen
local POUNCE_HIGH = 116      -- its roof,
local POUNCE_OUT = 49        -- and how far it reaches out
local POUNCE_OFF = 26        -- studs the body keeps outside the room: a hider claims over its own places, which is 22 off them
local POUNCE_CLEAR = 30      -- and from every other place it may be claiming at (`pounceDanger`)
local POUNCE_MARKS = 10      -- places a try (a shell is five calls a place), a different share of the room each try
local POUNCE_STAY = 0.5      -- s at the place it shoots from: the can is left 0.44 s after the showing is first seen
-- One that hurt the body while it pounced has learnt where a pouncer stands (this hub's own lure
-- keeps where whoever comes for it is seen, and claims its shots there): it is not pounced on for
-- this long, twice as long again each time it does so, up to POUNCE_SHY_MOST. Seen live on
-- 2026-10-15: against the build published on the 14th, one pounce of eleven ended knocked.
local POUNCE_SHY = 15
local POUNCE_SHY_MOST = 120
-- Inside a wall. A shot is taken only if the line from where it is said to come from to where the
-- hit is CLAIMED is clear, and a ray does not see the part it starts in. Measured on 2026-10-15:
-- claimed at a head inside a wall 7 studs thick from out in the open, refused; from inside the same
-- wall at that head, taken (knocked in 0.05 s). So a body that stands inside a wall or a floor is
-- not hit by anyone outside it who claims at its parts, and its own shots out of it are clear.
-- Places like that are looked for within BUNKER_LOOK of the target, in the blocks of the map big
-- enough for the whole body (BUNKER_SIDE each way, BUNKER_UP over the root, BUNKER_DOWN under it).
local BUNKER_LOOK = 110
local BUNKER_PARTS = 40
local BUNKER_SIDE, BUNKER_UP, BUNKER_DOWN = 2.2, 2.9, 3.4
-- But a hit is taken anywhere within 22 studs of the part, so a wall only keeps off claims made AT
-- the body: one claimed at a point out in the open near it goes through (that is how this body hits
-- one inside a wall, see side.edge). Seen live the same day: 17 kills to none in two minutes against
-- five while they held back, then four deaths inside walls in a minute once they shot at where it
-- had been showing up, each 0.01 to 0.02 s after it got there. So a place is not one it showed at
-- lately: each stay is BUNKER_APART from the places of the last BUNKER_MEMORY seconds if it can be.
local BUNKER_APART = 30
local BUNKER_MEMORY = 12
-- The most a place is held (Most in one place, `dahood.exposeMax`; 0 is no limit): then on to another,
-- far from where the body has been. Seen live against five on 2026-10-15: every death of three
-- minutes came after 0.17 to 0.44 s in one place (inside a wall or not); stays of 0.02 to 0.15 s
-- went untouched. The server has the body at a new place 0.06 to 0.12 s after it gets there, and
-- the others see it there some 0.2 s after that.
-- One marked that leaves and comes back within this long is marked again (alts rejoin when they bug out).
local REJOIN_KEEP = 900
                             -- (0.22 s at the spot, 0.42 s up there, all of it seen a fifth of a second late), and one
                             -- that came for this body would need 0.36 s of seeing it stand: not much more than that
local LURE_HUSH = 30         -- s: one seen to show itself is not shown a body of ours for so long: it does not come to one
                             -- (it waits for one that stays), and the body would be busy the next time it shows itself
local CHASE_SEEN = 3         -- times in CHASE_SPAN, and
local CHASE_LEAST = 0.035    -- s from the first to the last of them, that a player has to be seen at the body's trail in
local CHASE_SPAN = 0.3       -- the void to be a follower: two bots waiting in the same stretch of void pass that near each
                             -- other now and then by chance, for a frame. (By the clock, not a count of frames running:
                             -- a follower is drawn gliding from place to place, and at 165 frames a second it was never
                             -- at the trail six frames in a row.)
local FOLLOW = 60            -- studs a second: a target faster than this is ridden with: no swinging about the place, and it is never "gone"
                             -- (the server has the body a tenth of a second late: any faster and it is never where the shot says)
local FREE_HOP = 10          -- studs: a move this small does not start the wait again (10 was taken at once, 40 was not)
local CHASE = 160            -- studs: a target seen this near where the body has just been, out in the void, is following it
local WOBBLE = 7             -- studs the body may swing either side of its place and still be one place to the server (15 across)
local BAIT_WAIT = 0.5        -- s a bait is held for the follower to arrive: it sees the body stop 0.21 s late and the server
                             -- has it at the new place a tenth of a second after that

-- Every gun here was bought and fired at the second account. damage / cooldown / range are the
-- tool's own values, kept only so the list can be ordered before a gun is owned.
-- hits: pellets a shot. The four shotguns send one call a pellet, and every pellet may claim the same
--   point: one shell at an armored body took 5 x 17 (Tactical), 5 x 22.5 (Shotgun), 5 x 16 (Drum) and
--   5 x 23.1 (Double-Barrel) off its armor, from any distance in reach.
-- queue: shots the server holds behind the one it is firing, measured by sending eight at once and
--   counting what it took: two for every gun (one fired, one held a cooldown later), four for the
--   AUG, one for the Flintlock (its magazine). The LMG's count was not read; it runs the same client
--   script as the five automatics that were.
-- slow = a member of the 0.5 s switch set.
-- strips = a hit from it takes all the armor that is left, whatever its damage. Measured on
--   2026-10-14 (two accounts, place version of that day): one Rifle shot at the torso, 99, took
--   130 armor to 0 and 22.3 health, twice; one Double-Barrel shell, 5 x 23.1, took 115 of 130,
--   as the rule below has it. The other guns were not tried.
-- reload = s from the send to a full magazine; each = it loads a shell at a time, every `reload` s
--   (the flag goes 0.21 s after the last). Measured on 2026-10-15, each gun emptied at the ground
--   and reloaded on the main: Drum 2.02 s for all 7, Tactical and Shotgun 0.82 s a shell (5.16 s
--   for 6, 4.32 for 5). The Rifle's 2.65 and the 1.57 of the Double-Barrel and AUG are from the
--   first day. ONE reload at a time: two sent in the same frame (Rifle, then Double-Barrel, both
--   empty) and the second was not done at all (the Rifle came back at 2.70 s, the Double-Barrel
--   stayed empty). mag = the tool's own MaxAmmo, read the same day.
local GUNS = {
  { name = "[Double-Barrel SG]", label = "Double-Barrel", damage = 23.1, cooldown = 0.35, range = 120, hits = 5, queue = 1, reload = 1.57, mag = 2 },
  { name = "[Shotgun]", label = "Shotgun", damage = 22.5, cooldown = 1.2, range = 130, hits = 5, queue = 1, reload = 0.82, each = true, mag = 5 },
  { name = "[TacticalShotgun]", label = "Tactical Shotgun", damage = 17, cooldown = 0.65, range = 100, hits = 5, queue = 1, reload = 0.82, each = true, mag = 6 },
  { name = "[Drum-Shotgun]", label = "Drum Shotgun", damage = 16, cooldown = 0.2286, range = 130, hits = 5, queue = 1, reload = 2.02, mag = 7 },
  { name = "[Rifle]", label = "Rifle", damage = 99, cooldown = 1.3, range = 250, queue = 1, slow = true, strips = true, reload = 2.65, mag = 3 },
  { name = "[Flintlock]", label = "Flintlock", damage = 65, cooldown = 2, range = 200, reload = 1.57, mag = 1 },
  { name = "[AUG]", label = "AUG", damage = 15, cooldown = 0.05, range = 200, queue = 3, reload = 1.57 },
  { name = "[LMG]", label = "LMG", damage = 13.455, cooldown = 0.09, range = 200, queue = 1 },
  { name = "[SMG]", label = "SMG", damage = 9.6, cooldown = 0.05, range = 200, queue = 1 },
  { name = "[P90]", label = "P90", damage = 7, cooldown = 0.0565, range = 200, queue = 1 },
  { name = "[SilencerAR]", label = "Silencer AR", damage = 12, cooldown = 0.1, range = 200, queue = 1 },
  { name = "[AK47]", label = "AK-47", damage = 9, cooldown = 0.1, range = 200, queue = 1 },
  { name = "[AR]", label = "AR", damage = 8, cooldown = 0.1, range = 200, queue = 1 },
  { name = "[DrumGun]", label = "Drum Gun", damage = 8, cooldown = 0.1, range = 200, queue = 1 },
  { name = "[Revolver]", label = "Revolver", damage = 23.1, cooldown = 0.2, range = 200, queue = 1 },
  { name = "[Glock]", label = "Glock", damage = 39.5, cooldown = 0.6, range = 200, queue = 1, slow = true },
  { name = "[Silencer]", label = "Silencer", damage = 32, cooldown = 0.44, range = 200, queue = 1, slow = true },
}
local GUN = {}
for _, gun in ipairs(GUNS) do GUN[gun.name] = gun end

local DH = { on = false, hiding = false, status = nil, kills = 0, deaths = 0, shots = 0, taken = 0, early = 0, hits = 0, stomps = 0, marked = {}, target = nil, GUNS = GUNS,
  STOMP_UP = STOMP_UP, SHOP_REACH = SHOP_REACH, SWITCH_GAP = SWITCH_GAP, REACH = REACH, HIT_SLACK = HIT_SLACK, ARRIVE = ARRIVE, lag = nil }
-- The armor pad (2026-10-22). One that hides and buys its armor back the moment it has lost some
-- goes to a pad and stands on it to buy: this hub's own bot stands at the "[High-Medium Armor]" pad
-- nearest whom it hunts, 4 studs over the pad's head, for 0.27 s, and buys 0.17 to 0.22 s after the
-- server has it there (seen live: a Rifle hit in its lure at 379.15, on the pad 379.50 to 379.77,
-- and again 380.49 to 380.75 after the held shot). So when a hunted body loses armor, the body goes
-- off to one side of that pad and claims a shot at where it will stand, until it has come and gone.
-- (more of the same, on DH: the module is at the executor's 200 locals)
DH.K = {
  DEN_FAR = 160,   -- studs from where a hider came out, farther than which it has gone somewhere else (a lure's can reaches 130)
  HIDE_QUIET = 3,  -- s a target has been off the map, after which ammo is bought as between kills
}
DH.PAD = {
  WATCH = 1.6,     -- s after it was seen to lose armor that it is waited for at the pad
  BELOW = 100,     -- armor under which it buys (the hub's own Armor below)
  NEAR = 30,       -- studs: seen on the map farther than this from the pad, it is doing something else
  OUT = 70,        -- studs off the pad the body stands, out in the open (a shotgun reaches 120)
  REST = 3,        -- s before the next wait, when it did not come
  EARLY = 0.4,     -- s before a respawn shield goes that the body goes to wait at the pad
  LURERS = 2,      -- showings (out of hiding and back) that make a target one that lures: it is not lured back
}
B.DaHood = DH
-- The other Da Hood files (dahood_*.lua: the cash round, the guard, hit effects, what ESP reads)
-- each add one table here: { id, start = function(hub), page = function(hub), and a function(page)
-- under "ragebot" / "player" / "loadout" / "movement" / "display" for sections of theirs on those tabs }.
DH.parts = {}
-- Who is hunted, besides the marked: function(player, now) -> true for one that is. Who never is
-- (unless marked): function(player) -> true. And who goes first among those that can be shot:
-- function(player, state, now) -> a number added to its score (see `choose`).
DH.wants, DH.spares, DH.weighs = {}, {}, {}
local function extend(where, page)
  for _, part in ipairs(DH.parts) do
    if part[where] then B.try("dahood." .. part.id .. "." .. where, part[where], page) end
  end
end

-- ---------------------------------------------------------------- which gun, and when
-- what the plan keeps to: the measured limits, which the Timing settings can only lengthen
DH.rate = { margin = RATE_MARGIN, gap = SWITCH_GAP, slow = SWITCH_GAP_SLOW }
function DH.gap(from, to)
  if from == nil or from == to then return 0 end
  local a, b = GUN[from], GUN[to]
  return (a and a.slow and b and b.slow) and math.max(DH.rate.slow, DH.rate.gap) or DH.rate.gap
end
-- What one hit leaves of a body: the armor takes it whole and health a share while there is any armor.
-- (A hit worth more than the armor left takes the rest of it, and still only that share of the
-- health: measured. A gun that strips takes all the armor with any hit.)
function DH.hurt(health, armor, damage, strips)
  if armor > 0 then return health - damage * BLEED, strips and 0 or math.max(armor - damage, 0) end
  return health - damage, 0
end
-- nil when every shot of `name` (count of them, step apart, from `at`) keeps clear of the other guns' shots;
-- otherwise the shot of another gun that is in the way
-- (`slack`, and a shot marked loose on the clock: one whose moment is only known to within a few
-- hundredths, a shot held by the server for a salvo: kept that much farther from the others)
local HELD_SLACK = 0.06
local function inTheWay(fires, name, at, count, step, slack)
  for index = 0, count - 1 do
    local mine = at + index * step
    for _, other in ipairs(fires) do
      if other[2] ~= name and math.abs(mine - other[1]) < DH.gap(other[2], name) + ((other[3] and HELD_SLACK) or slack or 0) - 1e-9 then return other end
    end
  end
  return nil
end
local function earliest(fires, name, start, count, step)
  local at = start
  for _ = 1, 64 do
    local other = inTheWay(fires, name, at, count, step)
    if not other then return at end
    at = other[1] + DH.gap(other[2], name)
  end
  return at
end
-- When a run of shots is sure to have knocked a body: shots = { { at, hit, hits } }, in any order.
-- "Sure" leaves a few points to spare, for the health that comes back and what a count rounds away.
local function sureAt(shots, health, armor)
  local order = table.clone(shots)
  table.sort(order, function(a, b) return a[1] < b[1] end)
  for _, shot in ipairs(order) do
    for _ = 1, shot[3] do
      health, armor = DH.hurt(health, armor, shot[2], shot[4])
    end
    if health <= -SURE then return shot[1] end
  end
  return math.huge
end
-- The quickest way to a knock with these guns. `clock` = every shot already on the server's clock,
-- { at, gun name }; `sent` = the hits already on their way, { at, hit, hits }. Both are added to.
-- A gun fires as soon as it can; of two that can go at the same moment the harder volley goes
-- first. Guns are added only while they would still land before the knock, and nothing is held
-- that would only land on a body already down.
local function quickest(guns, clock, sent, health, armor, now)
  local left, turns = table.clone(guns), {}
  local done = sureAt(sent, health, armor)    -- when what is sent and placed so far is sure to have knocked
  -- as many of a gun's shots, from `at`, as keep clear of everything on the clock
  local function fit(gun, at)
    local step = gun.cooldown + DH.rate.margin
    for count = math.min(1 + gun.queue, gun.ammo), 2, -1 do
      if not inTheWay(clock, gun.name, at, count, step) then return count end
    end
    return 1
  end
  while #left > 0 do
    local pick, pickAt, pickIndex, pickWeight
    for index, gun in ipairs(left) do
      local at = earliest(clock, gun.name, math.max(now, gun.idleAt or -math.huge), 1, gun.cooldown + DH.rate.margin)
      local weight = fit(gun, at) * gun.hits * gun.hit
      local better = pick == nil or at < pickAt - 1e-9
      if not better and math.abs(at - pickAt) <= 1e-9 then better = weight > pickWeight or (weight == pickWeight and gun.name < pick.name) end
      if better then pick, pickAt, pickIndex, pickWeight = gun, at, index, weight end
    end
    if pickAt >= done - 1e-9 then break end
    table.remove(left, pickIndex)
    local count, step = fit(pick, pickAt), pick.cooldown + DH.rate.margin
    for index = 0, count - 1 do
      clock[#clock + 1] = { pickAt + index * step, pick.name }
      sent[#sent + 1] = { pickAt + index * step, pick.hit, pick.hits, pick.strips }
    end
    turns[#turns + 1] = { gun = pick, shots = count, at = pickAt }
    done = sureAt(sent, health, armor)
  end
  for _, turn in ipairs(turns) do
    local step = turn.gun.cooldown + DH.rate.margin
    while turn.shots > 1 and turn.at + (turn.shots - 1) * step > done + 1e-9 do turn.shots -= 1 end
  end
  return turns, done
end
-- Which guns fire in one stay, how many shots each, and when.
-- guns: { { name, ammo, hit = what one hit does where it is aimed, hits = hits a shot, cooldown, queue, idleAt } }
-- fires: every shot already on the server's clock, { at, gun name } (held ones are still to come)
-- health, armor: the target's, before any of `coming` = { { at, hit, hits } }, the hits already sent.
-- The rules are the server's. A gun's shots go together: the first is fired and the rest are held,
-- a cooldown apart. No shot may fall inside the switch gap of another gun's, or one of the two is lost.
--   every = false ("fastest"): the quickest way to a knock, which is often one gun;
--   every = true ("all guns"): the same, but a gun that way would leave out fires one shot first
--     (the lightest first), so every gun has had its turn before the knock.
-- Returns the turns in the order they fire, { gun, shots, at }, and whether they are sure to knock.
function DH.plan(guns, fires, health, armor, now, every, coming)
  local usable, clock, sent = {}, table.clone(fires or {}), table.clone(coming or {})
  for _, gun in ipairs(guns) do
    if gun.ammo > 0 and gun.hit > 0 then usable[#usable + 1] = gun end
  end
  if health <= KNOCK then return {}, true end
  if not every then
    local turns, done = quickest(usable, clock, sent, health, armor, now)
    return turns, done < math.huge
  end
  local first = {}
  for _ = 1, #usable + 1 do
    local trialClock, trialSent = table.clone(clock), table.clone(sent)
    local turns, done = quickest(usable, trialClock, trialSent, health, armor, now)
    -- the lightest gun that plan leaves out
    local spare, spareIndex
    for index, gun in ipairs(usable) do
      local used = false
      for _, turn in ipairs(turns) do
        if turn.gun == gun then used = true end
      end
      if not used and (not spare or gun.hits * gun.hit < spare.hits * spare.hit or (gun.hits * gun.hit == spare.hits * spare.hit and gun.name < spare.name)) then spare, spareIndex = gun, index end
    end
    if not spare then
      for _, turn in ipairs(turns) do first[#first + 1] = turn end
      table.sort(first, function(x, y) return x.at < y.at end)
      return first, done < math.huge
    end
    -- one shot of it, ahead of the rest
    table.remove(usable, spareIndex)
    local at = earliest(clock, spare.name, math.max(now, spare.idleAt or -math.huge), 1, spare.cooldown + DH.rate.margin)
    clock[#clock + 1] = { at, spare.name }
    sent[#sent + 1] = { at, spare.hit, spare.hits, spare.strips }
    first[#first + 1] = { gun = spare, shots = 1, at = at }
  end
  table.sort(first, function(x, y) return x.at < y.at end)
  return first, sureAt(sent, health, armor) < math.huge
end

-- Does this target hop? `record` is what was noted of it as it was watched (see `watch`): when it
-- hopped (`hops`) and how long it had stayed each time (`list`). Three hops in the last HAUNT_SPAN
-- seconds make it one that hops, and `hold` is the longest it stayed anywhere in the last
-- STAY_MEMORY seconds: one that shows itself for a fifth of a second every other second has not
-- stopped when it does so again. What such a one is seen doing for a moment (standing, a few
-- frames that happen to lie on a line) is not where it will be.
function DH.shifty(record, now)
  if not record then return nil end
  local hops = 0
  for index = #record.hops, 1, -1 do
    if now - record.hops[index] > HAUNT_SPAN then break end
    hops += 1
  end
  if hops < HAUNT_HOPS then return nil end
  local hold = 0
  for _, stay in ipairs(record.list) do
    if now - stay[1] <= STAY_MEMORY then hold = math.max(hold, stay[2]) end
  end
  return { hops = hops, hold = hold }
end

-- Where a target keeps to, when it is on no path that can be read: the region everything seen of
-- it in the last HAUNT_SPAN seconds lies in. Nil for a target seen for too short a time, or one
-- that ranges too far.
function DH.haunt(track, now)
  local count = track and #track or 0
  if count < 12 or now - track[count][1] > 0.25 then return nil end
  local first = count
  for index = count - 1, 1, -1 do
    if now - track[index][1] > HAUNT_SPAN or track[index + 1][1] - track[index][1] > 0.25 then break end
    first = index
  end
  if track[count][1] - track[first][1] < HAUNT_LEAST then return nil end
  local low, high = track[first][2], track[first][2]
  for index = first, count do
    local at = track[index][2]
    low = Vector3.new(math.min(low.X, at.X), math.min(low.Y, at.Y), math.min(low.Z, at.Z))
    high = Vector3.new(math.max(high.X, at.X), math.max(high.Y, at.Y), math.max(high.Z, at.Z))
  end
  local centre = (low + high) / 2
  local radius = 0
  for index = first, count do radius = math.max(radius, (track[index][2] - centre).Magnitude) end
  if radius > HAUNT_MOST then return nil end
  return { centre = centre, radius = radius, since = track[first][1] }
end

-- The places in such a region to claim a hit at. A hit has to be claimed within 22 studs of where
-- the server has the target; claimed at several places at once, the server takes the one that is,
-- and the rest cost nothing. So: of everywhere the target has been seen in the region (`memory`,
-- oldest first), the place that has the most of the others within reach of it, then the place that
-- has the most of what is left, and so on. Where it was a moment ago is left out while there is
-- older to pick from: this hub's own swarm, for one, is never near where it has just been.
function DH.flak(memory, now, centre, radius, most)
  local points, count = {}, 0
  for index = 1, memory and #memory or 0 do
    if (memory[index][2] - centre).Magnitude <= radius + HAUNT_COVER then
      count += 1
      points[count] = memory[index]
    end
  end
  if count == 0 then return nil end
  -- which of them lie within a place's slack of which, and how many each has there (itself for one)
  local near, score = {}, {}
  for a = 1, count do near[a], score[a] = {}, 1 end
  for a = 1, count do
    local at, mine = points[a][2], near[a]
    for b = a + 1, count do
      if (points[b][2] - at).Magnitude <= HAUNT_COVER then
        mine[#mine + 1] = b
        local theirs = near[b]
        theirs[#theirs + 1] = a
        score[a] += 1
        score[b] += 1
      end
    end
  end
  local marks, covered, shut = {}, {}, {}
  local function cover(point)
    if covered[point] then return end
    covered[point] = true
    score[point] -= 1
    for _, other in ipairs(near[point]) do score[other] -= 1 end
  end
  local function pick(ago)
    while #marks < most do
      local best, bestScore = nil, 0
      for a = count, 1, -1 do
        if not shut[a] and now - points[a][1] >= ago and score[a] > bestScore then best, bestScore = a, score[a] end
      end
      if not best then return end
      local at = points[best][2]
      marks[#marks + 1] = at
      cover(best)
      for _, other in ipairs(near[best]) do cover(other) end
      for a = 1, count do
        if not shut[a] and (points[a][2] - at).Magnitude < HAUNT_APART then shut[a] = true end
      end
    end
  end
  pick(HAUNT_AGO)
  if #marks < 4 then pick(0.15) end       -- (seen for a moment only: what there is)
  if #marks == 0 then return nil end
  marks.every = true                      -- (each is looked at for reach and a clear line as it is claimed)
  return marks
end

-- are these hits sure to knock a body of this health and armor, and when
function DH.sure(shots, health, armor) return health <= KNOCK or sureAt(shots, health, armor) < math.huge end
function DH.knockAt(shots, health, armor) return sureAt(shots, health, armor) end

-- Where a player is, from where it has been seen: track = { { time, position }, ... } oldest first.
-- Nothing a player sends about itself is used (a velocity can be made up); only where it was.
-- What is drawn of a player is old, and the server judges a hit against where it has that player,
-- which is `lead` seconds further along. So the aim goes that far along the path it has been on: a
-- straight one, or a curved one (a turn that is being held is carried on round, at the speed and the
-- rate of turning it has shown), or, for a body hopping about inside a few studs, the middle of
-- where it has been, which the 22 studs of slack on a hit cover. A body is "there" for as long as
-- it has been on that path, or within reach of where it is now.
function DH.resolve(track, now, lead)
  local count = track and #track or 0
  if count == 0 or now - track[count][1] > 0.25 then return { present = false, kind = "gone", age = 0 } end
  local last = track[count]
  lead = lead or SEEN_LATE
  -- a straight line through the samples from `first` on: where its middle is, how fast it goes, and
  -- how far the worst sample is off it
  local function line(first)
    local size = count - first + 1
    local time, middle = 0, Vector3.new(0, 0, 0)
    for index = first, count do
      time += track[index][1]
      middle += track[index][2]
    end
    time /= size
    middle /= size
    local sum, spread = Vector3.new(0, 0, 0), 0
    for index = first, count do
      local dt = track[index][1] - time
      sum += (track[index][2] - middle) * dt
      spread += dt * dt
    end
    local velocity = spread > 1e-6 and sum / spread or Vector3.new(0, 0, 0)
    local off = 0
    for index = first, count do
      off = math.max(off, (track[index][2] - (middle + velocity * (track[index][1] - time))).Magnitude)
    end
    return middle, velocity, off
  end
  -- A curve through them: each axis a parabola in time about the middle of the stretch. Returns
  -- when that middle is, where the curve is then, its velocity and acceleration, and how far the
  -- worst sample is off it.
  local function curve(first)
    local size = count - first + 1
    local time = 0
    for index = first, count do time += track[index][1] end
    time /= size
    local s1, s2, s3, s4 = 0, 0, 0, 0
    local b0, b1, b2 = Vector3.new(0, 0, 0), Vector3.new(0, 0, 0), Vector3.new(0, 0, 0)
    for index = first, count do
      local t = track[index][1] - time
      local position = track[index][2]
      s1 += t; s2 += t * t; s3 += t * t * t; s4 += t * t * t * t
      b0 += position; b1 += position * t; b2 += position * (t * t)
    end
    local c00, c01, c02 = s2 * s4 - s3 * s3, s2 * s3 - s1 * s4, s1 * s3 - s2 * s2
    local c11, c12, c22 = size * s4 - s2 * s2, s1 * s2 - size * s3, size * s2 - s1 * s1
    local det = size * c00 + s1 * c01 + s2 * c02
    if math.abs(det) < 1e-14 then return nil end
    local at = (b0 * c00 + b1 * c01 + b2 * c02) / det
    local velocity = (b0 * c01 + b1 * c11 + b2 * c12) / det
    local half = (b0 * c02 + b1 * c12 + b2 * c22) / det
    local off = 0
    for index = first, count do
      local t = track[index][1] - time
      off = math.max(off, (track[index][2] - (at + velocity * t + half * (t * t))).Magnitude)
    end
    return time, at, velocity, half * 2, off
  end
  -- where a body with that velocity and acceleration is `t` seconds on: straight, or round the
  -- circle it is turning on
  local function along(at, velocity, accel, t)
    local speed = velocity.Magnitude
    if speed < 1e-3 then return at + accel * (0.5 * t * t) end
    local forward = velocity / speed
    local turn = accel - forward * accel:Dot(forward)
    local turning = turn.Magnitude
    if turning < 1e-3 or turning * t * t * 0.5 < 0.5 then return at + velocity * t + accel * (0.5 * t * t) end
    local radius = speed * speed / turning
    local angle = speed * t / radius
    return at + forward * (radius * math.sin(angle)) + (turn / turning) * (radius * (1 - math.cos(angle)))
  end
  local function from(seconds)
    local first = count
    for index = count - 1, 1, -1 do
      if last[1] - track[index][1] > seconds + 1e-6 then break end
      first = index
    end
    return first
  end
  local out = { present = true }
  local function straight(windows, rough)
    for _, seconds in ipairs(windows) do
      local first = from(seconds)
      if count - first + 1 >= 3 then
        local middle, velocity, off = line(first)
        if off <= 1.5 + velocity.Magnitude * rough and velocity.Magnitude <= FLY_MAX then
          out.kind = velocity.Magnitude > 2 and "moving" or "still"
          out.since, out.middle, out.spread, out.samples = track[first][1], middle, off, count - first + 1
          out.velocity, out.aim = velocity, last[2] + velocity * lead
          return true
        end
      end
    end
    return false
  end
  -- The longest recent stretch that is one path. A straight one that is drawn cleanly first
  -- (standing still is one too); then a curve, which is also what a fast straight one drawn
  -- roughly is taken as, since a straight line allowed that much roughness would pass for a turn;
  -- then the last few frames of a body that has only just set off.
  if not straight({ WINDOW, 0.3 }, 0) then
    for _, seconds in ipairs({ 0.35, 0.25, 0.15 }) do
      local first = from(seconds)
      if count - first + 1 >= 6 then
        local time, at, velocity, accel, off = curve(first)
        if time and off <= 2.5 + velocity.Magnitude * ROUGH and velocity.Magnitude > 2 and velocity.Magnitude <= FLY_MAX then
          -- Fitted to a turn, a parabola reads the speed and the turning a little low, by a share
          -- that goes with the square of the angle the stretch spans: a tenth of it and a
          -- fourteenth of it. Put back, a circle is carried on to within a third of a stud.
          local forward = velocity.Unit
          local turn = accel - forward * accel:Dot(forward)
          local half = math.min(turn.Magnitude / velocity.Magnitude * (last[1] - track[first][1]) * 0.5, 1)
          velocity /= (1 - half * half / 10)
          accel += turn * (1 / (1 - half * half / 14) - 1)
          local reach = last[1] - time
          local here = along(at, velocity, accel, reach)
          local there = along(at, velocity, accel, reach + lead)
          out.kind = "moving"
          out.since, out.middle, out.spread, out.samples = track[first][1], at, off, count - first + 1
          out.velocity = (along(at, velocity, accel, reach + 0.02) - here) / 0.02
          out.accel, out.aim = accel, last[2] + (there - here)
          break
        end
      end
    end
    if not out.kind then straight({ 0.15, 0.08 }, 0) end
  end
  if not out.kind then
    -- not a path: everything seen in the window, if nearly all of it sits inside the slack of its own
    -- middle (a body hopping about a spot); otherwise only the run that stayed near where it is now
    local first = from(WINDOW)
    local whole = Vector3.new(0, 0, 0)
    for index = first, count do whole += track[index][2] end
    whole /= (count - first + 1)
    local inside = 0
    for index = first, count do
      if (track[index][2] - whole).Magnitude <= HIT_SLACK * 0.9 then inside += 1 end
    end
    if count - first + 1 < 4 or inside < (count - first + 1) * 0.85 then
      first = count
      for index = count - 1, 1, -1 do
        if (track[index][2] - last[2]).Magnitude > REACH or last[1] - track[index][1] > WINDOW then break end
        first = index
      end
    end
    local middle, _, off = line(first)
    out.since, out.middle, out.spread, out.samples = track[first][1], middle, off, count - first + 1
    out.kind = (count - first + 1 < 3 or off <= 1.5) and "still" or "jitter"
    out.velocity, out.aim = Vector3.new(0, 0, 0), out.kind == "jitter" and middle or last[2]
  end
  out.age = now - out.since
  out.shift = out.aim - last[2]
  return out
end

-- ---------------------------------------------------------------- reading the game
local function flagOf(effects, name)
  local value = effects and effects:FindFirstChild(name)
  return value ~= nil and value.Value == true
end
-- What a player is doing: "gone" (left), "none" (no body), "loading", "shield", "dead", "down" (knocked), "up".
function DH.stateOf(player)
  if not player or player.Parent == nil then return "gone" end
  local character = player.Character
  local humanoid = character and character:FindFirstChildOfClass("Humanoid")
  local root = character and character:FindFirstChild("HumanoidRootPart")
  if not (character and humanoid and root and character.Parent) then return "none" end
  local effects = character:FindFirstChild("BodyEffects")
  if not effects then return "loading" end
  if flagOf(effects, "Dead") or humanoid.Health <= 0 then return "dead" end
  if flagOf(effects, "K.O") then return "down" end
  if character:FindFirstChildOfClass("ForceField") then return "shield" end
  if not character:FindFirstChild("FULLY_LOADED_CHAR") then return "loading" end
  return "up"
end
local function torsoOf(character)
  return character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso") or character:FindFirstChild("HumanoidRootPart")
end
local function numberOf(tool, name, fallback)
  local value = tool:FindFirstChild(name)
  return value and tonumber(value.Value) or fallback
end
local function ammoItem(gun) return "[" .. string.sub(gun, 2, -2) .. " Ammo]" end
DH.ammoItem = ammoItem

-- ---------------------------------------------------------------- the module
local function start(hub)
  local Players, RunService = S.Players, S.RunService
  local LP = B.LP
  local O
  local event                                   -- ReplicatedStorage.MainEvent
  local pinned = { mode = nil, spot = nil, target = nil, offset = nil, centre = nil }
  local pool = { list = {}, at = 0, owner = nil, blind = false, column = false, swarm = false }
  local swarm = { offset = nil, since = 0, last = {} }   -- the place of a swarm the body is in, since when, and the two before it
  local hunted = {}                             -- per user id: when a player who is not marked was last seen carrying one who is
  local trail = {}                              -- where the body has been put, { time, position }: the server's view follows it
  local hopAt, lastPlaced = -math.huge, nil     -- when the body last moved farther in a frame than the server takes in its stride
  local swirl, cloudAt, circleAt = 0, nil, math.random() * 6.28   -- the cyclone's angle, where the cloud is, and how far round the circle of places the last stay was
  local tracks = {}                             -- per marked player: where its torso has been seen
  local haunts = {}                             -- and for longer, a place a twentieth of a second: where it keeps to
  local stays = {}                              -- and how long it stayed at each place it then hopped away from
  local arrivals = setmetatable({}, { __mode = "k" })   -- per player: where it was seen to come to when the body showed itself, from that spot
  local lureAt, lureSpot, lureSeen = -math.huge, nil, -math.huge       -- no lure before; where the body last showed, and when
  local lureShow = LURE_SHOW                    -- (shortened when a lure is shot at while it stands)
  local lureIdle = setmetatable({}, { __mode = "k" })   -- per player: lures running that it did not come to
  local lureBurn = setmetatable({}, { __mode = "k" })   -- per player: lures running that it shot at
  local dens = setmetatable({}, { __mode = "k" })       -- per player: where it went each time it came out of hiding, and when it last did
  local flaks = {}                              -- the places last picked to claim at, and when
  local fired = {}                              -- per gun: { at = when its first shot of the last turn fired, shots, step }
  local estimate, pending = {}, {}              -- per gun: the rounds we think it holds; per body: hits on their way
  local visit, limbo                            -- the stay in progress at a target (a strike or a stomp), and one left with a try in the air
  local baitAt, baitRest = -math.huge, 0        -- when the last bait ended, and how long before the next
  local followers = {}                          -- per player: when it was last found following the body about
  local lastStomp, lastBuy, spread = -math.huge, -math.huge, 0
  local over, overAt                            -- since when the body has been straight above its mark, and where that was
  local hideSince = 0
  local ghost = { model = nil, subject = nil, cframe = nil }
  local UIS = S.UserInputService
  local engaged, counted, shieldAt, failed = {}, {}, {}, {}
  local downAt, pace = {}, {}                   -- per body: when it was seen knocked, and how fast it was going then
  local fall = { character = nil, path = {}, at = nil, velocity = nil, time = 0 }   -- the knocked body being worked on: where its middle has been, and how it is moving
  local home, angle, alive, lastTarget, lastGun = nil, 0, true, nil, nil
  local folder, focus, strict, loose, roam
  local watching                                -- the player whose view is being watched (Player tab)
  local statusLabel, feedFrame, tint
  local cameraHeld = false
  local rideUntil = -math.huge                  -- until when the camera stays with a target it has just been at
  local onStatus, onTargets, onShot = B.Signal.new(), B.Signal.new(), B.Signal.new()
  DH.onStatus, DH.onTargets, DH.onShot = onStatus, onTargets, onShot
  local onHit, onKill = B.Signal.new(), B.Signal.new()      -- a hit the server counted (head?, whom if known); a kill (whom)
  local onKnocked = B.Signal.new()                          -- a hunted player seen going down (whom)
  DH.onHit, DH.onKill, DH.onKnocked = onHit, onKill, onKnocked
  -- (a job begun (job) or over (nil, job): Bring, a bounty, a shot. Kept on DH, not as a local:
  -- start() is at the executor's 200-register limit)
  DH.onJob = B.Signal.new()
  -- something here is moving the body: the ragebot, the void, the cash round, or a quick errand
  -- to the shop (dahood_supply.lua: armour, a mask, food)
  local function moving() return DH.on or DH.hiding or DH.farming == true or DH.errand == true or DH.strafing == true end
  -- (the flight has the body: dahood_fly.lua)
  local function flying()
    local state = B.Flight and B.Flight.state
    return state == "flying" or state == "landing" or state == "charging"
  end

  local map = {}
  for id, default in pairs({ on = false, hide = false, part = "torso", stance = "blink", hover = "above", radius = 6, jitter = true, spin = true, lead = SEEN_LATE, predict = "auto",
    voidFar = 40000, voidJitter = 6000, voidHigh = VOID_FLOOR, spam = false, spamAt = 0.45, spamVoid = 0.15,
    arrive = ARRIVE, seen = 0.05, shieldLead = 0.1, margin = RATE_MARGIN, switchWait = SWITCH_GAP, stomp = true, stompUp = 3.5, stompEvery = STOMP_MISS,
    autoGuns = true, autoAmmo = true, autoArmor = true, armorBelow = 100, bait = true, flak = true, lure = true, ambush = true,
    motion = "jitter", motionSpeed = 6, motionSize = 4, wait = "void", cloud = 150, mags = 3, reloadBelow = 100, view = "auto", hudStatus = true, hudFeed = true,
    hudHits = true, tracers = true, tracerLife = 0.35, fire = "fastest", finish = "above", ghost = true, ghostSpeed = 24, ghostAlpha = 0, ghostReturn = "ghost", ghostFly = false, ghostMatch = true,
    tint = false, guns = { "[Rifle]", "[AUG]" }, tracerColor = Color3.fromRGB(255, 45, 45), tintColor = Color3.fromRGB(255, 120, 120),
    speed = false, speedValue = 60, speedWalls = true, jump = false, jumpValue = 75, airJump = false, place = "", frenzy = true,
    voidRoam = true, back = false, cross = true, pounce = true, padTrap = true,
    -- the targeting of 2026-10-15: who goes first and how, salvos, strafes
    priority = "smart", stick = true, threatWeight = 1, spreadWeight = 1.5, salvo = true, salvoWait = SALVO_WAIT, pipeline = true,
    leadBase = LEAD_BASE, leadMult = 2, strafeHeight = 14, strafeSpeed = 1.2, strafeRandom = 0.35, strafeWave = 8,
    cycle = false, cycleEvery = 3, cycleKinds = { "swarm", "orbit", "above" }, facing = "random", yawSpeed = 3, yawOffset = 0,
    hudTargets = true, desync = false, preset = "crowd", smartReload = true, walls = true, noclip = true, bunker = true, flakOpen = true, exposeMax = 0,
    markBy = "either", markRadius = 90, camGlide = 60, camCut = 90, shopSafe = 0 }) do
    Config.define("dahood." .. id, default)
    map[id] = "dahood." .. id
  end
  -- never armed by a saved setting: these two move the character the moment they are on
  if Config.get("dahood.on") then Config.set("dahood.on", false) end
  if Config.get("dahood.hide") then Config.set("dahood.hide", false) end
  O = Config.mirror(map, function(key, value)
    if key == "margin" then DH.rate.margin = value elseif key == "switchWait" then DH.rate.gap = value end
  end)
  DH.rate.margin, DH.rate.gap = O.margin, O.switchWait
  DH.options = O

  local function mainEvent()
    if not (event and event.Parent) then event = S.ReplicatedStorage:FindFirstChild("MainEvent") end
    return event
  end
  local function effectsOf(character) return character and character:FindFirstChild("BodyEffects") end
  local function dataFolder() return LP:FindFirstChild("DataFolder") end
  local function cash()
    local data = dataFolder()
    local value = data and data:FindFirstChild("Currency")
    return value and tonumber(value.Value) or 0
  end
  local function reserve(gun)
    local data = dataFolder()
    local inventory = data and data:FindFirstChild("Inventory")
    local value = inventory and inventory:FindFirstChild(gun)
    return value and tonumber(value.Value) or 0
  end
  local function armorOf(character)
    local effects = effectsOf(character)
    local value = effects and effects:FindFirstChild("Armor")
    return value and tonumber(value.Value) or 0
  end
  local function myTool(name)
    local character = B.character()
    local tool = character and character:FindFirstChild(name)
    if tool and tool:IsA("Tool") then return tool, true end
    local pack = LP:FindFirstChildOfClass("Backpack")
    tool = pack and pack:FindFirstChild(name)
    if tool and tool:IsA("Tool") then return tool, false end
    return nil, false
  end
  DH.cash, DH.reserve, DH.tool = cash, reserve, myTool
  -- how long the server has needed here before it takes a shot from a new place
  local function lag() return DH.lag or LAG end
  -- After a hop of under a hundred studs the server has the body sooner than after a long one:
  -- measured within minutes of each other, 0.05 to 0.13 s against 0.09 to 0.18. The wait learned
  -- from long hops, kept inside what short ones were seen to take, and a little over.
  local function lagNear() return math.clamp(lag() - 0.02, 0.13, 0.2) + NEAR_SPARE end
  local function ping()
    local ok, value = pcall(function() return LP:GetNetworkPing() end)
    return ok and type(value) == "number" and value or 0.05
  end
  local function serverNow()
    local ok, value = pcall(function() return workspace:GetServerTimeNow() end)
    return ok and value or os.time()
  end
  -- How far ahead of what is drawn a hit is claimed. What is drawn of a player has come down to this
  -- client and been held back to be drawn smoothly; the claim then has to go up. Both trips are this
  -- client's own (the target's own trip is in what is drawn and in what the server has alike), so
  -- the lead is a fixed part and this client's round trip. Or the figure that is set by hand.
  local function leadNow()
    if O.predict == "manual" then return O.lead end
    -- (by hand, the same two parts: a fixed one and so many times the ping)
    if O.predict == "custom" then return math.max(O.leadBase + O.leadMult * ping(), 0) end
    return LEAD_BASE + 2 * ping()
  end
  DH.lead = leadNow
  -- How far ahead of what is drawn a falling body is taken to be, for the stomp: what is drawn of it
  -- is old by the trip down and the time it is held back, and where the server has this body is old
  -- by the trip up and the time between its looks.
  local function airLead() return AIR_BASE + 2 * ping() end
  DH.airLead = airLead
  -- and of that, how old what is drawn of it is
  local function airSeen() return airLead() - AIR_MINE end

  -- ---------------------------------------------------------------- what is on screen
  local function setStatus(text)
    if DH.status == text then return end
    DH.status = text
    if statusLabel then
      statusLabel.Text = text or ""
      statusLabel.Visible = text ~= nil and O.hudStatus and moving()
    end
    onStatus:fire(text)
  end
  local function feed(text, kind)
    if not (feedFrame and O.hudFeed) then return end
    DH.feedCount = (DH.feedCount or 0) + 1
    local row = UI.frame(feedFrame, { Name = kind or "Kill", Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = DH.feedCount,
      BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.45 })
    UI.frame(row, { Name = "Bar", Size = UDim2.new(0, 3, 1, 0), BackgroundTransparency = 0, Theme = { BackgroundColor3 = "accent" } })
    local label = UI.new("TextLabel", { Name = "Text", BackgroundTransparency = 1, Position = UDim2.fromOffset(11, 0), Size = UDim2.fromOffset(0, 20),
      AutomaticSize = Enum.AutomaticSize.X, FontFace = B.F.mono500, TextSize = 12, Text = text .. "   ", TextColor3 = Color3.new(1, 1, 1),
      TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
    local rows = feedFrame:GetChildren()
    local count = 0
    for _, child in ipairs(rows) do if child:IsA("Frame") then count += 1 end end
    if count > 6 then
      for _, child in ipairs(rows) do
        if child:IsA("Frame") then child:Destroy(); break end
      end
    end
    task.delay(7, function()
      if not (B.alive and row.Parent) then return end
      Motion.tween(0.5, Motion.ease.linear, function(p)
        if row.Parent then row.BackgroundTransparency = 0.45 + 0.55 * p; label.TextTransparency = p end
      end, function() if row.Parent then row:Destroy() end end)
    end)
  end
  local function tracer(from, to)
    if not (folder and folder.Parent) then return end
    local length = (to - from).Magnitude
    if length < 0.05 then return end
    local beam = Instance.new("Part")
    beam.Name = "Tracer"
    beam.Anchored, beam.CanCollide, beam.CanQuery, beam.CanTouch, beam.CastShadow = true, false, false, false, false
    beam.Material = Enum.Material.Neon
    beam.Color = O.tracerColor
    beam.Size = Vector3.new(0.09, 0.09, length)
    beam.CFrame = CFrame.lookAt((from + to) * 0.5, to)
    beam.Parent = folder
    Motion.tween(math.max(O.tracerLife, 0.05), Motion.ease.linear, function(p)
      if beam.Parent then beam.Transparency = 0.15 + 0.85 * p end
    end, function() beam:Destroy() end)
  end
  local function paintTint()
    if not tint then return end
    tint.Enabled = O.tint and DH.on
    tint.TintColor = O.tintColor
  end

  -- ---------------------------------------------------------------- where the body is
  -- (PhysicsRepRootPart is never written. It used to be pointed at the knocked body for the stomp,
  -- because it was asked for. Measured 2026-10-24 with the other account watching, frame by frame:
  -- with it bound, the server kept this body standing at the stomp spot for 5.7 and 5.8 s after
  -- the stomp, while this client had it in the void (the other screen showed it frozen there, and
  -- anyone could have shot it); without it, the void showed there 0.2 s after the stomp.)
  -- modes: "void", "spot" (a fixed place, facing `look` if one is given), "strike" (at a player, to shoot), "stomp" (on a player)
  local function pin(mode, subject, look)
    local onPlayer = mode == "strike" or mode == "stomp"
    if pinned.mode == mode and (not onPlayer or pinned.target == subject) and (mode ~= "spot" or pinned.spot == subject) then
      if mode == "spot" then pinned.look = look end
      return
    end
    pinned.mode = mode
    pinned.look = mode == "spot" and look or nil
    pinned.spot = mode == "spot" and subject or nil
    pinned.target = onPlayer and subject or nil
    pinned.air = nil
    if not onPlayer then over, overAt = nil, nil end
  end
  local function voidPoint()
    local far, jitter = O.voidFar, math.max(O.voidJitter, 500)      -- never one spot: a new place every frame
    -- Roaming, it is a new way off the map every frame as well: right round it, as far out as is set,
    -- so two frames running are up to twice that apart. Nothing can come to where it was: a hit has
    -- to be claimed within 22 studs of where the server has the body for a moment, and it has it
    -- somewhere else every time it looks.
    local turn = O.voidRoam and math.random() * math.pi * 2 or angle
    if O.padTrap and DH.on and DH.padSide then turn = DH.padSide + (math.random() - 0.5) * math.pi * 0.5 end      -- (side.padHome)
    return Vector3.new(math.cos(turn) * far + (math.random() * 2 - 1) * jitter, math.max(O.voidHigh, VOID_FLOOR) + math.random() * jitter, math.sin(turn) * far + (math.random() * 2 - 1) * jitter)
  end
  -- Between strikes. The void is far from the map. The cloud is around whoever is being worked on: a
  -- new place every frame, anywhere inside it. The cyclone is a ring round them, five turns a second,
  -- rising and falling. Neither is ever in one place long enough to be hit: a hit has to be within 22
  -- studs of where the server has had the body for a moment, and it has it somewhere else every frame.
  -- Hidden without the ragebot running, it is always the far void.
  local function waitPoint(dt)
    local kind = DH.on and O.wait or "void"
    if kind == "void" then return voidPoint() end
    local player = DH.target or lastTarget
    local character = player and player.Parent and player.Character
    local torso = character and character.Parent and torsoOf(character)
    local centre = torso and torso.Position or cloudAt or (home and home.Position)
    if not centre then return voidPoint() end
    cloudAt = centre
    local reach = math.clamp(O.cloud, 40, 5000)
    if kind == "cyclone" then
      swirl += (dt or 1 / 60) * math.pi * 10
      local rise = 0.5 + 0.5 * math.sin(swirl * 0.13)
      return centre + Vector3.new(math.cos(swirl) * reach, 12 + rise * reach * 0.6, math.sin(swirl) * reach)
    end
    local yaw, pitch = math.random() * math.pi * 2, math.rad(5 + math.random() * 80)
    local flat = math.cos(pitch)
    return centre + Vector3.new(flat * math.cos(yaw), math.sin(pitch), flat * math.sin(yaw)) * (reach * (0.35 + 0.65 * math.random()))
  end
  -- How the body moves about its place while it is at a target. Whatever the pattern and however
  -- fast, it stays within WOBBLE of the place: the server takes a shot from within 17 studs of where
  -- it has the body, so all of this is one place to it and nothing has to be waited for again.
  local function wobble(now)
    local size = math.clamp(O.motionSize, 0.5, WOBBLE)
    local turn = now * math.pi * 2 * O.motionSpeed
    local kind = O.motion
    if kind == "orbit" then
      return Vector3.new(math.cos(turn), 0, math.sin(turn)) * size
    elseif kind == "spiral" then
      return Vector3.new(math.cos(turn) * size * 0.82, math.sin(turn * 0.31) * size * 0.57, math.sin(turn) * size * 0.82)
    elseif kind == "flicker" then
      local corner = math.floor(now * O.motionSpeed * 4) % 4
      local angle = corner * math.pi / 2 + 0.6
      return Vector3.new(math.cos(angle) * size * 0.9, (corner % 2 == 0 and 0.43 or -0.43) * size, math.sin(angle) * size * 0.9)
    elseif kind == "ball" then
      local yaw, pitch = math.random() * math.pi * 2, math.asin(math.random() * 2 - 1)
      return Vector3.new(math.cos(pitch) * math.cos(yaw), math.sin(pitch), math.cos(pitch) * math.sin(yaw)) * size
    end
    return Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * (size * 1.15)
  end
  -- For how long the body has been moving in one piece: since its place last hopped. The server
  -- takes nothing from a new place for a moment after a hop; a swing about the place, a walk after a
  -- target or a flight alongside one (495 studs a second was ridden) never starts that wait again.
  local function settledFor(now)
    if #trail == 0 then return 0 end
    return now - math.max(hopAt, trail[1][1])
  end
  DH.settledFor = settledFor
  -- Has the body been straight over this point, near enough to stomp, for the last `seconds`? A
  -- stomp is judged from where the server has had the body, so every place it has been lately has
  -- to do: one that misses keeps the next from counting for half a second.
  -- For a body that falls (`lead`), each place the body has been is held against where the other
  -- was by the time the server had this one there: what is drawn of it now, taken back along its fall.
  local function bodyAt(ahead, now)
    local after = ahead + (now - fall.time)
    local velocity = fall.velocity
    return fall.at + Vector3.new(velocity.X * after, velocity.Y * after - 0.5 * workspace.Gravity * after * after, velocity.Z * after)
  end
  -- The middle of a knocked body, by weight: every part but the root, which the server holds where it
  -- stood. (All of one stuff, so a part weighs as its size.)
  local function middle(character, torso)
    local sum, weight = Vector3.new(0, 0, 0), 0
    for _, part in ipairs(character:GetChildren()) do
      if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
        local size = part.Size
        local mass = size.X * size.Y * size.Z
        sum += part.Position * mass
        weight += mass
      end
    end
    return weight > 0 and sum / weight or torso.Position
  end
  -- Where that middle is and how it is moving, kept a frame at a time. Sideways its speed is read off
  -- where it has been over the last tenth of a second and more; downwards the torso reports it truly
  -- (it matched the fall drawn, stud for stud). A middle that is suddenly somewhere else has shown
  -- away from its root: its path starts again there. So it does when the body is first seen to
  -- fall: whatever way it drifts, it has been drifting since then and not before.
  local function follow(character, torso, now)
    if fall.character ~= character then fall.character, fall.path, fall.sinking = character, {}, false end
    local at = middle(character, torso)
    local path = fall.path
    local before = path[#path]
    if before then
      local step = at - before[2]
      if Vector3.new(step.X, 0, step.Z).Magnitude > 0.5 + 60 * (now - before[1]) then
        table.clear(path)
        fall.sinking = false
      end
    end
    if not fall.sinking and torso.AssemblyLinearVelocity.Y < -2 then
      fall.sinking = true
      table.clear(path)
    end
    path[#path + 1] = { now, at }
    while #path > 1 and now - path[1][1] > AIR_LOOK do table.remove(path, 1) end
    -- Sideways, the line through where it has been (least squares). What is drawn of a body knocked
    -- in flight is uneven: its middle was seen up to a stud either side of the straight line it
    -- kept to at 12 to 16 studs a second, so neither its last place nor any two of its places say
    -- where it is going. The line does, and where the line is now is taken for where it is.
    local drift = Vector3.new(0, 0, 0)
    local count = #path
    if count >= 4 and now - path[1][1] >= 0.08 then
      local st, sx, sz, stt, stx, stz = 0, 0, 0, 0, 0, 0
      for _, sample in ipairs(path) do
        local t, place = sample[1] - now, sample[2]
        st += t; sx += place.X; sz += place.Z
        stt += t * t; stx += t * place.X; stz += t * place.Z
      end
      local spread = count * stt - st * st
      if spread > 1e-9 then
        drift = Vector3.new((count * stx - st * sx) / spread, 0, (count * stz - st * sz) / spread)
        at = Vector3.new((sx - drift.X * st) / count, at.Y, (sz - drift.Z * st) / count)
      end
    end
    fall.at, fall.velocity, fall.time = at, Vector3.new(drift.X, torso.AssemblyLinearVelocity.Y, drift.Z), now
  end
  local function stoodOver(torso, seconds, now, lead)
    if #trail == 0 or now - trail[1][1] < seconds then return false end
    local point = torso.Position
    for index = #trail, 1, -1 do
      local sample = trail[index]
      local age = now - sample[1]
      if age > seconds then break end
      local off = sample[2] - (lead and bodyAt(lead - age, now) or point)
      if Vector3.new(off.X, 0, off.Z).Magnitude > (lead and AIR_FLAT or OVER_SLACK) then return false end
      if lead then
        if math.abs(off.Y - AIR_UP) > AIR_SLACK then return false end
      elseif off.Y <= 1.5 or off.Y > STOMP_UP + 1 then
        return false
      end
    end
    return true
  end
  local function clearLine(from, to, params) return workspace:Raycast(from, to - from, params) == nil end
  -- Who is carrying a knocked body, and whether it is being carried at all. The game hangs a
  -- GRABBING_CONSTRAINT in a body that has been picked up, and the BodyEffects.Grabbed of whoever
  -- carries it points at that body.
  local function carrierOf(character)
    if not (character and character:FindFirstChild("GRABBING_CONSTRAINT")) then return nil, false end
    for _, player in ipairs(Players:GetPlayers()) do
      local theirs = player.Character
      local effects = theirs and theirs ~= character and effectsOf(theirs)
      local grabbed = effects and effects:FindFirstChild("Grabbed")
      if grabbed and grabbed.Value == character then return player, true end
    end
    return nil, true
  end
  DH.carrierOf = carrierOf
  -- the body a player is carrying, if any
  local function loadOf(character)
    local effects = effectsOf(character)
    local grabbed = effects and effects:FindFirstChild("Grabbed")
    local load = grabbed and grabbed.Value
    return typeof(load) == "Instance" and load.Parent ~= nil and load or nil
  end
  -- Marked, or lately seen carrying off someone who is; or one that another file says is a target
  -- (everyone, whoever is near, whoever has hurt this body), unless it says that one is spared.
  local function wanted(player, now)
    -- a job (Bring, a bounty, a shot from far) is about one player: only that one, while it lasts
    local job = DH.job
    if job then return player == job.player end
    if DH.marked[player.UserId] then return true end
    local since = hunted[player.UserId]
    if since ~= nil and now - since < HUNT_KEEP then return true end
    if #DH.wants == 0 then return false end
    for _, spare in ipairs(DH.spares) do
      if spare(player) then return false end
    end
    for _, want in ipairs(DH.wants) do
      if want(player, now) then return true end
    end
    return false
  end
  DH.wanted = wanted
  -- true when something besides marks can make a player a target (see dahood_who.lua)
  function DH.hunting()
    for _, on in ipairs(DH.huntingAlso or {}) do
      if on() then return true end
    end
    return false
  end
  -- off the map: farther from where the body stood than anyone walks or flies about a fight
  local function offMap(position)
    if not home then return false end
    local away = position - home.Position
    return away.Y > LURE_DEEP or away.Y < -LURE_UNDER or Vector3.new(away.X, 0, away.Z).Magnitude > LURE_FAR
  end
  DH.offMap = offMap
  local function ignoring(character)
    local ignore = { B.character(), character, folder }
    -- (a body it is carrying is not in the way of a shot at it)
    local load = loadOf(character)
    if load then ignore[#ignore + 1] = load end
    local ignored = workspace:FindFirstChild("Ignored")
    if ignored then ignore[#ignore + 1] = ignored end
    strict.FilterDescendantsInstances = ignore
  end
  -- Where a shot may be said to come from. The server keeps one place for the body, a moment old,
  -- and takes an origin within 17 studs of it; nothing else is asked of the body. Measured: riding
  -- with a target at 258 and 495 studs a second, the place it had was where the body was 0.06 to
  -- 0.12 s before; after a hop it was the old place for 0.04 to 0.08 s more (a shot sent in the
  -- frame of a 57-stud hop was taken from the old place, 3 of 3) and the new one from 0.05 to 0.12
  -- s on, 0.10 to 0.16 for a hop of hundreds of studs. So a shot is said to come from every
  -- different place the body has lately been that reaches the hit with a clear line. One of them is
  -- the place the server has; a claim from any other is refused and costs nothing. Measured with a
  -- body somewhere new every few frames, never within 45 studs of the last three places: exactly
  -- one claim was taken in 18 attempts of 24, and never two.
  -- Returns the places, newest first, and whether one of them has been held long enough for the
  -- server to have it (until then a try is only thrown away, and the next has to wait its turn).
  local function muzzles(handle, now, hit, range)
    local root = B.root()
    if not root then return {}, false end
    -- (the hand is a few studs from the root; a figure that is not is a frame out of date)
    local grip = handle.Position - root.Position
    if grip.Magnitude > 8 then grip = Vector3.new(0, 0, 0) end
    local ripeAt = math.max(O.arrive, lag() - RETRY)
    local oldest = math.max(0.3, lag() + 0.15, ripeAt + 0.05)
    local out, ripe = {}, false
    for index = #trail, 1, -1 do
      local sample = trail[index]
      local age = now - sample[1]
      if age > oldest then break end
      local origin = sample[2] + grip
      local known = false
      for _, other in ipairs(out) do
        if (other - origin).Magnitude < APART then known = true; break end
      end
      if not known and #out < CLAIMS and (origin - hit).Magnitude <= range and clearLine(origin, hit, strict) then
        out[#out + 1] = origin
        known = true
      end
      if known and age >= ripeAt then ripe = true end
    end
    return out, ripe
  end
  -- Of the places the body has lately been, the ones the server may have it at this moment: where
  -- it was as long ago as the server is behind, give or take a twentieth of a second. For a body
  -- that is in a swarm and has only a few claims to spend on where it shoots from.
  local function lagged(handle, now, hit, range)
    local root = B.root()
    if not root then return {} end
    local grip = handle.Position - root.Position
    if grip.Magnitude > 8 then grip = Vector3.new(0, 0, 0) end
    local out = {}
    for _, ago in ipairs({ lag(), lag() + 0.05, lag() - 0.05 }) do
      for index = #trail, 1, -1 do
        local sample = trail[index]
        if now - sample[1] >= ago then
          local from, known = sample[2] + grip, false
          for _, other in ipairs(out) do
            if (other - from).Magnitude < APART then known = true; break end
          end
          if not known and (from - hit).Magnitude <= range and clearLine(from, hit, strict) then out[#out + 1] = from end
          break
        end
      end
    end
    return out
  end
  -- Where a hit is claimed. One point for a target that is still or slow. The place the server has
  -- for a target is as old as the one it has for the shooter, give or take a twentieth of a second:
  -- for one that flies that is more than the 22 studs of slack, so three points along its path (or
  -- five), of which the server can take one.
  local function marks(hit, seen)
    local speed = seen.present and seen.kind == "moving" and seen.velocity.Magnitude or 0
    if speed * 0.1 <= HIT_SLACK then return { hit } end
    local step = seen.velocity.Unit * MARK_APART
    if speed * 0.1 <= HIT_SLACK + MARK_APART then return { hit, hit + step, hit - step } end
    return { hit, hit + step, hit - step, hit + step * 2, hit - step * 2 }
  end
  -- Places the body may be while it shoots, each with a clear line to what is shot at.
  --   above:  a column straight over the target, so a stomp can follow from the same place
  --   around: anywhere above the horizon at the distance asked for
  --   circle: the next place round a ring about the target, stay after stay
  --   behind: at its back
  --   random: one of those, a different one each stay
  -- Never farther than the guns reach. Where the asked-for place has no clear line (a ceiling, a
  -- wall), it is looked for around, and then farther out, up to what the guns reach. Lines are
  -- checked against everything first, then against what the game's own wall check counts (the map's
  -- solid parts) if that leaves nothing.
  -- One place of a swarm, by its kind: all over a ball about them from half way out (swarm), a cap
  -- overhead (above), the shell at that distance (around), a band round them (circle), a fan at
  -- their back (behind).
  local function swarmPlace(far, kind, back, ahead)
    local yaw, pitch, out = math.random() * math.pi * 2, math.rad(8 + math.random() * 76), 0.55 + 0.45 * math.random()
    if kind == "above" then
      pitch, out = math.rad(32 + math.random() * 56), 0.6 + 0.4 * math.random()
    elseif kind == "around" then
      out = 0.86 + 0.14 * math.random()
    elseif kind == "circle" then
      pitch, out = math.rad(5 + math.random() * 30), 0.8 + 0.2 * math.random()
      if ahead then yaw = ahead + (math.random() - 0.5) * 1.1 end          -- on round the band from where it is
    elseif kind == "behind" then
      yaw, pitch, out = (back or 0) + (math.random() - 0.5) * 3.4, math.rad(8 + math.random() * 58), 0.55 + 0.45 * math.random()
    elseif kind == "lure" then
      -- anywhere in an upright can: LURE_BALL out, `far` up and down
      local out = LURE_BALL * math.sqrt(math.random())
      return Vector3.new(out * math.cos(yaw), (math.random() * 2 - 1) * far, out * math.sin(yaw))
    end
    local flat = math.cos(pitch)
    return Vector3.new(flat * math.cos(yaw), math.sin(pitch), flat * math.sin(yaw)) * (far * out)
  end
  -- (`side` holds what was added to the cycle from 2026-10-14 evening on: start() is at Luau's 200 locals)
  -- indoors: per player, when it was last found where only a place close by sees it; blind: when nothing had a line to it
  -- kindNow: the kind of place this stay is made from, when it is not simply From (Adaptive, Cycle)
  local side = { indoors = setmetatable({}, { __mode = "k" }), blind = setmetatable({}, { __mode = "k" }), seen = setmetatable({}, { __mode = "k" }),
    crossings = {}, kindNow = nil, strafe = { phase = 0, turn = 1, at = 0, flipAt = 0, last = nil, swing = 1 },
    -- the body's parts made not to collide while it works (made solid again when it stops). Strong:
    -- a weak-keyed table of Instances loses entries while the parts still exist.
    unclipped = {} }
  -- Is a stay made as a swarm? The Swarm always, and with Frenzy on every other kind too: the same
  -- hopping from place to place, in the shape of that kind. Not a strafe (a path of its own), and not
  -- what Adaptive picked: that is a swarm only when it picked one.
  local function swarms()
    local kind = side.kindNow or O.hover
    if kind == "swarm" then return true end
    if STRAFES[kind] or side.adaptive then return false end
    return O.frenzy
  end
  -- How much sooner than its shield ends a target is gone to. A swarm waits about it unseen; a body
  -- that has to stand close over one indoors does not (live, before this: a second over a shielded
  -- target in the armor shop, every respawn).
  function side.early(player, now)
    if not swarms() then return 0 end
    local at = player and side.indoors[player]
    if at and now - at < INDOOR_KEEP then return 0 end
    return SWARM_EARLY
  end
  -- How fast round its path a strafe turns: Speed (turns a second), held down so that no part of any
  -- of these paths is faster than STRAFE_FAST (a figure of eight is the fastest of them, 1.45 times
  -- the ring at the same rate).
  function side.strafeRate(radius) return math.min(O.strafeSpeed * math.pi * 2, STRAFE_FAST / (math.max(radius, 1) * 1.45)) end
  -- Where on its path a strafe is, `a` radians round: about the target at `radius`, Height over it.
  function side.strafeOffset(kind, a, radius)
    local height = O.strafeHeight
    if kind == "spiral" then
      local r = radius * (0.6 + 0.4 * math.sin(a * 0.31))
      return Vector3.new(math.cos(a) * r, height + math.sin(a * 0.5) * radius * 0.25, math.sin(a) * r)
    elseif kind == "helix" then
      return Vector3.new(math.cos(a) * radius, height + (0.5 + 0.5 * math.sin(a * 0.4)) * radius * 0.6, math.sin(a) * radius)
    elseif kind == "figure8" then
      return Vector3.new(math.sin(a) * radius, height, math.sin(a) * math.cos(a) * radius)
    elseif kind == "wave" then
      return Vector3.new(math.cos(a) * radius, height + math.sin(a * 3) * O.strafeWave, math.sin(a) * radius)
    end
    return Vector3.new(math.cos(a) * radius, height, math.sin(a) * radius)
  end
  -- One frame along it. Randomness turns it back the other way now and then, and swings it in and
  -- out a little: a path that is carried on round is one a resolver can follow (this hub's own
  -- carries a turn on round to a third of a stud). Nothing here is ever a hop: the way back is the
  -- way it came, and the swing is eased in.
  function side.strafeStep(kind, centre, radius, now, dt)
    local s = side.strafe
    if s.kind ~= kind then s.kind, s.phase, s.size, s.swing = kind, math.random() * math.pi * 2, 1, 1 end
    local frame = math.clamp(dt or 1 / 60, 0, 0.05)
    if now >= s.flipAt then
      if math.random() < O.strafeRandom then s.turn = -s.turn end
      s.swing = 1 + (math.random() * 2 - 1) * O.strafeRandom * 0.35
      s.flipAt = now + 0.25 + math.random() * 0.55
    end
    s.size += (s.swing - s.size) * math.min(frame * 3, 1)
    local size = radius * s.size
    -- (the angle is gone on by what this frame's rate gives: turned up or down, it never jumps)
    local step = frame * side.strafeRate(size) * s.turn
    local at = s.phase + step
    -- (a place on it with no clear line is gone past, half a frame's turn at a time)
    for extra = 0, 4 do
      local angle = at + extra * step * 0.5
      local offset = side.strafeOffset(kind, angle, size)
      if clearLine(centre + offset, centre, strict) then
        s.phase, s.last = angle, offset
        return offset
      end
    end
    s.phase = at
    return s.last or side.strafeOffset(kind, at, size)
  end
  -- The kind of place a stay is made from. Cycle goes round the kinds it is given, Every seconds.
  -- Adaptive picks for the target: one with a gun out (or that hops about) is gone at in a swarm,
  -- one that flies is ridden round, and one that has nothing in its hand is shot from straight over
  -- it, where the stomp follows at once.
  function side.pick(player, seen, now)
    side.kindNow, side.adaptive = nil, nil
    local kind = O.hover
    if O.cycle and #O.cycleKinds > 0 then kind = O.cycleKinds[math.floor(now / math.max(O.cycleEvery, 0.2)) % #O.cycleKinds + 1] end
    if kind == "adaptive" then
      side.adaptive = true
      local fast = seen.present and seen.kind == "moving" and seen.velocity.Magnitude > FOLLOW
      kind = (side.threat(player, now) >= 0.25 or DH.shifty(stays[player], now) ~= nil) and "swarm" or (fast and "around") or "above"
    end
    if kind ~= O.hover then side.kindNow = kind end
  end
  -- One inside a wall (or behind one that every place is on the wrong side of). A hit is taken up to
  -- 22 studs from where the server has the part, and the line the server looks at is the one from
  -- the shooter to where the hit is CLAIMED, not to the part. Measured on 2026-10-15, the second
  -- account held inside a solid wall 7 studs thick with its collisions off: a Rifle shot claimed at
  -- its head was refused (the wall was in the way); one claimed 10 studs from its head, just out of
  -- the wall's face, was taken and knocked it; a Double-Barrel shell the same way knocked it in 0.05 s.
  -- So a point near it out in the open is looked for (nearest first, and up before down), one a line
  -- from outside reaches both ways (a ray does not see the part it starts in: a point inside the wall
  -- has a clear line out of it, and none in), and the shot is claimed there.
  side.EDGE = { from = { 6, 11, 16 }, probe = 30, ways = {} }
  for _, way in ipairs({ { 0, 1, 0 }, { 1, 0, 0 }, { -1, 0, 0 }, { 0, 0, 1 }, { 0, 0, -1 }, { 1, 1, 1 }, { -1, 1, 1 }, { 1, 1, -1 }, { -1, 1, -1 },
    { 1, -1, 1 }, { -1, -1, 1 }, { 1, -1, -1 }, { -1, -1, -1 }, { 0, -1, 0 } }) do
    side.EDGE.ways[#side.EDGE.ways + 1] = Vector3.new(way[1], way[2], way[3]).Unit
  end
  function side.edge(character, aimPart)
    ignoring(character)
    local from = aimPart.Position
    for _, far in ipairs(side.EDGE.from) do
      for _, way in ipairs(side.EDGE.ways) do
        local point = from + way * far
        for index = 1, 6 do
          local probe = point + side.EDGE.ways[index] * side.EDGE.probe
          if clearLine(probe, point, strict) and clearLine(point, probe, strict) then return point end
        end
      end
    end
    return nil
  end
  -- of the places found for such a point, only those it sees back as well: one inside the wall sees out of it
  function side.openOnly(centre, point)
    local kept = {}
    for _, offset in ipairs(pool.list) do
      if clearLine(point, centre + offset, strict) then kept[#kept + 1] = offset end
    end
    pool.list = kept
    if #kept == 0 then pool.blind, pool.column, pool.swarm = true, false, false end
  end
  -- Places inside the map's blocks from which `aimAt` has a clear line, nearest it first, as offsets
  -- from `centre` (see BUNKER_LOOK). A block the target is inside itself is not one: from in there it
  -- has a clear line out to the body as well.
  function side.bunker(character, centre, aimAt, reach)
    local world = workspace:FindFirstChild("MAP")
    if not world then return {} end
    if not side.overlap then
      side.overlap = OverlapParams.new()
      side.overlap.FilterType = Enum.RaycastFilterType.Include
    end
    ignoring(character)
    side.overlap.FilterDescendantsInstances = { world }
    local look = math.min(reach, BUNKER_LOOK)
    local parts = workspace:GetPartBoundsInBox(CFrame.new(aimAt), Vector3.new(look * 2, look * 2, look * 2), side.overlap)
    local blocks = {}
    for _, part in ipairs(parts) do
      local size = part.Size
      if part.ClassName == "Part" and part.Shape == Enum.PartType.Block and part.CanCollide and part.CanQuery and part.CFrame.UpVector.Y > 0.99
        and size.X >= BUNKER_SIDE * 2 + 0.2 and size.Z >= BUNKER_SIDE * 2 + 0.2 and size.Y >= BUNKER_UP + BUNKER_DOWN + 0.2 then
        local rel = part.CFrame:PointToObjectSpace(aimAt)
        local half = size / 2
        local inner = Vector3.new(half.X - BUNKER_SIDE, 0, half.Z - BUNKER_SIDE)
        local low, high = -half.Y + BUNKER_DOWN, half.Y - BUNKER_UP
        if not (math.abs(rel.X) < half.X and math.abs(rel.Y) < half.Y and math.abs(rel.Z) < half.Z) then
          -- the place in it nearest the target
          local near = Vector3.new(math.clamp(rel.X, -inner.X, inner.X), math.clamp(rel.Y, low, high), math.clamp(rel.Z, -inner.Z, inner.Z))
          local at = part.CFrame:PointToWorldSpace(near)
          local far = (at - aimAt).Magnitude
          if far <= look then blocks[#blocks + 1] = { part = part, at = at, far = far, inner = inner, low = low, high = high } end
        end
      end
    end
    table.sort(blocks, function(a, b) return a.far < b.far end)
    local found = {}
    for index = 1, math.min(#blocks, BUNKER_PARTS) do
      local block = blocks[index]
      -- the nearest place, then a few more about it in the same block
      for try = 0, 3 do
        local at = block.at
        if try > 0 then
          local rel = block.part.CFrame:PointToObjectSpace(block.at) + Vector3.new((math.random() * 2 - 1) * 6, (math.random() * 2 - 1) * 3, (math.random() * 2 - 1) * 6)
          at = block.part.CFrame:PointToWorldSpace(Vector3.new(math.clamp(rel.X, -block.inner.X, block.inner.X), math.clamp(rel.Y, block.low, block.high), math.clamp(rel.Z, -block.inner.Z, block.inner.Z)))
        end
        if (at - aimAt).Magnitude <= reach - 1 and clearLine(at, aimAt, strict) and not clearLine(aimAt, at, strict) then
          found[#found + 1] = at - centre
          if #found >= 16 then return found end
          break
        end
      end
    end
    return found
  end
  -- A point the line from `from` reaches, on the way from `point` to `from`: just out of the wall
  -- `point` is in (or behind), on this side of it. A hit claimed there counts as one at `point` as
  -- long as the target is within 22 studs of it (see side.edge). Nil if none within 16 studs.
  side.TOWARD = { 2.5, 5, 8, 12, 16 }
  function side.toward(from, point, range)
    local way = from - point
    if way.Magnitude < 1 then return nil end
    way = way.Unit
    for _, far in ipairs(side.TOWARD) do
      local at = point + way * far
      if (from - at).Magnitude <= range and clearLine(from, at, strict) then return at end
    end
    return nil
  end
  -- Where the body has been seen lately (out of the void), and of the places found inside walls the
  -- one farthest from all of them, if one is BUNKER_APART off; else the nearest the target.
  side.shown = {}
  function side.showed(position, now)
    local last = side.shown[#side.shown]
    if last and (last[2] - position).Magnitude < 4 and now - last[1] < 0.5 then return end
    side.shown[#side.shown + 1] = { now, position }
    while #side.shown > 0 and (now - side.shown[1][1] > BUNKER_MEMORY or #side.shown > 120) do table.remove(side.shown, 1) end
  end
  function side.fresh(centre, list, now)
    local best, bestGap
    for _, offset in ipairs(list) do
      local gap = math.huge
      for _, old in ipairs(side.shown) do
        if now - old[1] <= BUNKER_MEMORY then gap = math.min(gap, (old[2] - (centre + offset)).Magnitude) end
      end
      if gap >= BUNKER_APART then return offset end
      if not bestGap or gap > bestGap then best, bestGap = offset, gap end
    end
    return best or list[1]
  end
  side.rejoin = {}
  -- a place inside a wall in reach of a shop pad (they do not move: looked for once a pad)
  side.covers = setmetatable({}, { __mode = "k" })
  function side.padCover(pad, head)
    if side.covers[pad] == nil then
      local me = B.character()
      if not me then return nil end
      side.covers[pad] = side.bunker(me, head.Position, head.Position, SHOP_REACH - 1)[1] or false
    end
    return side.covers[pad] or nil
  end
  -- What one shot of a gun is worth against a body: 1 when it knocks it, a half when it takes two...
  function side.knocksPerShot(kind, health, armor)
    local hit = kind.damage * (O.part == "head" and HEAD or 1)
    for shots = 1, 40 do
      for _ = 1, kind.hits or 1 do health, armor = DH.hurt(health, armor, hit, kind.strips) end
      if health <= -SURE then return 1 / shots end
    end
    return 1 / 40
  end
  -- which way the body faces this frame, turning about the upright: Random, Spin (turns a second), or toward the target, and the offset on top
  function side.yaw(now, spinning)
    if spinning then return now * O.yawSpeed * math.pi * 2 + math.rad(O.yawOffset) end
    return math.rad(O.yawOffset)
  end
  local function refreshPool(character, centre, aimAt, reach, asked, room)
    ignoring(character)
    pool.close, pool.strafe, pool.bunker = false, nil, nil
    local found, column, swarming = {}, false, false
    local kind = asked or side.kindNow or O.hover
    if STRAFES[kind] then
      -- A path of its own round the target. What is kept here are places along it that have a clear
      -- line (none: it is made from "around" instead); where the body is on it is worked out each frame.
      local radius = math.clamp(O.radius, 3, math.min(HOVER_MAX, reach * 0.8))
      for index = 1, 24 do
        local offset = side.strafeOffset(kind, index * math.pi / 12, radius)
        if clearLine(centre + offset, aimAt, strict) then found[#found + 1] = offset end
      end
      if #found >= 4 then
        pool.list, pool.at, pool.owner, pool.blind, pool.column, pool.swarm, pool.strafe, pool.radius = found, os.clock(), character, false, false, false, kind, radius
        return
      end
      table.clear(found)
      kind = "around"
    end
    if kind == "pounce" then
      -- Beside the room, out of it by what the hider's own claims reach, at a place none of its other
      -- claims cover (`room.danger`), with a clear line into it, and the most of it in the gun's reach.
      local best, bestScore
      for _ = 1, 64 do
        local yaw = math.random() * math.pi * 2
        local out = room.out + POUNCE_OFF + math.random() * 18
        local up = (room.low + room.high) / 2 + (math.random() * 2 - 1) * (room.high - room.low) * 0.3
        local spot = Vector3.new(room.spot.X + math.cos(yaw) * out, up, room.spot.Z + math.sin(yaw) * out)
        local safe = true
        for _, point in ipairs(room.danger or {}) do
          if (point - spot).Magnitude < POUNCE_CLEAR then safe = false; break end
        end
        if safe and clearLine(spot, room.centre, strict) and clearLine(room.centre, spot, strict) then
          local reached = 0
          for _, mark in ipairs(room.den) do
            if (mark - spot).Magnitude <= reach then reached += 1 end
          end
          if reached > 0 and (not bestScore or reached > bestScore) then best, bestScore = spot - centre, reached end
        end
      end
      if best then found[1] = best end
      pool.list, pool.at, pool.owner, pool.blind, pool.column, pool.swarm = found, os.clock(), character, #found == 0, false, false
      return
    end
    if kind == "lure" then
      -- a swarm of its own, about a point over where the body showed itself: every place with a clear line down to there
      swarm.kind, swarm.back, swarm.far, swarm.turn = "lure", 0, reach, 1
      for _ = 1, 96 do
        local offset = swarmPlace(reach, "lure")
        if clearLine(centre + offset, aimAt, strict) then found[#found + 1] = offset end
      end
      pool.list, pool.at, pool.owner, pool.blind, pool.column, pool.swarm = found, os.clock(), character, #found < 6, false, #found >= 6
      return
    end
    if kind == "random" then kind = ({ "above", "around", "circle", "behind", O.frenzy and "swarm" or "around" })[math.random(5)] end
    -- With Frenzy on (or for the Swarm) the stay is a swarm in the shape of its kind: wherever
    -- there are places enough with a clear line. Not for a strike that was asked to be made from
    -- straight above (`asked`): that one is for the stomp. (Adaptive swarms only where it said so.)
    if (kind == "swarm" or (O.frenzy and not side.adaptive)) and (not asked or asked == "swarm") then
      local root = character:FindFirstChild("HumanoidRootPart")
      local facing = root and root.CFrame.LookVector or Vector3.new(0, 0, -1)
      swarm.kind, swarm.back = kind, math.atan2(-facing.Z, -facing.X)
      swarm.far = math.clamp(O.radius, SWARM_MIN, math.max(SWARM_MIN, reach * 0.6))
      swarm.turn = math.random() < 0.5 and 1 or -1
      local offsets = {}
      for _ = 1, 96 do offsets[#offsets + 1] = swarmPlace(swarm.far, kind, swarm.back) end
      for _, offset in ipairs(offsets) do
        if clearLine(centre + offset, aimAt, strict) then found[#found + 1] = offset end
      end
      if #found >= 6 then
        pool.list, pool.at, pool.owner, pool.blind, pool.column, pool.swarm = found, os.clock(), character, false, false, true
        return
      end
      table.clear(found)
      if kind == "swarm" then kind = "around" end
    end
    local radius = math.clamp(O.radius, 3, math.min(HOVER_MAX, reach * 0.8))
    local function clear(offsets, params)
      for _, offset in ipairs(offsets) do
        if clearLine(centre + offset, aimAt, params) then found[#found + 1] = offset end
      end
    end
    local function scatter(far, least)
      local offsets = {}
      least = least or 0.75
      for _ = 1, 24 do
        local yaw, pitch = math.random() * math.pi * 2, math.rad(12 + math.random() * 70)
        local flat = math.cos(pitch)
        offsets[#offsets + 1] = Vector3.new(flat * math.cos(yaw), math.sin(pitch), flat * math.sin(yaw)) * (far * (least + (1 - least) * math.random()))
      end
      return offsets
    end
    if kind == "afar" then
      -- at the very end of what the guns reach: a room is shot into from where its owner's claims do not go
      clear(scatter(reach, 0.92), strict)
      if #found == 0 then clear(scatter(reach * 0.8, 0.9), strict) end
      kind = "far"
    end
    if kind == "far" and #found == 0 then
      -- as far off as the guns reach (what was asked for is already less by how far the region goes), then nearer
      for _, far in ipairs({ reach, reach * 0.6, reach * 0.3 }) do
        clear(scatter(far), strict)
        if #found > 0 then break end
      end
    elseif kind == "above" then
      local rungs = {}
      for rung = 0, 9 do rungs[#rungs + 1] = Vector3.new(0, 3.5 + (STOMP_UP - 3.5) * rung / 9, 0) end
      clear(rungs, strict)
      column = #found > 0
    elseif kind == "circle" then
      -- the next clear place on from the last, a ninth of the way round at a time
      for step = 1, 9 do
        local angle = circleAt + step * math.pi * 2 / 9
        local offset = Vector3.new(math.cos(angle) * radius, radius * 0.35 + 2, math.sin(angle) * radius)
        if clearLine(centre + offset, aimAt, strict) then
          found[1], circleAt = offset, angle
          break
        end
      end
    elseif kind == "behind" then
      local root = character:FindFirstChild("HumanoidRootPart")
      local back = root and -root.CFrame.LookVector or Vector3.new(0, 0, 1)
      back = Vector3.new(back.X, 0, back.Z)
      back = back.Magnitude > 0.01 and back.Unit or Vector3.new(0, 0, 1)
      local side = Vector3.new(-back.Z, 0, back.X)
      local behind = {}
      for _, lean in ipairs({ 0, 0.35, -0.35, 0.7, -0.7 }) do
        behind[#behind + 1] = (back + side * lean).Unit * radius + Vector3.new(0, radius * 0.3 + 2, 0)
      end
      clear(behind, strict)
    end
    local world = workspace:FindFirstChild("MAP")
    if #found == 0 then
      -- around, at the distance asked for, then two and four times as far, as far as the guns reach
      for _, far in ipairs({ radius, math.min(radius * 2, reach * 0.8), math.min(radius * 4, reach * 0.8), reach * 0.8 }) do
        local offsets = scatter(far)
        clear(offsets, strict)
        if #found == 0 and world then
          loose.FilterDescendantsInstances = { world }
          clear(offsets, loose)
        end
        if #found > 0 then break end
      end
    end
    if #found == 0 then
      -- Close in. A body indoors has no clear line from anywhere out there: so the column over it
      -- (the stomp's place as well), and then rings about it, nearer and nearer, level with it as
      -- well as above (a window or a door is level with it). A place counts only if the line from
      -- the target out to it is clear too (one inside a wall has a clear line from itself: a ray
      -- does not see the part it starts in), and it has room for the body.
      local function open(point)
        if not (clearLine(point, aimAt, strict) and clearLine(aimAt, point, strict)) then return false end
        for _, way in ipairs(ROOMY) do
          if workspace:Raycast(point, way, strict) then return false end
        end
        return true
      end
      for rung = 0, 9 do
        local offset = Vector3.new(0, STOMP_LOW + (STOMP_UP - STOMP_LOW) * rung / 9, 0)
        if open(centre + offset) then found[#found + 1] = offset end
      end
      column = #found > 0
      if not column then
        for _, far in ipairs(CLOSE) do
          if far < radius then
            for index = 1, 24 do
              local yaw, pitch = (index + math.random()) / 24 * math.pi * 2, math.rad(-10 + math.random() * 70)
              local flat = math.cos(pitch)
              local offset = Vector3.new(flat * math.cos(yaw), math.sin(pitch), flat * math.sin(yaw)) * far
              if open(centre + offset) then found[#found + 1] = offset end
            end
            if #found > 0 then break end
          end
        end
      end
      pool.close = #found > 0
    end
    pool.list, pool.at, pool.owner, pool.blind, pool.column, pool.swarm = found, os.clock(), character, #found == 0, column, swarming
  end
  -- While anything here moves the body: no seat can take it, and no tilt trips it.
  function DH.steady(humanoid)
    if humanoid:GetStateEnabled(Enum.HumanoidStateType.Seated) then humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, false) end
    if humanoid:GetStateEnabled(Enum.HumanoidStateType.FallingDown) then humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false) end
  end
  local function place(dt)
    if not moving() then return end
    local root = B.root()
    local mode = pinned.mode
    if not (root and mode) then return end
    local now = os.clock()
    local position, look, upright, base
    if mode == "void" then
      position = waitPoint(dt)
    elseif mode == "spot" then
      position = pinned.spot
      look = pinned.look
    else
      local character = pinned.target and pinned.target.Character
      local torso = character and character.Parent and torsoOf(character)
      if not torso then return end
      if mode == "stomp" then
        -- standing on the body, upright and still: nothing is left to chance for this one step.
        -- One that is falling is led: the body is put where the other will be when the server has
        -- this one there, and goes down with it.
        if pinned.air and fall.at then
          position = bodyAt(airLead(), now) + Vector3.new(0, AIR_UP, 0)
        else
          position = torso.Position + Vector3.new(0, math.clamp(O.stompUp, STOMP_LOW, STOMP_UP), 0)
        end
        upright = true
      else
        local centre = pinned.centre or torso.Position
        local offset = pinned.offset or Vector3.new(0, 3.5, 0)
        base = centre + offset
        if pool.column then
          -- up and down the column only: to the side, the stomp that follows would not count
          if O.jitter and #pool.list > 0 then
            if O.motion == "orbit" or O.motion == "spiral" then
              local swing = 0.5 + 0.5 * math.sin(now * math.pi * 2 * O.motionSpeed)
              offset = pool.list[math.clamp(math.floor(swing * #pool.list) + 1, 1, #pool.list)]
            else
              offset = pool.list[math.random(#pool.list)]
            end
          end
          base = centre
          upright = true
        elseif pool.strafe then
          -- A strafe: on round its path about the target. The place is the target's (it goes with
          -- the target), so the body going round never counts as a hop: it rides.
          offset = side.strafeStep(pool.strafe, centre, pool.radius or O.radius, now, dt)
          base = centre
          look = centre
        elseif pool.swarm and #pool.list > 0 then
          -- A swarm: somewhere new every twentieth of a second, as far as can be had from the two
          -- places before. A shot aimed at where it is seen is never on it: a hit has to be claimed
          -- within 22 studs of the one place the server has for the body, which it has already left.
          -- (One claimed at many of the places it has been is: see DH.flak.)
          if not swarm.offset or now - swarm.since >= SWARM_HOLD then
            -- Any place that is SWARM_STEP from the two before it and out of a hit's slack of the
            -- six before those: wherever anyone can still see the body, it is not near there.
            local good, pick, best = {}, nil, -1
            local count = #swarm.last
            local function weigh(option)
              local recent, any, step = math.huge, math.huge, 0
              for index, old in ipairs(swarm.last) do
                local off = (old - option).Magnitude
                if index > count - 2 then recent = math.min(recent, off) else any = math.min(any, off) end
                if index == count then step = off end
              end
              local fits = recent >= SWARM_STEP and any >= SWARM_CLEAR and step <= SWARM_FAR
              return fits, math.min(recent / SWARM_STEP, any / SWARM_CLEAR, step <= SWARM_FAR and 1 or SWARM_FAR / step)
            end
            for _, option in ipairs(pool.list) do
              local fits, score = weigh(option)
              if fits then good[#good + 1] = option end
              if score > best then pick, best = option, score end
            end
            -- (a band is gone round one way: a quarter turn on from where it is)
            local ahead = swarm.kind == "circle" and swarm.offset and (math.atan2(swarm.offset.Z, swarm.offset.X) + (swarm.turn or 1) * math.pi / 2) or nil
            swarm.how = "best"
            if #good > 0 then
              pick = good[math.random(#good)]
              swarm.how = "found"
              if ahead then
                local nearest = 0.9
                for _, option in ipairs(good) do
                  local off = math.abs((math.atan2(option.Z, option.X) - ahead + math.pi) % (math.pi * 2) - math.pi)
                  if off < nearest then pick, nearest = option, off end
                end
                if nearest >= 0.9 then good = {} end                     -- none of them is on round it: one is made there
              end
            end
            if #good == 0 then
              -- None of the places found beforehand will do: one made on the spot, if it has a clear
              -- line. Of its own shape if there is one that keeps the distances; if not, from anywhere
              -- in the ball: the distances are what keep it from being aimed at, the shape is for show.
              for try = 1, 240 do
                local option = swarmPlace(swarm.far or SWARM_MIN, try <= 40 and swarm.kind or "swarm", swarm.back, try <= 24 and ahead or nil)
                if weigh(option) and clearLine(centre + option, centre, strict) then
                  pick, swarm.how = option, "made"
                  break
                end
              end
            end
            swarm.offset, swarm.since = pick, now
            swarm.last[#swarm.last + 1] = pick
            if #swarm.last > SWARM_KEPT then table.remove(swarm.last, 1) end
          end
          offset = swarm.offset
          base = centre + offset
          look = centre
          -- and in each place it is somewhere new every frame: all one place to the server
          if O.jitter then
            local yaw, pitch = math.random() * math.pi * 2, math.asin(math.random() * 2 - 1)
            offset += Vector3.new(math.cos(pitch) * math.cos(yaw), math.sin(pitch), math.cos(pitch) * math.sin(yaw)) * (SWARM_SHAKE * math.random() ^ (1 / 3))
          end
        else
          -- about the place picked for this stay: the server takes all of it as one place. A
          -- swing that would put something between the body and the target is not made.
          -- (riding with a fast one it does not swing: it is moving enough, and the shot has to
          -- be said to come from within 17 studs of where the server has it)
          if O.jitter and not pinned.fast and not pool.bunker then
            local swung = offset + wobble(now)
            -- (indoors, both ways: a swing into a wall has a clear line out of it)
            if clearLine(centre + swung, centre, strict) and (not pool.close or clearLine(centre, centre + swung, strict)) then offset = swung end
          end
          look = centre
        end
        position = centre + offset
      end
      -- a stomp is judged from where the server last saw the body, so it has to have been straight
      -- above, upright, for a while: this is the clock for that
      if upright then
        local flat = Vector3.new(position.X, 0, position.Z)
        if not overAt or (flat - overAt).Magnitude > OVER_SLACK then overAt, over = flat, now end
      else
        over, overAt = nil, nil
      end
    end
    local cframe
    -- (Turn about: Random every frame, Spin at a rate, or toward the target; the offset on top)
    local facing = O.spin and O.facing or "target"
    if pool.bunker and mode == "strike" then
      -- inside a wall: upright, so all of it stays in there (any way round)
      cframe = CFrame.new(position) * CFrame.Angles(0, (facing == "random" and math.random() * 6.28) or (facing == "spin" and side.yaw(now, true)) or 0, 0)
    elseif upright then
      -- turning about the upright axis only: tipped over, the legs would no longer be over the body
      cframe = CFrame.new(position) * CFrame.Angles(0, (facing == "random" and math.random() * 6.28) or (facing == "spin" and side.yaw(now, true)) or 0, 0)
    elseif facing == "random" and (mode == "void" or mode == "strike") then
      cframe = CFrame.new(position) * CFrame.Angles(math.random() * 6.28, math.random() * 6.28, math.random() * 6.28)
    elseif facing == "spin" and (mode == "void" or mode == "strike") then
      cframe = CFrame.new(position) * CFrame.Angles(0, side.yaw(now, true), 0)
    elseif look and (look - position).Magnitude > 0.1 then
      cframe = CFrame.lookAt(position, look) * CFrame.Angles(0, side.yaw(now, false), 0)
    else
      cframe = CFrame.new(position)
    end
    root.CFrame = cframe
    root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
    root.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
    trail[#trail + 1] = { now, position, mode }
    while #trail > 1 and now - trail[1][1] > 1.2 do table.remove(trail, 1) end
    if mode ~= "void" then side.showed(position, now) end
    -- a hop is the place itself moving, farther in a frame than it ever rides: not the body
    -- swinging about its place, and not the place going along with a target
    base = base or position
    if not lastPlaced or (base - lastPlaced).Magnitude > math.max(FREE_HOP, RIDE_MAX * 1.3 * (dt or 1 / 60)) then hopAt = now end
    lastPlaced = base
    side.showServer(now)
  end
  DH.pinned, DH.swarm, DH.pool = pinned, swarm, pool

  -- waits, and says whether the bot is still meant to be running
  local function hold(seconds)
    local untilAt = os.clock() + seconds
    repeat task.wait() until os.clock() >= untilAt or not (DH.on and B.alive)
    return DH.on and B.alive
  end

  -- ---------------------------------------------------------------- guns
  local function selected()
    local out = {}
    for _, gun in ipairs(GUNS) do
      if table.find(O.guns, gun.name) then out[#out + 1] = gun.name end
    end
    return out
  end
  -- Every chosen gun goes in the hand at once: the server takes shots from all of them. Whatever
  -- is in the hand that is not a gun goes back in the bag first. Measured: with the fists, or the
  -- wallet, taken out before the gun the server took no shot at all (a 70 s run: 714 sent, none
  -- taken); with a gun first in the hand it took them, the fists out after it or not.
  local function equip(character)
    local pack = LP:FindFirstChildOfClass("Backpack")
    if pack then
      for _, item in ipairs(character:GetChildren()) do
        if item:IsA("Tool") and not GUN[item.Name] then item.Parent = pack end
      end
    end
    for _, name in ipairs(selected()) do
      local tool, held = myTool(name)
      if tool and not held then tool.Parent = character end
    end
  end
  -- when the last shot a gun has been sent will have fired, and so when it can fire one at once again
  local function idleAt(name, cooldown)
    local turn = fired[name]
    if not turn then return -math.huge end
    return turn.at + turn.shots * (cooldown + DH.rate.margin)
  end
  -- every shot on the server's clock: fired a moment ago, or held and still to come
  local function clock(now)
    local out = {}
    for name, turn in pairs(fired) do
      for index = 0, turn.shots - 1 do
        local at = turn.at + index * turn.step
        if at > now - 1 then out[#out + 1] = { at, name, turn.loose ~= nil and index >= turn.loose } end
      end
    end
    return out
  end
  -- true while a shot the server is holding has yet to fire: a reload now would cancel it.
  -- And while a try is still unanswered: if the server took it, it is holding the rest of that turn,
  -- and nothing here knows yet. (Found by the spec in a long exchange into a region: a stay ended
  -- with a try in the air, the reload that followed cancelled three shots of a turn just taken.)
  local function holding(now)
    for _, turn in pairs(fired) do
      if turn.at + (turn.shots - 1) * turn.step > now - 0.12 then return true end
    end
    if limbo ~= nil then return true end
    return visit ~= nil and visit.tried == true and not visit.proved
  end
  -- the rounds a gun holds: the server's count, less what was sent too recently to show in it yet
  local function rounds(name, tool, now)
    local real = numberOf(tool, "Ammo", 0)
    local guess, turn = estimate[name], fired[name]
    if guess == nil or not turn or now > turn.at + (turn.shots - 1) * turn.step + 0.3 then estimate[name] = nil; return real end
    return math.min(real, guess)
  end
  local function loadout(character, now)
    local head = O.part == "head"
    local out = {}
    for _, name in ipairs(selected()) do
      local tool = character:FindFirstChild(name)
      if tool and tool:IsA("Tool") and tool:FindFirstChild("Handle") then
        local kind = GUN[name]
        local cooldown = numberOf(tool, "ShootingCooldown", kind.cooldown)
        out[#out + 1] = { name = name, tool = tool, ammo = rounds(name, tool, now), hit = numberOf(tool, "Damage", kind.damage) * (head and HEAD or 1),
          hits = kind.hits or 1, queue = kind.queue or 0, cooldown = cooldown, range = numberOf(tool, "Range", kind.range), idleAt = idleAt(name, cooldown), strips = kind.strips }
      end
    end
    return out
  end
  -- One shot of a gun: a shotgun's is one call a pellet, every pellet at the same point, under one
  -- spread number and the server's own time (ten seconds stale was refused; the number can be anything).
  local function send(gun, origin, hit, part)
    local remote, handle = mainEvent(), gun.tool:FindFirstChild("Handle")
    if not (remote and handle) then return false end
    local back = origin - hit
    local normal = back.Magnitude > 0.01 and back.Unit or Vector3.new(0, 1, 0)
    if gun.hits > 1 then
      spread += 1
      local stamp = serverNow()
      for pellet = 1, gun.hits do
        remote:FireServer("ShootGun", handle, origin, hit, part, normal, stamp, spread, pellet)
      end
    else
      remote:FireServer("ShootGun", handle, origin, hit, part, normal)
    end
    return true
  end
  -- One shot of a gun's turn, claimed from every place it may be said to come from and at every
  -- place the hit may be: the centre of the hit first. Never more than CLAIMS of them.
  local function claim(gun, shots, origins, hits, part)
    local most, sent = gun.hits > 1 and CLAIMS or CLAIMS * 2, 0
    if hits.every then most = gun.hits > 1 and (hits.shells or DH.tune.shells) or (hits.most or DH.tune.marks) end
    if hits.origins then most = gun.hits > 1 and DH.tune.pairShells or DH.tune.pairs end      -- (so many places from each of two origins)
    -- (taken in turn from `hits.from` on, the first `hits.keep` of them every time)
    local count, keep, from = #hits, hits.keep or 0, hits.from or 0
    local function nth(step)
      if step <= keep or count <= keep then return hits[step] end
      return hits[keep + (from + step - keep - 1) % (count - keep) + 1]
    end
    for index = 1, count do
      local mark = nth(index)
      for which, origin in ipairs(origins) do
        if sent >= most then break end
        -- (many places for the hit: all of the claim goes on those, from the one place the body is,
        -- or the two it may be at)
        if hits.every and which > (hits.origins or 1) then break end
        -- (the hit itself was looked at when its origins were picked; the places either side of it are looked at here)
        local at = mark
        local ok = (index == 1 and not hits.every and not hits.flak) or ((origin - mark).Magnitude <= gun.range and clearLine(origin, mark, strict))
        -- (a place it has been that is inside a wall, or behind one: claimed just out of it on this side.
        -- Seen live, five that hopped about inside walls: 343 shots of flak and not one hit)
        if not ok and O.walls and hits.flak and (origin - mark).Magnitude <= gun.range then
          at = side.toward(origin, mark, gun.range)
          ok = at ~= nil
        end
        if ok then
          for _ = 1, shots do
            if not send(gun, origin, at, part) then return false end
          end
          sent += 1
        end
      end
    end
    DH.shots += shots
    return sent > 0
  end
  -- What has been sent at a body and not been seen to land yet. While any of it is on its way the
  -- body is taken to be as it was before the first of it (`health`, `armor`), with all of it still to
  -- come: what is read off the body lags the server by an unknown moment, and counting a hit both
  -- ways would end a kill early.
  local function expect(character, gun, shots, from, health, armor)
    local batch = pending[character]
    if not batch or os.clock() > batch.last + 0.25 then
      batch = { health = health, armor = armor, hits = {}, last = from }
      pending[character] = batch
    end
    local step = gun.cooldown + DH.rate.margin
    for index = 0, shots - 1 do
      batch.hits[#batch.hits + 1] = { from + index * step, gun.hit, gun.hits, gun.strips }
      batch.last = math.max(batch.last, from + index * step)
    end
  end
  -- a body's health and armor, and the hits still to be counted on top
  local function vitals(character, now)
    local batch = pending[character]
    if batch and now <= batch.last + 0.25 then return batch.health, batch.armor, batch.hits end
    pending[character] = nil
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    return humanoid and humanoid.Health or 0, armorOf(character), {}
  end
  -- Reloads the emptiest chosen gun that is not full. While one reloads the server lets none fire,
  -- and a reload cancels a shot it is holding, so this is only ever called from the void with nothing
  -- on its way. False when there was nothing to reload.
  -- `within`: s there are before the guns are wanted (a shield about to drop). A reload that would
  -- still be running then is not begun, unless there is nothing at all to fire without it.
  local reloadTook = {}                         -- per gun: how long its reload was last seen to take
  local function reloadOne(onlyDry, within)
    local character, remote = B.character(), mainEvent()
    if not (character and remote) or holding(os.clock()) then return false end
    local dry = true
    if within then
      for _, name in ipairs(selected()) do
        local tool = character:FindFirstChild(name)
        if tool and tool:IsA("Tool") and numberOf(tool, "Ammo", 0) > 0 then dry = false end
      end
    end
    -- Which one: the gun that brings back the most knocks for each second it reloads, against the
    -- body in hand (or a fresh one with armor on). Measured on 2026-10-15: one reload at a time, the
    -- Drum's 7 shells in 2.02 s, the Double-Barrel's 2 in 1.57, the Rifle's 3 in 2.65, the Tactical
    -- and Shotgun a shell every 0.82 s. Against a crowd that is the whole game: two thirds of a run
    -- was reloads. (Smart reload off: the emptiest first, as before.)
    local health, armor = 100, 130
    local target = DH.target and DH.target.Parent and DH.target.Character
    if target and DH.stateOf(DH.target) == "up" then
      local humanoid = target:FindFirstChildOfClass("Humanoid")
      health, armor = math.max(humanoid and humanoid.Health or 100, 50), armorOf(target)
    end
    local pick, least, best
    for _, name in ipairs(selected()) do
      local tool = character:FindFirstChild(name)
      if tool and tool:IsA("Tool") then
        local ammo, max = numberOf(tool, "Ammo", 0), numberOf(tool, "MaxAmmo", 0)
        local kind = GUN[name]
        local back = math.min(max - ammo, reserve(name))
        local takes = kind.each and (back * kind.reload + 0.21) or (reloadTook[name] or kind.reload or RELOAD_MOST)
        if max > 0 and ammo < max and reserve(name) > 0 and (ammo == 0 or (not onlyDry and ammo / max * 100 < O.reloadBelow))
          and (within == nil or dry or takes <= within) then
          local share = ammo / max
          local worth = side.knocksPerShot(kind, health, armor) * back / math.max(takes, 0.1)
          if not O.smartReload then worth = -share end
          if not best or worth > best + 1e-9 or (math.abs(worth - best) <= 1e-9 and share < least) then pick, least, best = tool, share, worth end
        end
      end
    end
    if not pick then return false end
    setStatus("reloading... (void)")
    local before, began, seen = numberOf(pick, "Ammo", 0), os.clock(), false
    remote:FireServer("Reload", pick)
    while os.clock() - began < 5 do
      if not hold(0) then return true end
      local busy = flagOf(effectsOf(B.character()), "Reload")
      seen = seen or busy
      if not busy and (numberOf(pick, "Ammo", 0) > before or (not seen and os.clock() - began > 0.7)) then break end
    end
    if seen and numberOf(pick, "Ammo", 0) > before then reloadTook[pick.Name] = os.clock() - began + 0.05 end
    estimate[pick.Name] = nil
    return true
  end
  DH.reloadTook = reloadTook
  -- "none": no chosen gun is in the hand; "dry": every one of them is empty; nil: something can fire
  local function short(character, now)
    local guns = loadout(character, now)
    if #guns == 0 then return "none" end
    for _, gun in ipairs(guns) do
      if gun.ammo > 0 then return nil end
    end
    return "dry"
  end

  -- ---------------------------------------------------------------- the shop
  local function priceOf(pad)
    local value = pad:FindFirstChild("Price")
    return value and tonumber(value.Value) or tonumber(string.match(pad.Name, "%$(%d+)")) or math.huge
  end
  -- Safe shopping: a pad with anyone not spared up and standing within O.shopSafe studs of it is
  -- camped (a pad is where a bot waits for armour to be bought back: the pad trap, both ways).
  function side.camped(head)
    if O.shopSafe <= 0 then return false end
    for _, player in ipairs(Players:GetPlayers()) do
      local root = player ~= LP and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
      if root and (root.Position - head.Position).Magnitude <= O.shopSafe and DH.stateOf(player) == "up" then
        local spare = false
        for _, test in ipairs(DH.spares) do
          if test(player) then spare = true; break end
        end
        if not spare then return true end
      end
    end
    return false
  end
  -- the nearest pad selling `item` ("[Rifle]" is the gun, "[Rifle Ammo]" its rounds) that has loaded in;
  -- with `covered` (and Shoot from inside walls on), the nearest that has a place inside a wall in
  -- reach of it, if one has (seen live: shot on the one Rifle ammo pad that has none, 0.44 s there).
  -- With Safe shopping, the nearest that nobody is camping comes first (all camped: as before).
  local function findPad(item, nearTo, covered)
    local ignored = workspace:FindFirstChild("Ignored")
    local shop = ignored and ignored:FindFirstChild("Shop")
    if not shop then return nil end
    -- pads are named "[Rifle] - $1745" and "5 [Rifle Ammo] - $281": the bracketed name, then the price
    local needle = item .. " - $"
    local best, bestDistance, safe, safeDistance, clear, clearDistance
    for _, pad in ipairs(shop:GetChildren()) do
      local head = pad:FindFirstChild("Head")
      if string.find(pad.Name, needle, 1, true) and head and pad:FindFirstChildOfClass("ClickDetector") then
        local distance = nearTo and (head.Position - nearTo).Magnitude or 0
        if not bestDistance or distance < bestDistance then best, bestDistance = pad, distance end
        if covered and O.bunker and side.padCover(pad, head) and (not safeDistance or distance < safeDistance) then safe, safeDistance = pad, distance end
        if O.shopSafe > 0 and (not clearDistance or distance < clearDistance) and not side.camped(head) then clear, clearDistance = pad, distance end
      end
    end
    return clear or safe or best
  end
  DH.findPad = findPad
  -- One purchase: the body is held over the pad until the server has seen it there, then one click.
  local function buy(pad, label, arrived)
    local head, detector = pad:FindFirstChild("Head"), pad:FindFirstChildOfClass("ClickDetector")
    if not (head and detector) then return false end
    setStatus("buying: " .. label)
    if not (pinned.mode == "spot" and (pinned.spot - head.Position).Magnitude <= SHOP_REACH) then
      -- (with Shoot from inside walls on, from inside a wall or floor in reach of the pad: a click
      -- counts by distance alone. Seen live against five on 2026-10-15: shot on an ammo pad, 0.44 s there)
      local cover = O.bunker and side.padCover(pad, head)
      pin("spot", head.Position + (cover or Vector3.new(0, 4, 0)))
      -- A click counts once the server has the body there, and not before: measured from far off
      -- (2026-10-14 evening), clicks 0.08 and 0.12 s after arriving bought nothing (4 of 4), 0.17 and
      -- 0.22 s after bought, and the purchase showed 0.08 to 0.09 s after the click. The body stood
      -- at a pad half a second and more before, and was shot there (a Rifle, twice in one duel).
      if not hold(lag() + 0.04) then return false end
    end
    -- (and again a moment later, if that one was too soon)
    for _ = 1, 4 do
      local gap = lastBuy + BUY_GAP - os.clock()
      if gap > 0 and not hold(gap) then return false end
      fireclickdetector(detector)
      lastBuy = os.clock()
      while os.clock() - lastBuy < math.max(BUY_GAP, (DH.answer or (ping() * 2 + 0.05)) + 0.12) do
        if arrived() then return true end
        if not hold(0) then return false end
      end
    end
    return arrived()
  end
  -- Many of one pad: over it once, `count` clicks at the server's rate, then the answer.
  function side.buyMany(pad, label, count, enough, any)
    local head, detector = pad:FindFirstChild("Head"), pad:FindFirstChildOfClass("ClickDetector")
    if not (head and detector) then return false end
    setStatus("buying: " .. label .. " x" .. count)
    if not (pinned.mode == "spot" and (pinned.spot - head.Position).Magnitude <= SHOP_REACH) then
      local cover = O.bunker and side.padCover(pad, head)
      pin("spot", head.Position + (cover or Vector3.new(0, 4, 0)))
      if not hold(lag() + 0.04) then return false end
    end
    for _ = 1, count do
      local gap = lastBuy + BUY_GAP - os.clock()
      if gap > 0 and not hold(gap) then return false end
      fireclickdetector(detector)
      lastBuy = os.clock()
    end
    local waited = os.clock()
    while os.clock() - waited < (DH.answer or (ping() * 2 + 0.05)) + 0.3 do
      if enough() then return true end
      if not hold(0) then return any() end
    end
    return any()
  end
  -- What is missing. A chosen gun not owned is bought whenever; ammo and armor only between kills
  -- (`quiet`), unless a gun has nothing at all left to fire.
  local ARMOR = "[High-Medium Armor]"
  local function shopping(nearTo, now, quiet)
    local list = {}
    if type(fireclickdetector) ~= "function" then return list end
    local money = cash()
    local lacking = 0                             -- the price of what was wanted and could not be paid for
    for _, name in ipairs(selected()) do
      if not (failed[name] and now - failed[name] < 20) then
        local tool = myTool(name)
        if not tool then
          local pad = O.autoGuns and findPad(name, nearTo, true)
          if pad and priceOf(pad) <= money then
            money -= priceOf(pad)
            list[#list + 1] = { gun = name, pad = pad }
          elseif pad then lacking += priceOf(pad) end
        elseif O.autoAmmo then
          local max = numberOf(tool, "MaxAmmo", 0)
          local held = reserve(name)
          local wanted = quiet and held < max or (held == 0 and numberOf(tool, "Ammo", 0) == 0)
          local pad = max > 0 and wanted and findPad(ammoItem(name), nearTo, true)
          if pad and priceOf(pad) <= money then
            money -= priceOf(pad)
            list[#list + 1] = { gun = name, pad = pad, goal = max * math.max(O.mags, 1) }
          elseif pad then lacking += priceOf(pad) end
        end
      end
    end
    -- Armor: whenever it is under what is asked for, and before anything else on the list. (It was
    -- only bought between kills: seen live, a body that had lost its armor to one Rifle shot never
    -- bought it again while its target lived, and every hit after that knocked it. A fresh body is
    -- shielded for 4.8 s: the pad is the first place it goes.)
    local me = B.character()
    local _ = quiet
    if O.autoArmor and me and armorOf(me) < O.armorBelow and not (failed[ARMOR] and now - failed[ARMOR] < 6) then
      local pad = findPad(ARMOR, nearTo, true)
      if pad and priceOf(pad) <= money then table.insert(list, 1, { armor = true, pad = pad })
      elseif pad then lacking += priceOf(pad) end
    end
    -- (the cash round reads this: with nothing to pay for a gun, there is nothing else to do)
    DH.broke = lacking > 0 and lacking or nil
    return list
  end
  local function goShopping(list)
    for _, item in ipairs(list) do
      if not (DH.on and B.alive) then return end
      local name = item.gun
      local ok, what = true, nil
      if item.armor then
        name, what = ARMOR, "armor"
        local before = armorOf(B.character())
        ok = buy(item.pad, what, function() return armorOf(B.character()) > before end)
      elseif item.goal then
        what = GUN[name].label .. " ammo"
        -- every box wanted, clicked at the rate the server takes them, then one wait for the answer
        -- (a box per answer was 0.3 s a box; this is 0.135)
        local per = tonumber(string.match(item.pad.Name, "^(%d+) ")) or 1
        local boxes = math.clamp(math.ceil((item.goal - reserve(name)) / math.max(per, 1)), 1, 12)
        boxes = math.min(boxes, math.floor(cash() / math.max(priceOf(item.pad), 1)))
        if boxes > 0 then
          local before = reserve(name)
          ok = side.buyMany(item.pad, what, boxes, function() return reserve(name) >= before + per * boxes end, function() return reserve(name) > before end)
        end
      else
        what = GUN[name].label
        ok = buy(item.pad, what, function() return myTool(name) ~= nil end)
      end
      if not ok and DH.on then
        failed[name] = os.clock()
        if not item.armor then
          Window.toast({ title = "Could not buy " .. what, text = "Trying again in 20 seconds.", icon = "triangle-alert", tone = "warn" })
        end
      end
    end
    -- (switched off while buying: the body is already home, and stays there)
    if DH.on then pin("void") end
  end

  -- The armor pad. side.padFrom: per player, when it was seen to lose armor (not shielded, not down).
  side.armorWas, side.padFrom, side.padRest = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
  function side.armorCheck(player, character, now)
    if O.padTrap then side.padHome() end                 -- (keeps the void to its side of the map from the start)
    local armor = armorOf(character)
    local was = side.armorWas[player]
    side.armorWas[player] = { character, armor }
    if was and was[1] == character and armor < was[2] - 15 and armor < DH.PAD.BELOW and downAt[character] == nil
      and character:FindFirstChildOfClass("ForceField") == nil then
      side.padFrom[player] = now
    end
    -- (bought back: the shots booked on their way were counted against the armor it had before,
    -- and a held one now lands on new armor. Seen live: a Rifle's held shot booked as the knock,
    -- 1.3 s on, while the body had its armor back 0.4 s after the first; nothing else was tried)
    if was and was[1] == character and armor > was[2] + 15 then pending[character] = nil end
  end
  -- a chosen gun with fewer rounds in it than its whole turn (the first shot and the ones held behind it)
  function side.shortTurn(me, now)
    for _, gun in ipairs(loadout(me, now)) do
      if gun.ammo < 1 + gun.queue and reserve(gun.name) > 0 then return true end
    end
    return false
  end
  -- what is read off a body this moment, with nothing counted as on its way
  function side.observed(character)
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    return humanoid and humanoid.Health or 0, armorOf(character), {}
  end
  -- is that where someone stands to buy armor? (within a few studs of 4 over a pad's head)
  function side.atPad(position)
    local shop = workspace:FindFirstChild("Ignored") and workspace.Ignored:FindFirstChild("Shop")
    if not shop then return false end
    if not side.padSpots or os.clock() - (side.padSpotsAt or 0) > 30 then
      side.padSpots, side.padSpotsAt = {}, os.clock()
      for _, pad in ipairs(shop:GetChildren()) do
        local head = string.find(pad.Name, "Armor", 1, true) and pad:FindFirstChild("Head")
        if head then side.padSpots[#side.padSpots + 1] = head.Position + Vector3.new(0, 4, 0) end
      end
    end
    for _, spot in ipairs(side.padSpots) do
      if (spot - position).Magnitude < 8 then return true end
    end
    return false
  end
  -- a gun turn there is to take at it, on that
  function side.padCan(guns, character, now, every)
    local health, armor = side.observed(character)
    return #DH.plan(guns, clock(now), health, armor, now, every, {}) > 0
  end
  -- The pad one that buys armor goes to: the one nearest whom it hunts, as it sees them. This body
  -- in the void is somewhere new every frame, a billion studs out (measured 2026-10-22: the other
  -- client sees each of those places), so that pad is a toss-up; the void is kept to the side of
  -- the map where one pad, picked once from home, is the nearest (DH.padSide). Out of the void,
  -- it is the pad nearest where the body is.
  function side.padHome()
    local at = home and home.Position
    if not at then return nil end
    if not (side.padPick and side.padPickFrom and (side.padPickFrom - at).Magnitude < 300 and side.padPick.Parent) then
      side.padPick, side.padPickFrom = findPad(ARMOR, at, false), at
      DH.padSide = nil
      local head = side.padPick and side.padPick:FindFirstChild("Head")
      local shop = workspace:FindFirstChild("Ignored") and workspace.Ignored:FindFirstChild("Shop")
      if head and shop then
        -- the way off the map from which this pad is the nearest of them all: away from the others
        local away, count = Vector3.new(0, 0, 0), 0
        for _, pad in ipairs(shop:GetChildren()) do
          local other = pad ~= side.padPick and string.find(pad.Name, ARMOR .. " - $", 1, true) and pad:FindFirstChild("Head")
          if other then away += Vector3.new(head.Position.X - other.Position.X, 0, head.Position.Z - other.Position.Z).Unit; count += 1 end
        end
        if count > 0 and away.Magnitude > 0.1 then DH.padSide = math.atan2(away.Z, away.X) end
      end
    end
    return side.padPick
  end
  -- Where it will stand to buy, while that is still to come: 4 over the head of the pad nearest
  -- where it has this body (the last place the body was out of the void; else home). Nil: not now.
  function side.padWatch(player, character, now)
    local from = side.padFrom[player]
    if not from or now - from > DH.PAD.WATCH or now < (side.padRest[player] or 0) then return nil end
    if armorOf(character) >= DH.PAD.BELOW then side.padFrom[player] = nil; return nil end
    local last = trail[#trail]
    local pad
    if last and last[3] ~= "void" and now - last[1] < 0.4 then pad = findPad(ARMOR, last[2], false) end
    pad = pad or side.padHome()
    local head = pad and pad:FindFirstChild("Head")
    if not head then return nil end
    return head.Position + Vector3.new(0, 4, 0), from
  end
  -- Where to stand off it. The pads are indoors (the armor shop): out in the open nothing sees them
  -- (seen live 2026-10-22: 48 places 50 to 100 studs out, not one with a line in, and no wait was
  -- ever made). So: inside a wall that sees it, whose own line in is blocked; else the farthest
  -- place with a clear line both ways, out to OUT (in the shop with it, a door, the street).
  function side.padPlace(me, spot, reach)
    ignoring(me)
    local inside = side.bunker(me, spot, spot, math.min(reach, BUNKER_LOOK))
    if #inside > 0 then return spot + inside[math.random(#inside)] end
    local best, bestFar
    for _ = 1, 72 do
      local yaw = math.random() * math.pi * 2
      local far = 8 + math.random() * (math.min(DH.PAD.OUT, reach - 4) - 8)
      local at = spot + Vector3.new(math.cos(yaw) * far, -1 + math.random() * 10, math.sin(yaw) * far)
      if (not bestFar or far > bestFar) and clearLine(at, spot, strict) and clearLine(spot, at, strict) then best, bestFar = at, far end
    end
    return best
  end

  -- ---------------------------------------------------------------- targets
  function DH.mark(player, on)
    if not player or player == LP then return end
    DH.marked[player.UserId] = on and true or nil
    onTargets:fire()
  end
  function DH.isMarked(player) return player ~= nil and DH.marked[player.UserId] == true end
  function DH.clearMarks()
    table.clear(DH.marked)
    table.clear(side.rejoin)
    onTargets:fire()
  end
  local function shieldLeft(character, now)
    local since = shieldAt[character]
    if not since then since = now; shieldAt[character] = now end
    return SHIELD - (now - since)
  end
  -- The pad, for one back from the dead: its armor is gone with the body it had, and a hider buys it
  -- the moment its shield is (seen live 2026-10-22: shield gone at 458.6, on the pad 458.66 to
  -- 458.94). Out of the void, shielded, short of armor, the shield about to go: the pad it will buy
  -- at, and when the wait for it runs from.
  function side.padShield(player, character, now)
    local torso = torsoOf(character)
    if not (torso and offMap(torso.Position)) or armorOf(character) >= DH.PAD.BELOW then return nil end
    if shieldLeft(character, now) > DH.PAD.EARLY or now < (side.padRest[player] or 0) then return nil end
    local pad = side.padHome()
    local head = pad and pad:FindFirstChild("Head")
    if not head then return nil end
    side.padFrom[player] = side.padFrom[player] or now
    return head.Position + Vector3.new(0, 4, 0)
  end
  -- When each marked player's spawn shield was first seen. Looked for every frame, apart from the
  -- cycle, which stands still while it shops or reloads: a shield first seen late is arrived for
  -- late (measured: the body came as the shield went, where it should have been waiting 0.27 s).
  local function sight()
    if not DH.on then return end
    local now = os.clock()
    for _, player in ipairs(Players:GetPlayers()) do
      if player ~= LP and wanted(player, now) then
        local character = player.Character
        if character and shieldAt[character] == nil and character:FindFirstChildOfClass("ForceField") then shieldAt[character] = now end
      end
    end
  end
  -- How fast a target has lately been going: the fastest over any tenth of a second in the last
  -- third of one. What is seen of it is a fifth of a second old, so one seen to have only just
  -- stopped may be off again, and one seen moving at all in that time is taken to be moving.
  local function paceOf(track)
    local newest = track[#track]
    if not newest then return 0 end
    local most = 0
    for late = #track, 2, -1 do
      local last = track[late]
      if newest[1] - last[1] > PACE_WINDOW then break end
      for index = late - 1, 1, -1 do
        local sample = track[index]
        local dt = last[1] - sample[1]
        if dt >= 0.08 then
          most = math.max(most, (last[2] - sample[2]).Magnitude / dt)
          break
        end
      end
    end
    return most
  end
  -- where every marked player has been seen, a frame at a time
  local function watch(now)
    for player in pairs(tracks) do
      if player.Parent == nil or not wanted(player, now) then tracks[player], haunts[player], flaks[player], stays[player] = nil, nil, nil, nil end
    end
    for _, player in ipairs(Players:GetPlayers()) do
      if player ~= LP and wanted(player, now) then
        local character = player.Character
        local torso = character and character.Parent and torsoOf(character)
        local track = tracks[player]
        if not track then track = {}; tracks[player] = track end
        if torso then
          -- When it was knocked, and how fast it was going: read off its path up to then, for from
          -- the knock on what is drawn of it stands at its root.
          local humanoid = character:FindFirstChildOfClass("Humanoid")
          local floored = humanoid ~= nil and humanoid.Health <= FLOOR and humanoid.Health > 0
          if downAt[character] == nil then
            if floored or flagOf(effectsOf(character), "K.O") then
              downAt[character], pace[character] = now, paceOf(track)
              onKnocked:fire(player)
            end
          elseif not floored and not flagOf(effectsOf(character), "K.O") then
            downAt[character], pace[character] = nil, nil             -- up again
          end
          -- Hops, and how long it had stayed where it hopped from. A hop is drawn in one of two
          -- ways. A long one (out of the void, across the map) is there from one frame to the next:
          -- farther than a hit's slack, faster than anything flies. A short one is drawn as a glide
          -- (measured at 165 frames a second on a body somewhere new every tenth of a second, 40 to
          -- 80 studs off: steps of 5 to 20 studs over about four frames, and in 6 s not one step of
          -- over 40): that is told by the target, having been all but still, being more than
          -- HOP_HIGH studs from where it was HOP_SPAN seconds ago.
          local record = stays[player]
          if not record then record = { hops = {}, list = {} }; stays[player] = record end
          local before = track[#track]
          local hopped = false
          if before then
            local moved = (torso.Position - before[2]).Magnitude
            hopped = moved > HIT_SLACK and moved > FLY_MAX * (now - before[1])
          end
          local back
          for index = #track, 1, -1 do
            if now - track[index][1] >= HOP_SPAN then back = track[index]; break end
          end
          if back and now - back[1] <= HOP_SPAN * 3 then
            local gone = (torso.Position - back[2]).Magnitude
            if gone > HOP_HIGH then
              if record.still then hopped = true end
              record.still = false
            elseif gone < HOP_LOW then
              record.still = true
            end
          end
          if hopped then
            if record.last and now - record.last >= 0.03 and now - record.last < 5 then record.list[#record.list + 1] = { now, now - record.last } end
            record.hops[#record.hops + 1] = now
            record.last = now
          end
          while record.hops[1] and now - record.hops[1] > HAUNT_SPAN do table.remove(record.hops, 1) end
          while record.list[1] and now - record.list[1][1] > STAY_MEMORY do table.remove(record.list, 1) end
          track[#track + 1] = { now, torso.Position }
          while #track > 1 and now - track[1][1] > HAUNT_SPAN + 0.2 do table.remove(track, 1) end
          -- where it has been while it was up (knocked, it lies in one place for as long as it is down)
          if downAt[character] == nil then
            local memory = haunts[player]
            if not memory then memory = {}; haunts[player] = memory end
            local newest = memory[#memory]
            if not newest or now - newest[1] >= HAUNT_STEP then memory[#memory + 1] = { now, torso.Position } end
            while #memory > 1 and now - memory[1][1] > HAUNT_MEMORY do table.remove(memory, 1) end
          end
          -- One that hides off the map: when it comes out, and where it then is, for as long as
          -- that is a showing and not a return. (Not a respawn: that comes out shielded.)
          local den = dens[player]
          if not den then den = { list = {}, fresh = {}, showings = 0 }; dens[player] = den end
          if offMap(torso.Position) then
            -- gone again inside DEN_SPAN: that was a showing, and where it went in it is kept
            if den.at and not den.mine then
              for _, sample in ipairs(den.fresh) do den.list[#den.list + 1] = sample end
              den.showings += 1
            end
            table.clear(den.fresh)
            den.off, den.at, den.mine = true, nil, nil
          else
            local up = downAt[character] == nil and character:FindFirstChildOfClass("ForceField") == nil and character:FindFirstChild("FULLY_LOADED_CHAR") ~= nil
            if den.off and up then
              den.at, den.first, den.shownAt, den.gone = now, torso.Position, now, nil
              -- (out onto an armor pad: buying, not showing itself; see the pad trap)
              den.shop = side.atPad(torso.Position) or nil
            end
            den.off = false
            -- (out for longer than that, or knocked there: it is not showing itself, it is back, and nothing of it is kept)
            if den.at and (now - den.at > DEN_SPAN or not up) then
              den.at, den.mine = nil, nil
              table.clear(den.fresh)
            end
            -- has it come for the body? Near where that showed itself, or anywhere it has just been on the map
            if den.at and not den.mine then
              if lureSpot and now - lureSeen < 1.5 and (torso.Position - lureSpot).Magnitude <= DEN_MINE + LURE_BALL then den.mine = true end
              for index = #trail, 1, -1 do
                local sample = trail[index]
                if now - sample[1] > 1.2 or den.mine then break end
                -- (where the body was before it came out: the body going to it since is the pounce, not what it came for)
                if sample[3] ~= "void" and sample[1] < den.at and (sample[2] - torso.Position).Magnitude <= DEN_MINE then den.mine = true end
              end
            end
            -- (on an armor pad: it has gone shopping, and the showing is over. And a place far from where
            -- it came out is not part of its room. Seen live 2026-10-22: the trip to the armor pad 500
            -- studs off was kept as a place of the room, every room after that was too big to be one,
            -- and 16 showings in a row were let go)
            if den.at and side.atPad(torso.Position) then den.gone = true end
            local away = den.at and (torso.Position - den.first).Magnitude or 0
            if den.at and not den.gone then
              local newest = den.fresh[#den.fresh]
              -- (only where it went: the place it came out at is where it is seen to stand, and is claimed at as that)
              if (not newest or now - newest[1] >= HAUNT_STEP) and away > DEN_LEFT and away <= DH.K.DEN_FAR then
                den.fresh[#den.fresh + 1] = { now, now - den.at, torso.Position, torso.Position - den.first }
              end
              -- and where this body is beside where it came out, as a lure of its kind keeps it (see `pounceDanger`)
              local mine = B.root()
              local seen = side.seen[player]
              if mine and (mine.Position - den.first).Magnitude <= LURE_SEEN and (not seen or now - (seen.at or -math.huge) >= HAUNT_STEP) then
                if not seen then seen = {}; side.seen[player] = seen end
                seen[#seen + 1], seen.at = mine.Position - den.first, now
                if #seen > LURE_KEPT then table.remove(seen, 1) end
              end
            end
          end
          while den.list[1] and (now - den.list[1][1] > DEN_MEMORY or #den.list > DEN_KEPT) do table.remove(den.list, 1) end
          -- (and its armor: one that has just lost some is on its way to a pad, see side.padWatch)
          side.armorCheck(player, character, now)
        else
          table.clear(track)
        end
      end
    end
  end
  DH.tracks, DH.haunts, DH.hops, DH.dens = tracks, haunts, stays, dens
  DH.ambushes, DH.ambushTaken = 0, 0            -- showings shot into, and how many of those the server took a shot of
  DH.pads, DH.padTaken = 0, 0                    -- waits at an armor pad, and how many the server took a shot of
  DH.pounceTook = {}
  DH.flakTries, DH.flakTaken = 0, 0             -- claims made at where a target keeps to, and how many the server took
  DH.volleys = 0                                -- turns sent on trust, from a place a shot had just been taken from
  DH.tune = { marks = HAUNT_MARKS, shells = HAUNT_SHELLS, pairs = 24, pairShells = 10, roam = LURE_ROAM, rise = LURE_RISE }
  DH.lures, DH.lureHurt = 0, 0                  -- lures made, and how many of them were shot at
  -- Where this hub's own swarm would be about a body that stands: a cap over it and a ring round
  -- it. Claimed at until the striker has been seen to come often enough to know better.
  local LURE_BLIND = {}
  for _, ring in ipairs({ { 80, 46, 1, 0 }, { 52, 46, 4, 0.4 }, { 24, 48, 6, 0 } }) do
    local pitch = math.rad(ring[1])
    for index = 1, ring[3] do
      local yaw = (index - 1) / ring[3] * math.pi * 2 + ring[4]
      LURE_BLIND[#LURE_BLIND + 1] = Vector3.new(math.cos(pitch) * math.cos(yaw), math.sin(pitch), math.cos(pitch) * math.sin(yaw)) * ring[2]
    end
  end
  -- Where the body shows itself: somewhere new about home each time, in the open sky. A place is
  -- open when nothing is within LURE_OPEN studs of it any way, nothing under it for LURE_FLOOR,
  -- and the lines down to it from the room it will swarm in are clear. Home itself, LURE_HIGH up,
  -- when none of ten tried is.
  local FIVE = { Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0, 0, -1), Vector3.new(0, 1, 0) }
  local function lurePlace(me)
    local plain = home.Position + Vector3.new(0, LURE_HIGH, 0)
    if DH.tune.roam <= 0 then return plain end
    roam.FilterDescendantsInstances = { me, folder }
    for _ = 1, 10 do
      local yaw, out = math.random() * math.pi * 2, DH.tune.roam * math.sqrt(math.random())
      local spot = home.Position + Vector3.new(math.cos(yaw) * out, LURE_HIGH + math.random() * DH.tune.rise, math.sin(yaw) * out)
      local open = workspace:Raycast(spot, Vector3.new(0, -LURE_FLOOR, 0), roam) == nil
      for _, way in ipairs(FIVE) do
        if not open then break end
        open = workspace:Raycast(spot, way * LURE_OPEN, roam) == nil
      end
      -- (and the room over it: a line from each side of it, high and low, down to the spot)
      local top = spot + Vector3.new(0, LURE_LOW + LURE_TOP / 2, 0)
      for corner = 0, 7 do
        if not open then break end
        local turn = corner * math.pi / 4
        local from = top + Vector3.new(math.cos(turn) * LURE_BALL, (corner % 2 == 0) and 40 or -40, math.sin(turn) * LURE_BALL)
        open = workspace:Raycast(from, spot - from, roam) == nil
      end
      if open then return spot end
    end
    return plain
  end
  DH.lurePlace = lurePlace
  -- The places to claim at when the body has shown itself. A striker that goes for the body is
  -- over the place it saw the body at, and what it sees is a fifth of a second old: so right over
  -- the spot the body showed at, then over each place the body has been since, newest first (one it
  -- got to less than 0.08 s ago is left out: nobody can have seen it there), and among those the
  -- places that cover the most of where this striker has been seen to come before.
  -- (Not measured: whether the places it left less than a fifth of a second ago are ever right.
  -- What was run live claimed at them too.)
  local function lureMarks(player, spot, most, now, cover)
    local over = Vector3.new(0, 4, 0)
    local marks = { spot + over }
    local function add(mark)
      if #marks >= most then return end
      for _, other in ipairs(marks) do
        if (other - mark).Magnitude < HAUNT_APART then return end
      end
      marks[#marks + 1] = mark
    end
    local own = {}
    for index = #trail, 1, -1 do
      local sample = trail[index]
      local age = now - sample[1]
      if age > 0.7 then break end
      if age >= 0.08 and (sample[3] == "strike" or sample[3] == "spot") then
        local fresh = true
        for _, other in ipairs(own) do
          if (other - sample[2]).Magnitude < HAUNT_APART then fresh = false; break end
        end
        if fresh then own[#own + 1] = sample[2] end
      end
    end
    -- three of its own places, then one it has been seen to come to, and so on
    local nextOwn, nextSeen = 1, 1
    while #marks < most and (own[nextOwn] or cover[nextSeen]) do
      for _ = 1, 3 do
        if own[nextOwn] then add(own[nextOwn] + over); nextOwn += 1 end
      end
      if cover[nextSeen] then add(cover[nextSeen]); nextSeen += 1 end
      if not own[nextOwn] and cover[nextSeen] then add(cover[nextSeen]); nextSeen += 1 end
    end
    marks.every, marks.origins = true, 2          -- (the body is in a swarm of its own: from the two places the server may have it at)
    return marks
  end
  -- where this striker has been seen to come to round a spot, as places that cover the most of it;
  -- until enough has been seen of it, where this hub's own swarm would be
  local function lureCover(player, spot)
    local seen = arrivals[player] or {}
    local memory = {}
    for index, offset in ipairs(seen) do memory[index] = { -math.huge, spot + offset } end
    local out = DH.flak(memory, 0, spot, LURE_SEEN, 8) or {}
    if #seen < 12 then
      for _, offset in ipairs(LURE_BLIND) do out[#out + 1] = spot + offset end
    end
    return out
  end
  DH.lureMarks = lureMarks
  -- The room a hider keeps to when it shows itself, and the places a shot is claimed at through
  -- it: worked out once a showing, from where it was in the showings before (once it had left the
  -- place it came out at), as places on the map and as offsets from where it came out each time,
  -- whichever keeps to the smaller room (one that comes out somewhere new each time goes into the
  -- same room about where it came out, and that is only seen as offsets). Before anything of it has
  -- been seen: the can over where it came out, as this hub's own lure makes it. An upright can about
  -- it all, and a grid through it: every other layer half a step across, so the gaps of one lie over
  -- the places of the next; a claim takes a share of it at a time, in turn.
  local function denRoom(player, now)
    local den = dens[player]
    if not (den and den.at) or den.mine or den.gone or den.shop or now - den.at > AMBUSH_SPAN then return nil end
    if den.roomAt == den.at then return den.room end
    den.roomAt, den.room = den.at, nil
    local function bound(points)
      if #points < AMBUSH_LEAST then return nil end
      local sum = Vector3.new(0, 0, 0)
      for _, at in ipairs(points) do sum += at end
      local middle = sum / #points
      local out, low, high = 0, math.huge, -math.huge
      for _, at in ipairs(points) do
        out = math.max(out, Vector3.new(at.X - middle.X, 0, at.Z - middle.Z).Magnitude)
        low, high = math.min(low, at.Y), math.max(high, at.Y)
      end
      out, low, high = out + AMBUSH_ROOM, low - AMBUSH_ROOM, high + AMBUSH_ROOM
      local radius = math.sqrt(out * out + ((high - low) / 2) ^ 2)
      if radius > HAUNT_MOST + 30 then return nil end           -- (it ranges too far for that to be a room)
      return { middle = middle, out = out, low = low, high = high, radius = radius }
    end
    local absolute, relative = {}, {}
    for _, sample in ipairs(den.list) do
      if not sample[4] or sample[4].Magnitude <= DH.K.DEN_FAR then
        absolute[#absolute + 1] = sample[3]
        if sample[4] then relative[#relative + 1] = den.first + sample[4] end
      end
    end
    local a, r = bound(absolute), bound(relative)
    local shape = (a and r and (r.radius < a.radius and r or a)) or a or r
    local learnt = shape ~= nil
    if not shape then
      local low, high = den.first.Y + POUNCE_LOW, den.first.Y + POUNCE_HIGH
      shape = { middle = den.first, out = POUNCE_OUT, low = low, high = high, radius = math.sqrt(POUNCE_OUT ^ 2 + ((high - low) / 2) ^ 2) }
    end
    local middle, out, low, high = shape.middle, shape.out, shape.low, shape.high
    local centre = Vector3.new(middle.X, (low + high) / 2, middle.Z)
    local step = AMBUSH_GRID
    local marks = {}
    local layers = math.max(1, math.floor((high - low) / step + 0.5))
    local rise = (high - low) / layers
    local across = math.floor(out / step + 0.5) + 1
    for layer = 1, layers do
      local y = low + rise * (layer - 0.5)
      local shift = (layer % 2 == 0) and step / 2 or 0
      for ix = -across, across do
        for iz = -across, across do
          local x, z = ix * step + shift, iz * step + shift
          if x * x + z * z <= (out + step * 0.25) ^ 2 then marks[#marks + 1] = Vector3.new(middle.X + x, y, middle.Z + z) end
        end
      end
    end
    -- the heart of the room first: the first claim of a showing is there
    table.sort(marks, function(a2, b2) return (a2 - centre).Magnitude < (b2 - centre).Magnitude end)
    marks.every, marks.most = true, AMBUSH_MARKS
    den.room = { centre = centre, radius = shape.radius, since = den.at, den = marks, step = step, spot = den.first, learnt = learnt, out = out, low = low, high = high }
    return den.room
  end
  -- Where a hider that shows itself may be claiming its shots at, about where it came out: right over
  -- the spot, the places this hub's own lure claims at before it has seen anyone come (LURE_BLIND),
  -- and the places that cover where this body has been seen beside its spots before, as its lure
  -- picks them (`lureCover`: kept the same way, `side.seen`). Its claims over its own places are
  -- kept out of by POUNCE_OFF.
  local function pounceDanger(player, spot)
    local out = { spot + Vector3.new(0, 4, 0) }
    for _, offset in ipairs(LURE_BLIND) do out[#out + 1] = spot + offset end
    local seen = side.seen[player]
    if seen and #seen > 0 then
      local memory = {}
      for index, offset in ipairs(seen) do memory[index] = { -math.huge, spot + offset } end
      for _, point in ipairs(DH.flak(memory, 0, spot, LURE_SEEN, 8) or {}) do out[#out + 1] = point end
    end
    return out
  end
  DH.pounceDanger, DH.pounceSeen, DH.side = pounceDanger, side.seen, side
  DH.denRoom = denRoom
  -- the places to claim at for one that keeps to a region: picked afresh a twentieth of a second at most
  local function flakMarks(player, haunt, now)
    if haunt.den then
      -- (and where it is seen to stand this moment, first)
      if not haunt.stood then return haunt.den end
      local marks = { haunt.stood }
      for _, mark in ipairs(haunt.den) do marks[#marks + 1] = mark end
      marks.every, marks.most = true, haunt.den.most
      return marks
    end
    local kept = flaks[player]
    if kept and now - kept.at < HAUNT_STEP and now >= kept.at then return kept.marks end
    kept = { at = now, marks = DH.flak(haunts[player], now, haunt.centre, haunt.radius, math.max(DH.tune.marks, DH.tune.shells)) }
    flaks[player] = kept
    return kept.marks
  end
  -- A knocked target first (its stomp is waiting), then one that can be shot and is holding still,
  -- then one that is not, then the shield that ends soonest. The one already being worked on is kept
  -- while it is still up or down.
  -- A knocked target that someone picks up cannot be stomped while it is carried. Whoever carries
  -- it is wanted too, marked or not, for as long as they have it and a while after: they are shot
  -- ahead of anyone else who is up, and once they are down both are stomped: the one they dropped
  -- (it has been down the longer), and then them.
  -- What makes one that can be shot go before another: how soon the guns in hand knock it (up to 3),
  -- how little it has left of health and armor (up to 1), how long ago it was last killed here (up
  -- to 0.5: never, or half a minute and more), and what other files weigh in.
  local killedAt = {}                           -- per user id: when it was last killed here
  -- How much of a threat a player is to this body right now, 0 to 1: a gun out, a shot of its own in
  -- the last two seconds (the server stamps every player's last shot on their body: it reached the
  -- other client 0.04 s after, measured 2026-10-14), its mouse on this body, on where it stood or on
  -- the copy, and the ways of a bot (it hops about, or hides and comes out to show itself).
  function side.threat(player, now)
    local character = player.Character
    if not character then return 0 end
    local tool = character:FindFirstChildOfClass("Tool")
    local armed = tool ~= nil and tool:FindFirstChild("Ammo") ~= nil
    local out = armed and 0.25 or 0
    local stamp = character:GetAttribute("LastGunShotAt")
    if type(stamp) == "number" and serverNow() - stamp < 2 then out += 0.3 end
    local effects = effectsOf(character)
    local mouse = effects and effects:FindFirstChild("MousePos")
    if armed and mouse and typeof(mouse.Value) == "Vector3" then
      local mine, copy = B.root(), ghost.root
      local on = (mine and (mouse.Value - mine.Position).Magnitude <= 10) or (home and (mouse.Value - home.Position).Magnitude <= 10)
        or (copy and copy.Parent and (mouse.Value - copy.Position).Magnitude <= 10)
      if on then out += 0.3 end
    end
    local den = dens[player]
    if DH.shifty(stays[player], now) or (den and den.showings > 0) then out += 0.15 end
    return math.min(out, 1)
  end
  DH.threat = side.threat
  -- Of those that can be shot now, which goes first (Priority). Smart: how soon the guns in hand
  -- knock it, how little it has left, how long since it was last killed here (so a crowd is gone
  -- round, not the same few over and over: seen in the spec, where respawned bodies came back without
  -- armor and were killed again and again while those that had it were never got to), and how much of
  -- a threat it is; each by its weight, out of 4.5. The others put one of those first, the soonest
  -- knock after it. What other files weigh in (whoever hurt this body) goes on top.
  local function rank(player, now)
    local character = player.Character
    local me = B.character()
    if not (character and me) then return 0 end
    local health, armor, coming = vitals(character, now)
    local guns = loadout(me, now)
    local soon = 0
    if #guns > 0 then
      local turns, sure = DH.plan(guns, clock(now), health, armor, now, false, coming)
      if sure and #turns > 0 then
        local sent = {}
        for _, turn in ipairs(turns) do
          local step = turn.gun.cooldown + DH.rate.margin
          for index = 0, turn.shots - 1 do sent[#sent + 1] = { turn.at + index * step, turn.gun.hit, turn.gun.hits, turn.gun.strips } end
        end
        soon = math.clamp(1 - (DH.knockAt(sent, health, armor) - now) / 2, 0, 1)
      end
    end
    local weak = 1 - math.clamp((health + armor) / 230, 0, 1)
    local last = killedAt[player.UserId]
    local fresh = last and math.clamp((now - last) / 30, 0, 1) or 1
    local mode, bonus = O.priority, 0
    if mode == "closest" then
      local torso, from = torsoOf(character), (home and home.Position) or (B.root() and B.root().Position)
      bonus = 4 * ((torso and from) and (1 - math.clamp((torso.Position - from).Magnitude / 1000, 0, 1)) or 0) + 0.4 * soon
    elseif mode == "weakest" then bonus = 4 * weak + 0.4 * soon
    elseif mode == "threat" then bonus = 4 * side.threat(player, now) + 0.4 * soon
    elseif mode == "spread" then bonus = 4 * fresh + 0.4 * soon
    elseif mode == "random" then bonus = 4.4 * ((player.UserId * 7919 + math.floor(now / 4) * 104729) % 1000) / 1000
    else
      local total = 4 + O.spreadWeight + O.threatWeight
      bonus = 4.5 * (3 * soon + weak + O.spreadWeight * fresh + O.threatWeight * side.threat(player, now)) / total
    end
    for _, weigh in ipairs(DH.weighs) do bonus += weigh(player, "up", now) or 0 end
    return bonus
  end
  -- Pouncing on a player that has hurt the body while it did: not for a while (see POUNCE_SHY).
  side.shyOf = setmetatable({}, { __mode = "k" })
  function side.burn(player, now)
    local record = side.shyOf[player] or { count = 0, untilAt = 0 }
    record.count += 1
    record.untilAt = now + math.min(POUNCE_SHY * 2 ^ (record.count - 1), POUNCE_SHY_MOST)
    side.shyOf[player] = record
    DH.pounceHurt = (DH.pounceHurt or 0) + 1
  end
  function side.shy(player, now)
    local record = side.shyOf[player]
    return record ~= nil and now < record.untilAt
  end
  DH.pounceShy = side.shy
  -- How long before a knocked body can be stomped: one that was moving shows away from its root only
  -- after a while, one that falls from a height is waited for until it lands, and a stomp that
  -- missed keeps the next from counting for 0.55 s.
  function side.stompWait(player, now)
    local character = player.Character
    local torso = character and torsoOf(character)
    if not torso then return 0 end
    local wait = math.max(O.stompEvery, STOMP_MISS) - (now - lastStomp)
    if (pace[character] or 0) > STILL then wait = math.max(wait, SHOW_LATE - (now - (downAt[character] or now))) end
    -- In the air: one that falls slowly enough is stomped as it falls (the stomp is there now); one
    -- falling faster, or sideways, is waited for until it lands and lies still (it bounces and takes
    -- 0.55 s more), and that is how long it waits: under it to the ground, at the speed it falls.
    local velocity = torso.AssemblyLinearVelocity
    -- (its own body, this one and what is drawn here left out of the rays: not the target's filter, which may be someone else's)
    roam.FilterDescendantsInstances = { character, B.character(), folder }
    if velocity.Y < -REST_FALL or clearLine(torso.Position, torso.Position - Vector3.new(0, AIR_CLEAR, 0), roam) then
      if not (velocity.Y > -AIR_MOST and Vector3.new(velocity.X, 0, velocity.Z).Magnitude <= AIR_SIDE) then
        local ground = workspace:Raycast(torso.Position, Vector3.new(0, -2000, 0), roam)
        local fall = ground and (torso.Position.Y - ground.Position.Y) or 0
        local speed, g = math.max(-velocity.Y, 0), workspace.Gravity
        wait = math.max(wait, (-speed + math.sqrt(speed * speed + 2 * g * math.max(fall, 0))) / g + 0.55)
      end
    end
    return wait
  end
  local function choose(now)
    for _, player in ipairs(Players:GetPlayers()) do
      if player ~= LP and wanted(player, now) and DH.stateOf(player) == "down" then
        local carrier = carrierOf(player.Character)
        if carrier and carrier ~= LP then hunted[carrier.UserId] = now end
      end
    end
    local best, bestState, bestScore
    for _, player in ipairs(Players:GetPlayers()) do
      if player ~= LP and wanted(player, now) then
        local state = DH.stateOf(player)
        local score = 0
        if state == "down" then
          local _, carried = carrierOf(player.Character)
          score = (carried and 1) or (O.stomp and 30) or 5
          -- (one that will not be ready for its stomp for a while yet: anyone who can be shot goes
          -- first, and it is stomped when it is ready. In a crowd that is a knock for every wait.)
          if score == 30 and O.pipeline and not (visit and visit.player == player) and side.stompWait(player, now) > PIPE_WAIT then score = 16 end
          -- (nor does one cut short a stay at someone else that is under way: it waits its turn, it is
          -- down for 14 s. Seen in the spec: walkers, whose bodies show late, were left mid-stay for
          -- the stomp and come back to, and a crowd of them went down a third slower.)
          -- (a stay whose knock is already on its way is over in all but name: that one is left for it)
          if score == 30 and O.pipeline and visit and visit.kind == "strike" and visit.player ~= player and (visit.tried or visit.proved)
            and not (visit.lure or visit.bait or visit.den) and DH.stateOf(visit.player) == "up" and visit.character and visit.character.Parent then
            local health, armor, coming = vitals(visit.character, now)
            if not DH.sure(coming, health, armor) then score = 16 end
          end
        elseif state == "up" then
          local seen = DH.resolve(tracks[player], now, leadNow())
          score = (seen.present and seen.age >= O.seen) and 20 or 14
          -- Of those that can be shot now, the one the guns in hand knock soonest, and of two as
          -- quick, the weaker: every second spent on one is a second the others have. (Under the
          -- 5 the one being worked on is given, so nothing is left half done for another.)
          if score == 20 then score += math.min(rank(player, now), 4.5) end
          -- (nothing had a line to it a moment ago: the others first, and it again in a while)
          local blind = side.blind[player]
          if blind and now - blind < BLIND_FOR then score = 12 end
          local load = loadOf(player.Character)
          local owner = load and Players:GetPlayerFromCharacter(load)
          if owner and wanted(owner, now) then score = 27 end
        elseif state == "shield" then score = 10 - math.clamp(shieldLeft(player.Character, now), 0, SHIELD) end
        -- (the one a stay has been begun at is kept: not one that was only looked at first)
        if O.stick and player == DH.target and (state == "up" or state == "down") and visit ~= nil and visit.player == player then score += 5 end
        if not bestScore or score > bestScore then best, bestState, bestScore = player, state, score end
      end
    end
    return best, bestState
  end
  -- The target list on screen: the one in hand, then the rest in the order they would be taken.
  side.LINEUP = { up = "up", down = "knocked", shield = "shield", dead = "dead", loading = "loading", none = "-", gone = "left" }
  function side.lineupText(now)
    local rows = {}
    for _, player in ipairs(Players:GetPlayers()) do
      if player ~= LP and wanted(player, now) then
        local state = DH.stateOf(player)
        local character = player.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        local order = (player == DH.target and 100) or (state == "down" and 60) or (state == "up" and 40 + rank(player, now))
          or (state == "shield" and character and 20 - math.clamp(shieldLeft(character, now), 0, SHIELD)) or 0
        rows[#rows + 1] = { order, string.format("%s %-18s %-8s %3d hp +%-3d  threat %.1f", player == DH.target and ">" or " ", string.sub(player.Name, 1, 18), side.LINEUP[state] or state,
          humanoid and math.floor(humanoid.Health + 0.5) or 0, character and armorOf(character) or 0, side.threat(player, now)) }
      end
    end
    table.sort(rows, function(a, b) return a[1] > b[1] end)
    local out = {}
    for index = 1, math.min(#rows, 5) do out[index] = rows[index][2] end
    if #rows > 5 then out[#out + 1] = string.format("  and %d more", #rows - 5) end
    return table.concat(out, "\n")
  end
  -- the box where the server has this body: where it was as long ago as the server is behind
  function side.showServer(now)
    local box = side.serverBox
    if not box then return end
    local sample
    if O.desync and moving() and pinned.mode and pinned.mode ~= "void" then
      for index = #trail, 1, -1 do
        if now - trail[index][1] >= lag() then sample = trail[index]; break end
      end
    end
    if sample and sample[3] ~= "void" then
      box.CFrame = CFrame.new(sample[2])
      box.Color = O.tracerColor
      if box.Transparency ~= 0.35 then box.Transparency = 0.35 end
    elseif box.Transparency ~= 1 then
      box.Transparency = 1
    end
  end
  local function tally(now)
    for _, player in ipairs(Players:GetPlayers()) do
      local character = player.Character
      -- (one knocked far off the map falls out of the world, which takes it five seconds and more: that is a kill too)
      local fell = character and engaged[character] and downAt[character] and downAt[character] - engaged[character] < 3 and now - engaged[character] < 16
      if character and engaged[character] and not counted[character] and (now - engaged[character] < 5 or fell) and DH.stateOf(player) == "dead" then
        counted[character] = true
        killedAt[player.UserId] = now
        DH.kills += 1
        feed(string.format("KILL  %s  [%d / %d]", player.Name, DH.kills, DH.deaths))
        onTargets:fire()
        onKill:fire(player)
      end
    end
  end

  -- ---------------------------------------------------------------- a stay at a target
  -- A stay with a try still in the air is kept aside until its answer has come: what the server took
  -- has to go on the books whatever became of the target (most often it was knocked by that shot).
  local function drop()
    if visit and visit.tried and not visit.proved then
      limbo = visit
      limbo.expires = os.clock() + 0.6
    end
    visit = nil
  end
  local function leave()
    drop()
    pin("void")
  end
  -- how long the server's answer to a shot takes to get back here: guessed from the ping until one has been timed
  local function answerTime() return DH.answer or (ping() * 2 + 0.05) end
  -- A try is a gun's whole turn: its first shot and the ones the server will hold behind it, all sent
  -- together, so the held ones are in before anything can change. The next try waits for the answer
  -- to the last, so that a turn is not taken twice; where answers are slow (a far server) tries
  -- overlap instead, but never by more shots than the server holds: any on top of that it throws away.
  local function retryGap(stay)
    -- (a lure has a third of a second: a slow gun's turn cannot be taken twice in that, so it is tried for again at once)
    if stay.lure and stay.cooldown >= 0.3 then return RETRY * 2 end
    -- (so has a shot into the room of one that is showing itself; what the server holds of a turn it throws the rest of away)
    if stay.den or stay.pad then return AMBUSH_RETRY end
    local answer = answerTime() + 0.02
    return math.max(RETRY, math.min(answer, 0.08), answer * stay.shots / math.max(math.min(1 + stay.queue, stay.before), 1))
  end
  -- One try. Sent when the last one has had its chance; after TRIES the place is given up.
  local function attempt(stay, gun, shots, origins, hits, part, now, health, armor)
    if stay.tried and now - stay.triedAt < retryGap(stay) then return end
    if (stay.tries or 0) >= TRIES then stay.failed = true; return end
    if not stay.tried then
      -- A try of this same gun from the stay before may still be unanswered (`limbo`). The server
      -- answers with one count of rounds: left as two stays, one turn it took was put on the books
      -- twice (found by the spec in a long exchange: a turn at 2.47 that the server never fired).
      -- At the same body the two are one turn, whichever try it takes: the old tries are carried
      -- over. At another body the old one is given the moment its answer needs first.
      if limbo and limbo ~= stay and limbo.tool == gun.tool then
        if limbo.character ~= stay.character then return end
        stay.before, stay.sends, stay.carried = limbo.before, table.clone(limbo.sends), true
        limbo = nil
      else
        stay.before, stay.sends, stay.carried = numberOf(gun.tool, "Ammo", 0), {}, nil
      end
      stay.shots = math.max(shots, 1)
      stay.health, stay.armor = health, armor
      stay.gun, stay.tool, stay.cooldown, stay.queue, stay.hit, stay.hits = gun.name, gun.tool, gun.cooldown, gun.queue, gun.hit, gun.hits
    end
    if not claim(gun, stay.shots, origins, hits, part) then return end
    if stay.flak then DH.flakTries += 1 end
    stay.tried, stay.triedAt, stay.tries = true, now, (stay.tries or 0) + 1
    stay.sends[#stay.sends + 1] = now
    if O.tracers then tracer(origins[1], hits[1]) end
  end
  -- Has the server taken one of the tries? It says so by the ammo count. When it did is read from
  -- the stamp it leaves on the character (its own clock), or failing that worked back from the ping.
  -- Whatever has happened to the target since, what it took is put on the books here: which gun is
  -- busy until when, what it still holds, and what is on its way to the body it was sent at.
  local function settleStay(stay, now)
    if not (stay and stay.tried and not stay.proved and stay.tool and stay.tool.Parent) then return false end
    local gone = stay.before - numberOf(stay.tool, "Ammo", 0)
    if gone <= 0 then return false end
    local me = B.character()
    local stamp, gun = me and me:GetAttribute("LastGunShotAt"), me and me:GetAttribute("LastFiredGun")
    local step = stay.cooldown + DH.rate.margin
    local at
    if type(stamp) == "number" and gun == stay.gun then at = now - (serverNow() - stamp) - (gone - 1) * stay.cooldown end
    if not at or at > now or at < stay.sends[1] - 0.05 then at = math.max(stay.sends[1], stay.triedAt - ping()) end
    -- which try that was: the last one sent before it fired; it and every one after reached a good place
    local first, tries = stay.sends[1], 0
    for _, sent in ipairs(stay.sends) do
      if sent <= at + 0.005 then first = sent end
    end
    for _, sent in ipairs(stay.sends) do
      if sent >= first - 1e-6 then tries += 1 end
    end
    local shots = math.min(tries * stay.shots, 1 + stay.queue, stay.before)
    -- How long the server needed to have the body here. Only a try made as soon as the last timing
    -- allowed says anything about that: one made after waiting for something else (a shield, a gun
    -- cooling down) would have been taken whatever the server needed.
    local arrived = now - settledFor(now)
    if not stay.bait and not stay.flak and not stay.carried and stay.sends[1] - arrived <= lag() + 0.02 then
      if first > stay.sends[1] + 1e-6 then
        -- (a try can be refused for other reasons, a target that moved for one: so no single stay
        -- moves the figure far, and it never leaves what was measured, 0.10 to 0.23 s, by much)
        local took = math.min(first - arrived, lag() + 0.1)
        DH.lag = math.clamp(lag() * 0.6 + took * 0.4, ARRIVE, LAG_MOST)
      else
        -- taken at the first try: it may have been good sooner, so the next stay tries a little sooner
        DH.lag = math.max(ARRIVE, lag() - RETRY * 0.75)
      end
    end
    DH.answer = DH.answer and (DH.answer * 0.7 + (now - first) * 0.3) or (now - first)
    DH.taken += shots
    if stay.flak then DH.flakTaken += 1 else DH.early += (#stay.sends - tries) * stay.shots end
    if stay.den then DH.ambushTaken += 1 end
    if stay.pad then DH.padTaken += 1 end
    -- (how long after the showing was first seen a pounce was taken: the last 20)
    if stay.pounce then table.insert(DH.pounceTook, 1, first - stay.began); DH.pounceTook[21] = nil end
    stay.proved, stay.provedAt, stay.firstAt = true, now, first
    fired[stay.gun] = { at = first, shots = shots, step = step }
    estimate[stay.gun] = stay.before - shots
    lastGun = stay.gun
    if stay.kind == "strike" then
      expect(stay.character, { cooldown = stay.cooldown, hit = stay.hit, hits = stay.hits }, shots, first, stay.health, stay.armor)
      engaged[stay.character] = now
      stay.done[stay.gun] = true
    end
    if #onShot.list > 0 then onShot:fire(stay.gun, shots, first) end
    return true
  end
  local function settle(now)
    if limbo then
      if settleStay(limbo, now) then
        -- answered after its target had dropped under it: the body has not moved, so the place over it is proven too
        if visit and visit.after == limbo and hopAt <= limbo.sends[#limbo.sends] then visit.proved, visit.provedAt = true, now end
        limbo = nil
      elseif now > limbo.expires then
        limbo = nil
      end
    end
    settleStay(visit, now)
  end
  -- A gun's turn, sent from a place already proven: all of it at once, the first to fire and the rest to be held.
  local function volley(gun, shots, origins, hits, part, now, character, health, armor)
    local rounds = numberOf(gun.tool, "Ammo", 0)
    if not claim(gun, shots, origins, hits, part) then return false end
    DH.volleys += 1
    if O.tracers then tracer(origins[1], hits[1]) end
    fired[gun.name] = { at = now, shots = shots, step = gun.cooldown + DH.rate.margin }
    estimate[gun.name] = rounds - shots
    DH.taken += shots
    lastGun = gun.name
    expect(character, gun, shots, now, health, armor)
    engaged[character] = now
    if #onShot.list > 0 then onShot:fire(gun.name, shots, now) end
    return true
  end
  -- the reach of the shortest chosen gun that can fire: the body has to be inside it
  local function reachOf(guns)
    local reach = math.huge
    for _, gun in ipairs(guns) do
      if gun.ammo > 0 then reach = math.min(reach, gun.range) end
    end
    return reach == math.huge and 200 or reach
  end
  local function entry(guns, name)
    for _, gun in ipairs(guns) do
      if gun.name == name then return gun end
    end
    return nil
  end
  -- Cross-fire. While the body is at one target (over its body for the stomp, or waiting for it to
  -- drop), a gun that is free is fired at another hunted player in reach, if one turn of it knocks
  -- them: they are stomped after this one. Sent on trust, as a volley is, and only from a place the
  -- body has held longer than the server needs to have it there; if the rounds have not gone down
  -- by the time an answer takes, the turn is taken off the books again.
  -- side.crossings: those turns until each is answered, { gun, tool, before, at, due, held, turnAt, character, shots, batch }
  --
  -- The salvo (2026-10-15). A gun whose shot has just been fired may be sent its next one at once:
  -- the server holds it and fires it a cooldown later, and checks nothing again then (measured: two
  -- Rifle shots sent together with the body gone to the void at once were taken at +0.02 and +1.32
  -- s; one held shot knocked a target that had by then gone 4,400 studs off). So from one place, the
  -- shot each gun is holding goes at someone else in reach who stands still for that long: a
  -- crowd goes down a gun's queue at a time, not a stay at a time. Each gun one shot at a time here,
  -- and only once its count of rounds shows every shot already put on its books, so the next drop
  -- in it is this one's answer.
  DH.crossed, DH.crossTaken, DH.salvoHeld = 0, 0, 0
  -- how far ahead a held shot may be sent at a body: one that stands, Salvo wait; one that moves, as
  -- long as it stays inside the slack of a hit, the server's own lag taken off
  function side.holdFor(seen)
    if not O.salvo then return 0 end
    if seen.kind == "still" then return O.salvoWait end
    local speed = seen.velocity and seen.velocity.Magnitude or 0
    if seen.kind ~= "moving" or speed < 1 then return 0 end
    return math.clamp((HIT_SLACK - 6) / speed - lag(), 0, O.salvoWait)
  end
  function side.cross(me, now, current)
    if not O.cross or settledFor(now) < lag() + 0.08 or flagOf(effectsOf(me), "Reload") then return false end
    -- (not while a try is in the air: the server may take it at any moment, and a shot of another gun
    -- inside a tenth of a second of it is lost. Found by the spec: a Drum try taken 0.04 s before a crossing.)
    if limbo or (visit and visit.tried and not visit.proved) then return false end
    local root = B.root()
    if not root then return false end
    -- (not a gun whose try is still unanswered, nor one already crossing: its rounds are how that answer is read)
    local busy = (limbo and limbo.gun) or (visit and visit.tried and not visit.proved and visit.gun) or nil
    local crossing = {}
    for _, item in ipairs(side.crossings) do crossing[item.gun] = true end
    local near = {}
    for _, player in ipairs(Players:GetPlayers()) do
      if player ~= LP and player ~= current and wanted(player, now) and DH.stateOf(player) == "up" then
        local torso = torsoOf(player.Character)
        if torso then near[#near + 1] = { player, (torso.Position - root.Position).Magnitude } end
      end
    end
    if #near == 0 then return false end
    table.sort(near, function(a, b) return a[2] < b[2] end)
    local guns = loadout(me, now)
    -- (the hardest-hitting first: of two that knock it, the one that leaves the lighter free)
    table.sort(guns, function(a, b) return a.hits * a.hit > b.hits * b.hit end)
    local sent = false
    for index = 1, math.min(#near, 6) do
      local player = near[index][1]
      local character = player.Character
      local seen = DH.resolve(tracks[player], now, leadNow())
      local fast = seen.present and seen.kind == "moving" and seen.velocity.Magnitude > FOLLOW
      if seen.present and seen.age >= O.seen and seen.kind ~= "jitter" and not fast and not DH.shifty(stays[player], now) then
        local aim = (O.part == "head" and character:FindFirstChild("Head")) or torsoOf(character)
        local hit = aim.Position + seen.shift
        local health, armor, coming = vitals(character, now)
        if not DH.sure(coming, health, armor) then
          for _, gun in ipairs(guns) do
            local handle = gun.tool:FindFirstChild("Handle")
            if gun.ammo > 0 and gun.name ~= busy and not crossing[gun.name] and handle and (hit - root.Position).Magnitude <= gun.range
              and numberOf(gun.tool, "Ammo", 0) <= gun.ammo then
              -- when it can fire one more: now, or held behind the turn it is firing
              local step = gun.cooldown + DH.rate.margin
              local onClock = clock(now)
              local turn = fired[gun.name]
              local at, held
              if gun.idleAt <= now + 1e-3 and not inTheWay(onClock, gun.name, now, 1, step) then
                at = now
              elseif turn and turn.shots < 1 + gun.queue then
                local due = turn.at + turn.shots * turn.step
                -- (clear of the other guns both when it is sent and when it fires: the server drops a shot of
                -- one gun that reaches it inside a tenth of a second of another's, held or not)
                if due > now and due - now <= side.holdFor(seen) and not inTheWay(onClock, gun.name, due, 1, step, HELD_SLACK)
                  and not inTheWay(onClock, gun.name, now, 1, step) then at, held = due, true end
              end
              -- and does one shot of it then knock them
              local hits = table.clone(coming)
              if at then hits[#hits + 1] = { at, gun.hit, gun.hits, gun.strips } end
              if at and DH.knockAt(hits, health, armor) < math.huge then
                ignoring(character)
                local origins, ripe = muzzles(handle, now, hit, gun.range)
                if ripe and #origins > 0 then
                  local before = numberOf(gun.tool, "Ammo", 0)
                  if claim(gun, 1, origins, marks(hit, seen), aim) then
                    if held then
                      turn.loose = turn.loose or turn.shots
                      turn.shots += 1
                    else
                      fired[gun.name] = { at = now, shots = 1, step = step }
                    end
                    estimate[gun.name] = gun.ammo - 1
                    DH.taken += 1
                    lastGun = gun.name
                    expect(character, gun, 1, at, health, armor)
                    engaged[character] = at
                    side.crossings[#side.crossings + 1] = { gun = gun.name, tool = gun.tool, before = before, at = now, due = at, held = held, turnAt = held and turn.at or now,
                      character = character, shots = 1, batch = pending[character] }
                    DH.crossed += 1
                    if held then DH.salvoHeld += 1 end
                    crossing[gun.name] = true
                    sent = true
                    if O.tracers then tracer(origins[1], hit) end
                    if #onShot.list > 0 then onShot:fire(gun.name, 1, at) end
                    break
                  end
                end
              end
            end
          end
        end
      end
    end
    return sent
  end
  -- (a gun with one of these still unanswered: nothing else is tried with it, or its answer could be read as the other's)
  function side.crossingGun(name)
    for _, item in ipairs(side.crossings) do
      if item.gun == name then return true end
    end
    return false
  end
  -- (answered: the rounds went down; or not by the time its answer would have come, and it comes off the books)
  function side.settle(now)
    for index = #side.crossings, 1, -1 do
      local crossing = side.crossings[index]
      local tool = crossing.tool
      local left = tool and tool.Parent and numberOf(tool, "Ammo", 0) or nil
      if left and left < crossing.before then
        DH.crossTaken += 1
        table.remove(side.crossings, index)
      elseif not left or now - math.max(crossing.at, crossing.due) > answerTime() + 0.15 then
        local turn = fired[crossing.gun]
        if turn and turn.at == crossing.turnAt then
          if crossing.held then turn.shots = math.max(turn.shots - 1, 1) else fired[crossing.gun] = nil end
        end
        estimate[crossing.gun] = nil
        if pending[crossing.character] == crossing.batch then pending[crossing.character] = nil end
        if engaged[crossing.character] == crossing.due then engaged[crossing.character] = nil end
        DH.taken -= crossing.shots
        table.remove(side.crossings, index)
      end
    end
  end
  -- Is this player following the body about? Out in the void nobody is near by chance: one seen
  -- close to where the body has just been is coming after it (what it sees of the body is a fifth of
  -- a second old, and what is seen of it another fifth, so it is near where the body was, not is).
  local chased = {}                             -- per player: frames running it was seen at the body's trail, and when last
  local readAt = setmetatable({}, { __mode = "k" })   -- per player: when it was last where it could be read to be
  local huntedAt = setmetatable({}, { __mode = "k" })  -- per player: when it was last looked at to be shot
  local function atTrail(player, now)
    if pinned.mode ~= "void" then return false end
    -- in the far void anything near is a follower; in a cloud round the target only one right on the body's heels is
    local near = O.wait == "void" and CHASE or 30
    local track = tracks[player]
    local last = track and track[#track]
    if not last or now - last[1] > 0.1 then return false end
    for index = #trail, 1, -1 do
      local sample = trail[index]
      if now - sample[1] > 0.9 then break end
      -- only where the body was while it was out there: near where it struck from, anyone is.
      -- (A billion studs out a position is only stored to the nearest hundred or so: that is allowed for.)
      if sample[3] == "void" and now - sample[1] > 0.15 and (sample[2] - last[2]).Magnitude <= near + sample[2].Magnitude * 6e-7 then return true end
    end
    return false
  end
  local function chasing(player, now)
    local seen = chased[player]
    if not seen then seen = {}; chased[player] = seen end
    while seen[1] and now - seen[1] > CHASE_SPAN do table.remove(seen, 1) end
    if not atTrail(player, now) then return false end
    seen[#seen + 1] = now
    return #seen >= CHASE_SEEN and now - seen[1] >= CHASE_LEAST
  end
  DH.chasing = chasing
  -- One frame of shooting at a target that is up (or about to be: its shield is running out).
  local function strike(player, state, me, now)
    local character = player.Character
    local torso = torsoOf(character)
    local aim = (O.part == "head" and character:FindFirstChild("Head")) or torso
    local seen = DH.resolve(tracks[player], now, leadNow())
    -- One that hops is not where it is seen standing for a moment: it is only taken to have stopped
    -- once it has stayed half as long again as it has stayed anywhere lately.
    local shifty = DH.shifty(stays[player], now)
    local there = seen.present and seen.age >= O.seen and not (shifty ~= nil and seen.age < math.clamp(shifty.hold * 1.5 + 0.1, HAUNT_STILL, HAUNT_STOOD))
    -- where it comes to when the body shows itself is remembered, from the spot the body showed at
    if lureSpot and now - lureSeen < 1 and (torso.Position - lureSpot).Magnitude <= LURE_SEEN then
      local list = arrivals[player]
      if not list then list = {}; arrivals[player] = list end
      local offset = torso.Position - lureSpot
      if #list == 0 or (list[#list] - offset).Magnitude > 3 then
        list[#list + 1] = offset
        if #list > LURE_KEPT then table.remove(list, 1) end
      end
      if visit and visit.lure then visit.came = true end
    end
    -- (how long it has gone unread is counted while it is being hunted: after a pause, its death and
    -- respawn for one, the count starts again. Seen live: a lure the moment a flyer was up again.)
    if there or now - (huntedAt[player] or -math.huge) > 0.3 then readAt[player] = now end
    huntedAt[player] = now
    -- One that is on no path but keeps to a region (a swarm about someone, a flicker between
    -- places): it is taken to be in that region, and shot at where in it it has been.
    if O.flak and not there and (shifty ~= nil or now - (readAt[player] or -math.huge) > HAUNT_UNREAD) then
      local haunt = DH.haunt(tracks[player], now)
      if haunt then
        seen = { present = true, kind = "haunt", since = haunt.since, age = now - haunt.since, aim = haunt.centre, middle = haunt.centre,
          velocity = Vector3.new(0, 0, 0), shift = haunt.centre - aim.Position, haunt = haunt }
        there = true
      end
    end
    -- One that hides off the map and has just come out to show itself: it is taken to be in the
    -- room it went into the other times, and shot at all through it.
    -- From far off, with the guns that reach: whoever shows a body claims its own shots at where
    -- a striker comes to, about the place it showed at and where it has just been. Out of that, or
    -- not at all (a shotgun does not reach from there).
    local guns = loadout(me, now)
    if O.ambush and state == "up" and not (visit and (visit.lure or visit.bait)) then
      local room = denRoom(player, now)
      -- (one stay a showing: if that place gives nothing, the next showing gets another)
      if room and not (visit and visit.den) and dens[player].spentAt == room.since then room = nil end
      if room then
        -- A gun one turn of which knocks it: from beside the room (the pounce). Else the guns that
        -- reach from afar, from where its own claims do not go. Neither: not this time.
        local health, armor, coming = vitals(character, now)
        local one
        if O.pounce and not side.shy(player, now) then
          for _, gun in ipairs(guns) do
            if gun.ammo > 0 then
              local turns, sure = DH.plan({ gun }, clock(now), health, armor, now, false, coming)
              if sure and #turns == 1 and turns[1].shots == 1 and (not one or gun.hits * gun.hit > one.hits * one.hit) then one = gun end
            end
          end
        end
        local long = {}
        for _, gun in ipairs(guns) do
          if gun.range >= AMBUSH_RANGE and gun.ammo > 0 then long[#long + 1] = gun end
        end
        -- (the can before anything of where it goes has been seen is for the pounce only: from afar, a
        -- room is only shot into once it is known)
        if one then guns, room.pounce = { one }, true
        elseif #long > 0 and room.learnt then guns, room.pounce = long, false
        else room = nil end
      end
      if room then
        -- (still standing where it came out: that first)
        room.stood = (there or (aim.Position - room.spot).Magnitude < 4) and aim.Position or nil
        seen = { present = true, kind = "haunt", since = room.since, age = now - room.since, aim = room.centre, middle = room.centre,
          velocity = Vector3.new(0, 0, 0), shift = room.centre - aim.Position, haunt = room }
        there = true
      end
    end
    DH.seen = seen
    -- one that keeps moving, fast: it is ridden with
    local fast = seen.present and seen.kind == "moving" and seen.velocity.Magnitude > FOLLOW
    local held, every = O.stance == "hold", O.fire == "all"
    local name = player.Name
    lastTarget = player
    if visit and (visit.player ~= player or visit.character ~= character or visit.kind ~= "strike") then drop() end
    -- (a stay made for one that stood there is no use once it is only known to keep to a region: that is another kind of stay)
    if visit and seen.haunt and not visit.flak and not visit.bait and not visit.pad then drop() end
    -- Nor is one made for a target that has since turned out to hop. Seen live: a short hop is drawn
    -- as a glide, a glide reads as a moment of flight, and the stay went along with it from place to
    -- place as if with a flyer, trying at where it had just been (35 tries in 47 thrown away).
    if visit and shifty ~= nil and not there and not visit.flak and not visit.bait and not visit.lure and not visit.pad then drop() end
    -- (it has lost armor and will be at a pad: an ambush that has had its shot taken gives way to that)
    side.padNow = O.padTrap and ((state == "up" and side.padWatch(player, character, now)) or (state == "shield" and side.padShield(player, character, now))) or nil
    if visit and side.padNow and visit.den and visit.proved then drop() end
    -- a body that has hopped since its place was proven has the new one to prove
    -- (a swarm is somewhere new all the time, and the hop from it to over the body is part of it:
    -- what the server took, it took)
    if visit and visit.proved and hopAt > visit.provedAt and not visit.swarm then visit.proved, visit.tried, visit.tries, visit.failed = nil, nil, 0, nil end
    local hit = aim.Position + (seen.present and seen.shift or Vector3.new(0, 0, 0))
    if visit and visit.edge and visit.kind == "strike" and visit.player == player and visit.character == character then hit = aim.Position + visit.edge end
    local health, armor, coming = vitals(character, now)
    if not visit then
      -- a target that will not hold still for a moment cannot be hit: what is seen of it is a tenth
      -- of a second old, and the server wants the hit within 22 studs of where it has it
      -- A follower is where the body was a moment ago, not where it will stay: what is seen of it
      -- holding still is already out of date, so for a few seconds it is only ever baited.
      if chasing(player, now) then followers[player] = now end
      local follows = followers[player] ~= nil and now - followers[player] < 3
      if side.padNow and side.padCan(guns, character, now, every) then
        local from = side.padPlace(me, side.padNow, reachOf(guns))
        if from then
          local humanoid = me:FindFirstChildOfClass("Humanoid")
          visit = { kind = "strike", player = player, character = character, began = now, done = {}, pad = side.padNow, from = from,
            upto = select(2, side.padWatch(player, character, now)) + DH.PAD.WATCH, life = (humanoid and humanoid.Health or 0) + armorOf(me) }
          DH.pads += 1
          pin("spot", from)
          setStatus("waiting at the pad: " .. name)
          return
        end
      end
      if (state == "up" or shifty ~= nil) and (follows or not there) then
        -- One that follows the body about never holds still while the body does not. So the body
        -- stops, at home on the ground, and shoots at its own place: the follower arrives there, and
        -- the first try the server takes is the moment it has the follower in reach of it.
        -- (with the lure on a follower is lured: see below. Standing still next to one that shoots back is the worse way.)
        if state == "up" and O.bait and not O.lure and home and now - baitAt >= baitRest and follows and #DH.plan(guns, clock(now), health, armor, now, every, coming) > 0 then
          visit = { kind = "strike", player = player, character = character, began = now, done = {}, bait = home.Position }
          pin("spot", visit.bait)
          setStatus("baiting: " .. name)
          return
        end
        -- One that hides far off and only comes out to strike what it sees standing: it is shown
        -- something. The body stands over home for a blink (less than a striker needs to get a shot
        -- taken), then goes up into a swarm of its own and claims its shots at where the striker
        -- comes to. See LURE_SHOW for what was measured. One that follows the body about is off the
        -- map with it, and is dealt with the same way: it comes to where the body showed, and then
        -- to each place the body has just been.
        local away = home and (torso.Position - home.Position) or Vector3.new(0, 0, 0)      -- (no home: nowhere to show a body)
        local hush = dens[player] and ((dens[player].shownAt and now - dens[player].shownAt < LURE_HUSH) or dens[player].showings >= DH.PAD.LURERS)
        if state == "up" and O.lure and home and now >= lureAt and now - readAt[player] > (lureIdle[player] == nil and LURE_FIRST or LURE_AFTER) and not hush
          and (away.Y > LURE_DEEP or away.Y < -LURE_UNDER or Vector3.new(away.X, 0, away.Z).Magnitude > LURE_FAR)
          and not flagOf(effectsOf(me), "Reload") and #DH.plan(guns, clock(now), health, armor, now, every, coming) > 0 then
          local spot = lurePlace(me)
          local top = math.clamp(reachOf(guns) - 8, LURE_LOW + 40, LURE_TOP)
          local humanoid = me:FindFirstChildOfClass("Humanoid")
          visit = { kind = "strike", player = player, character = character, began = now, done = {}, lure = spot, flak = true,
            centre = spot + Vector3.new(0, (LURE_LOW + top) / 2, 0), half = (top - LURE_LOW) / 2, life = (humanoid and humanoid.Health or 0) + armorOf(me) }
          DH.lures += 1
          lureSpot, lureSeen = spot, now
          lureAt = now + lureShow + LURE_FIRE + LURE_REST       -- (however this one ends, none sooner than that)
          pin("spot", spot)
          setStatus("luring: " .. name)
          return
        end
        pin("void")
        -- A gun that has run dry is reloaded while there is nothing to shoot at. (Reloading was
        -- for between kills, or when every gun was dry: against one that hides and only shows
        -- itself, the Rifle was empty after three shots and stayed so, the other gun having
        -- rounds in it, and nothing was left that reaches from where it is safe to shoot.)
        if state == "up" and now - (readAt[player] or now) > RELOAD_IDLE and reloadOne(not side.shortTurn(me, now)) then return end
        setStatus("waiting: " .. name .. " (not holding still, void)")
        return
      end
      if state == "up" and not held and DH.sure(coming, health, armor) then
        pin("void")
        setStatus("killing: " .. name .. " (shots on their way, void)")
        return
      end
      local turns, sure = DH.plan(guns, clock(now), health, armor, now, every, coming)
      if #turns == 0 then
        pin("void")
        setStatus("killing: " .. name .. " (void)")
        return
      end
      -- be there just as the first gun can fire, and as the shield runs out
      local wait = turns[1].at - now - lag()
      -- (a swarm can afford to be early at a shield; a region is shot into from one place, where nobody should be for long)
      if state == "shield" then wait = math.max(wait, shieldLeft(character, now) - lag() - O.shieldLead - (not seen.haunt and side.early(player, now) or 0)) end
      if wait > 0 and not (held and state == "up") then
        pin("void")
        setStatus((state == "shield" and "waiting: " or "killing: ") .. name .. " (void)")
        return
      end
      -- at where the server has it: for one that is moving, that far along its path
      local centre = seen.present and seen.aim or torso.Position
      -- (the kind of place this stay is made from: From, or the one Cycle is on, or what Adaptive picks for this target)
      side.pick(player, seen, now)
      -- A stay that will knock is made from straight over them, whatever place was asked for: it
      -- is the one place a stomp counts from, and proven there by its own shot the stomp can go the
      -- moment they drop (0.09 to 0.12 s after, against half a second for a trip of its own).
      -- (not for a strafe: one picked to go round them goes round them for this one too, and the stomp follows by a short hop)
      local finishing = sure and O.stomp and O.finish == "above" and not swarms() and not seen.haunt and not STRAFES[side.kindNow or O.hover]
      local inside = O.bunker and not (seen.haunt and seen.haunt.den) and side.bunker(character, seen.present and seen.aim or torso.Position, hit, reachOf(guns) - (seen.haunt and seen.haunt.radius or 0)) or {}
      if #inside > 0 then finishing = false end
      -- (riding, the shot comes from where the body was a moment ago: that much is kept back from the reach)
      local reach = reachOf(guns)
      if fast then reach = math.max(reach - seen.velocity.Magnitude * 0.15 / 0.8, 12) end
      -- A region is shot into from where every part of it is in reach. From one place, as far off as
      -- that allows: every claim then goes on where the hit may be (5 tries in 6 were taken). But a
      -- body that stands is shot by anyone who shoots back at what they see (measured: 51 hits in
      -- 14 s of standing there), so with Frenzy on, or From set to Swarm, it is done out of a swarm
      -- about the middle of the region, claimed from the two places the server may have the body at.
      if seen.haunt and not seen.haunt.pounce then reach = math.max(reach - seen.haunt.radius, 12) end
      if seen.haunt and seen.haunt.pounce then seen.haunt.danger = pounceDanger(player, seen.haunt.spot) end
      if #inside > 0 then
        pool.list, pool.at, pool.owner, pool.blind, pool.column, pool.swarm, pool.close, pool.strafe = inside, os.clock(), character, false, false, false, false, nil
        pool.bunker = true
      else
        pool.bunker = nil
        refreshPool(character, centre, hit, reach, (finishing and "above") or (seen.haunt and ((seen.haunt.den and (seen.haunt.pounce and "pounce" or "afar")) or (swarms() and "swarm") or "far")) or nil, seen.haunt)
        -- (from inside a wall, a region is shot into for nothing; from out in the open, the body is
        -- what gets shot: seen live, all five deaths of a minute against five came standing there)
        if O.bunker and not O.flakOpen and seen.haunt and not seen.haunt.den then pool.blind = true end
      end
      -- (nothing sees it: inside a wall, or behind one. A point near it out in the open, and the places that see that)
      local edge
      if pool.blind and O.walls and not seen.haunt then
        edge = side.edge(character, aim)
        if edge then
          local from = O.bunker and side.bunker(character, centre, edge, reach) or {}
          if #from > 0 then
            pool.list, pool.at, pool.owner, pool.blind, pool.column, pool.swarm, pool.close, pool.strafe = from, os.clock(), character, false, false, false, false, nil
            pool.bunker = true
          else
            refreshPool(character, centre, edge, reach, finishing and "above" or nil)
            side.openOnly(centre, edge)
          end
          if pool.blind then edge = nil else hit = edge end
        end
      end
      swarm.offset = nil
      if pool.close then side.indoors[player] = now elseif not pool.blind then side.indoors[player] = nil end
      if pool.blind then side.blind[player] = now end
      if pool.blind then
        pin("void")
        setStatus("no clear line: " .. name)
        return
      end
      visit = { kind = "strike", player = player, character = character, began = now, done = {}, centre = centre, flak = seen.haunt ~= nil,
        den = seen.haunt ~= nil and seen.haunt.den ~= nil, pounce = seen.haunt ~= nil and seen.haunt.pounce == true, rot = 0 }
      if visit.den and dens[player] then dens[player].spentAt = dens[player].at end
      if visit.den then DH.ambushes += 1 end
      if visit.pounce then
        local mine = me:FindFirstChildOfClass("Humanoid")
        visit.life = (mine and mine.Health or 0) + armorOf(me)
      end
      visit.above = finishing and pool.column and O.hover ~= "above"
      visit.swarm = pool.swarm
      visit.close = pool.close
      visit.edge = edge and (edge - aim.Position) or nil
      visit.bunker = pool.bunker
      visit.rode = now
      pinned.offset = visit.bunker and side.fresh(centre, pool.list, now) or pool.list[math.random(#pool.list)]
    elseif visit.lure or visit.pad then
      -- (a lure runs by the clock, and so does a wait at a pad: see below)
    elseif not visit.bait then
      -- A target that has gone from where this stay was made for (it hopped off, or was only ever
      -- passing), or a place the server never took a shot from in the time that should take: the stay
      -- is over. Going after it would only be following something that may be following back.
      local at = seen.present and seen.aim or torso.Position
      -- (riding, a frame or two in which its path could not be read is ridden through, on the way the body was going)
      if fast then visit.fastAt = now end
      local riding = fast or (visit.fastAt ~= nil and now - visit.fastAt < 0.2)
      local gone = ((at - visit.centre).Magnitude > 2 * REACH and (visit.bunker or not riding)) or (visit.flak == true and not seen.haunt)
        or (visit.den == true and now - visit.began > (visit.pounce and POUNCE_STAY or AMBUSH_STAY))
      -- (the time a place has had to prove itself runs from when the target could first be shot:
      -- a swarm is at a shielded one a second early, and was being given up as the shield went)
      if state == "up" and not visit.upAt then visit.upAt = now end
      if gone or (not visit.proved and visit.upAt ~= nil and now - visit.upAt > lag() + 1) then
        -- (a try still in the air is given the time its answer takes, from where the body is; but not
        -- by a stay in a room, whose time is up: that answer is settled after, like any other)
        if visit.den or not (visit.tried and not visit.proved and now - visit.triedAt < answerTime() + 0.06) then
          if held then drop() else leave() end
          setStatus("waiting: " .. name .. " (not holding still, void)")
          return
        end
      elseif visit.flak or visit.bunker then
        -- (a region is shot into from one place: if it has gone far from where it was, that is another stay)
        -- (and a place inside a wall is in that wall: a target that has gone from it gets another)
      elseif seen.present and (fast or not riding) then
        -- The place goes with the target: all the way with one that walks, and with one that
        -- flies at the most the body rides at, which is one movement to the server and not a hop.
        local to = seen.aim - visit.centre
        local most = RIDE_MAX * math.clamp(now - (visit.rode or now), 1 / 240, 0.05)
        visit.centre += to.Magnitude > most and to.Unit * most or to
        visit.drift = fast and seen.velocity or nil
      elseif riding and visit.drift then
        -- its path could not be read this frame: on at the speed it had
        visit.centre += visit.drift * math.clamp(now - (visit.rode or now), 1 / 240, 0.05)
      end
      visit.rode = now
    end
    if visit.lure then
      local age = now - visit.began
      lureSeen = now
      -- shot at while it stood or swarmed: no more of it for a while, and next time it stands for less
      local humanoid = me:FindFirstChildOfClass("Humanoid")
      if not visit.hurt and (humanoid and humanoid.Health or 0) + armorOf(me) < visit.life - 0.5 then
        visit.hurt = true
        DH.lureHurt += 1
        if age < lureShow + 0.15 then lureShow = math.max(lureShow - 0.03, 0.13) end
      end
      if age < lureShow then
        pin("spot", visit.lure)
        setStatus("luring: " .. name)
        return
      end
      if age > lureShow + LURE_FIRE then
        -- over: back to the void, once a try still in the air has had the time its answer takes
        if not (visit.tried and not visit.proved and now - visit.triedAt < answerTime() + 0.06) then
          lureIdle[player] = visit.came and 0 or (lureIdle[player] or 0) + 1
          -- One that shoots the lure is not shown another for a while, and four times as long for
          -- each one more it shoots: it is not coming for the body, it is waiting for it.
          lureBurn[player] = visit.hurt and (lureBurn[player] or 0) + 1 or 0
          local burnt = visit.hurt and math.min(LURE_BURNT * 4 ^ (lureBurn[player] - 1), LURE_SHUN) or nil
          lureAt = now + (burnt or LURE_REST * (1 + math.min(lureIdle[player], LURE_IDLE) * 0.5)) * (0.8 + 0.6 * math.random())
          leave()
          setStatus("waiting: " .. name .. " (not holding still, void)")
          return
        end
      end
      if not visit.swarm then
        refreshPool(character, visit.centre, visit.lure, visit.half, "lure")
        if pool.blind then
          lureAt = now + 5
          leave()
          setStatus("waiting: " .. name .. " (not holding still, void)")
          return
        end
        visit.swarm = true
        swarm.offset = nil
        table.clear(swarm.last)
        pinned.offset = pool.list[1]
      end
      pinned.centre, pinned.fast = visit.centre, false
      pin("strike", player)
      pinned.air = nil
      setStatus("luring: " .. name .. " (swarm)")
      hit = visit.lure + Vector3.new(0, 4, 0)
      if age < LURE_FROM or age > lureShow + LURE_FIRE then return end
    elseif visit.pad then
      -- Off to one side of the pad: the hit claimed where it will stand to buy (or where it is seen,
      -- once it is there). Over when it has had its time, has bought, is seen doing something else
      -- far from the pad, or the body is hurt here.
      local humanoid = me:FindFirstChildOfClass("Humanoid")
      local hurt = (humanoid and humanoid.Health or 0) + armorOf(me) < visit.life - 0.5
      local away = there and seen.present and (seen.aim - visit.pad).Magnitude > DH.PAD.NEAR
      if now > visit.upto or hurt or away or armorOf(character) >= DH.PAD.BELOW then
        if not (visit.tried and not visit.proved and now - visit.triedAt < answerTime() + 0.06) or hurt then
          side.padFrom[player] = nil
          if not visit.proved then side.padRest[player] = now + DH.PAD.REST end
          leave()
          setStatus("waiting: " .. name .. " (not holding still, void)")
          return
        end
      end
      pin("spot", visit.from)
      hit = (there and seen.present and (seen.aim - visit.pad).Magnitude <= DH.PAD.NEAR) and seen.aim or visit.pad
      setStatus("waiting at the pad: " .. name)
      -- (still shielded: a shot now would do nothing, and its gun would be busy when it counts)
      if state ~= "up" then return end
    elseif visit.bait then
      -- standing still at home: the hit is claimed at the follower where it is seen to be, or, until
      -- it has been seen to arrive, at the body's own place, where it is on its way to
      pin("spot", visit.bait)
      if not (there and (seen.aim - visit.bait).Magnitude <= reachOf(guns)) then hit = visit.bait + Vector3.new(0, 4, 0) end
      if not visit.proved and not visit.spent and now - visit.began > lag() + BAIT_WAIT then
        -- it did not come (or not near enough): no more tries, and not again for a moment
        baitAt, baitRest, visit.spent = now, 0.4 + math.random() * 0.5, true
      end
      if visit.spent and not visit.proved then
        -- back to the void once the last try has had the time its answer takes
        if visit.tried and now - visit.triedAt < answerTime() + 0.06 then return end
        leave()
        setStatus("waiting: " .. name .. " (not holding still, void)")
        return
      end
      followers[player] = now
      setStatus(visit.proved and ("killing: " .. name) or ("baiting: " .. name))
    else
      local riding = not visit.bunker and (fast or (visit.fastAt ~= nil and now - visit.fastAt < 0.2))
      -- over it too soon: the shot that was to knock has not been answered, so back into the swarm
      if visit.over and not visit.proved and now - visit.over > answerTime() + 0.15 then visit.over = nil end
      -- (a pounce stands where it was put: that place was picked out of the reach of the hider's claims, and a swing would eat into that)
      pinned.centre, pinned.fast = visit.centre, riding or visit.pounce
      if visit.pounce and visit.life and not visit.hurt then
        local mine = me:FindFirstChildOfClass("Humanoid")
        if (mine and mine.Health or 0) + armorOf(me) < visit.life - 0.5 then
          visit.hurt = true
          side.burn(player, now)
        end
      end
      pin(visit.over and "stomp" or "strike", player)
      pinned.air = nil
      -- (Most in one place: a place is left once it has been held that long, for another far from it.
      -- Not an ambush: its claims go from the one place it stands, and one showing gets one stay, so
      -- moving on ended every ambush 0.06 s in with nothing sent. Seen live 2026-10-22: 8 ambushes,
      -- 2 claims. An ambush keeps to AMBUSH_STAY / POUNCE_STAY instead.)
      if O.exposeMax > 0 and not visit.over and not visit.swarm and not pool.strafe and not visit.den and not visit.pad then
        visit.placedAt = visit.placedAt or now
        if now - visit.placedAt > O.exposeMax then
          DH.movedOn = (DH.movedOn or 0) + 1
          leave()
          setStatus("killing: " .. name .. " (moving on)")
          return
        end
      end
      local from = (visit.over and " (over it)") or (visit.pounce and " (pounce)") or (visit.den and " (ambush)") or (visit.bunker and visit.flak and " (flak, from a wall)") or (visit.flak and " (flak)") or (visit.edge and " (in a wall)") or (visit.bunker and " (from a wall)") or (visit.swarm and " (swarm)") or (visit.close and " (indoors)") or (visit.above and " (from above)") or (riding and " (riding)") or ""
      if state ~= "up" then
        setStatus("waiting: " .. name .. from)
        return
      end
      setStatus("killing: " .. name .. from)
    end
    if flagOf(effectsOf(me), "Reload") then return end
    -- Whose turn it is: planned afresh every frame from what has really been fired. Each gun has one
    -- turn in a round; blinking, a stay is one round, and holding, the next round starts when no gun
    -- left in this one can fire soon (so a slow gun cooling down never holds a fast one up).
    local open = {}
    for _, gun in ipairs(guns) do
      if not visit.done[gun.name] and not side.crossingGun(gun.name) then open[#open + 1] = gun end
    end
    -- Shooting into a region, a shot the server took says nothing about the next: where the target
    -- is, is new each time. So such a place is never proven, and every gun's turn there is tried for.
    if (visit.flak or visit.pad) and visit.proved and not visit.bait then visit.proved, visit.tried, visit.tries = nil, nil, 0 end
    if visit.pad then health, armor, coming = side.observed(character) end
    local turns, knocks = DH.plan(open, clock(now), health, armor, now, every, coming)
    local turn = turns[1]
    local last = #turns == 1 and knocks                -- this turn is the one that ends it
    local trying = visit.tried and not visit.proved
    if trying then
      -- The gun being tried stays in turn until the server has answered, at the soonest moment ALL
      -- of its turn still fits: the shots the server would hold behind the first count too. (Found by
      -- the spec in a long exchange into a region: a turn tried again a second later had its held
      -- shots land inside 0.1 s of another gun's held one, which the server then dropped.)
      local gun = entry(guns, visit.gun)
      turn = gun and { gun = gun, shots = visit.shots, at = earliest(clock(now), gun.name, now, visit.shots, gun.cooldown + DH.rate.margin) } or nil
    elseif turn and (visit.flak or visit.lure or visit.pad) then
      -- A shot claimed at many places may be right at more than one of them, and the server then
      -- holds what the second claimed: a turn planned as one shot came back as two, the second on
      -- nobody's books (found by the spec: it fired inside 0.1 s of another gun's shot and was
      -- dropped). So a turn here is always the gun's whole turn, the shots it would hold with the
      -- first, sent when all of it fits: what the server takes is then what is put on the books.
      local whole = visit.pounce and 1 or math.min(1 + turn.gun.queue, turn.gun.ammo)
      turn = { gun = turn.gun, shots = whole, at = earliest(clock(now), turn.gun.name, math.max(now, turn.at), whole, turn.gun.cooldown + DH.rate.margin) }
    end
    -- a try still in the air is given the time its answer takes before the place is left
    local owed = trying and now - visit.triedAt < answerTime() + 0.06
    local patience = visit.proved and math.max(LINGER, DH.rate.gap + 0.1) or lag() + 0.1
    if not turn or turn.at - now > patience then
      -- nothing more to send from here
      if visit.proved and not (visit.bait or visit.lure or visit.flak) and DH.sure(coming, health, armor) then side.cross(me, now, player) end
      if owed then return end
      if visit.bait then baitAt, baitRest = now, 0.4 + math.random() * 0.5 end
      if visit.lure or visit.pad then
        -- (every gun has had its turn, or none can fire in time: the swarm is kept up until the lure has run its time)
        return
      end
      if held and not visit.bait then
        table.clear(visit.done)
        return
      end
      if O.stomp and visit.proved and pool.column and not visit.bait then
        -- the shot just fired is the one that knocks, and the body is straight over the target: the
        -- stay lasts the moment it takes the drop to show, and the stomp goes from where it stands
        local drops = DH.knockAt(coming, health, armor)
        if drops <= now + 0.05 and now - drops < answerTime() + 0.08 then return end
        -- its health is on the floor: the flag that says it is down is on its way (0.04 to 0.09 s behind, as measured)
        local humanoid = character:FindFirstChildOfClass("Humanoid")
        if humanoid and humanoid.Health <= FLOOR and now - visit.provedAt < 0.5 then return end
      end
      if O.stomp and visit.proved and visit.swarm and not visit.bait and not visit.flak then
        -- Out of a swarm, the shot that knocks is away: over them now, a short hop, to be there as they drop.
        local drops = DH.knockAt(coming, health, armor)
        local humanoid = character:FindFirstChildOfClass("Humanoid")
        if (drops <= now + 0.05 and now - drops < answerTime() + 0.08) or (humanoid and humanoid.Health <= FLOOR and now - visit.provedAt < 0.5) then
          visit.over = visit.over or now
          return
        end
      end
      leave()
      setStatus("killing: " .. name .. " (void)")
      return
    end
    if now < turn.at then return end
    local gun = turn.gun
    local handle = gun.tool:FindFirstChild("Handle")
    if not handle then return end
    ignoring(character)
    local reachHit = hit
    if O.walls and not visit.lure and trail[#trail] and trail[#trail][3] ~= "void" then
      local here = trail[#trail][2]
      if (here - hit).Magnitude <= gun.range and not clearLine(here, hit, strict) then reachHit = side.toward(here, hit, gun.range) or hit end
    end
    local origins, ripe = muzzles(handle, now, reachHit, gun.range)
    -- (a region shot into by a body that moves on every few hundredths of a second (Most in one
    -- place) is shot at from where the server has the body, a place or two back, as out of a swarm.
    -- Seen live 2026-10-22 against a figure-8 strafe: 50 of 51 claims from the newest place were
    -- refused, while a mark was within 22 studs of it 45 times: the origin was the place just left)
    visit.hop = visit.flak and not visit.den and not visit.lure and O.exposeMax > 0 or nil
    if visit.lure or (visit.flak and (visit.swarm or visit.hop)) then
      origins = lagged(handle, now, reachHit, gun.range)
      ripe = #origins > 0
      if #origins == 0 then return end
    end
    if #origins == 0 then
      -- Nowhere the body has lately been reaches it with a clear line. If it has not been put in
      -- its place yet, or where it is this moment does, that is only a frame away; if not, this
      -- is the wrong place: another.
      local last = trail[#trail]
      if not last or (last[3] ~= "strike" and last[3] ~= "spot") then return end
      local here = last[2]
      if (here - hit).Magnitude <= gun.range and clearLine(here, hit, strict) then return end
      if owed then return end
      if visit.bait then baitAt, baitRest = now, 0.4 + math.random() * 0.5 end
      if held and not visit.bait then drop() else leave() end
      return
    end
    local hits = marks(reachHit, seen)
    if seen.haunt and (hit - seen.haunt.centre).Magnitude < 1 then
      hits = flakMarks(player, seen.haunt, now)
      if not hits or #hits < 2 then return end         -- (nowhere it has been long enough ago yet, or one place only: not yet)
      hits.flak = true
      visit.flak = true
      hits.origins = (visit.swarm or visit.hop) and 2 or nil          -- (out of a swarm: from the two places the server may have the body at)
      if visit.den then
        -- (a different share of the room each try, where it is still standing first)
        hits.keep, hits.from = seen.haunt.stood and 1 or 0, visit.rot
        hits.shells = visit.pounce and POUNCE_MARKS or nil
      end
    end
    if visit.pad then
      -- (where it stands to buy, and where it is seen, if that is somewhere else near it)
      hits = { visit.pad }
      if (hit - visit.pad).Magnitude > 2 then hits[2] = hit end
      hits.every, hits.flak, hits.most, hits.shells = true, true, #hits, #hits
    end
    if visit.lure then
      -- (what it has been seen to come to is picked once for the lure; where the body has just been is new each time)
      visit.cover = visit.cover or lureCover(player, visit.lure)
      hits = lureMarks(player, visit.lure, 12, now, visit.cover)
    end
    if not visit.proved then
      -- (no try until the server can have one of those places: it would only be thrown away)
      if not ripe then return end
      local tries = visit.tries or 0
      attempt(visit, gun, turn.shots, origins, hits, aim, now, health, armor)
      if visit.den and (visit.tries or 0) > tries then visit.rot += (visit.pounce and POUNCE_MARKS or AMBUSH_MARKS) end
      if visit.failed then
        leave()                                        -- the server never took one from here: somewhere else
        return
      end
      -- Out of a swarm, the body goes over them with the first try of the shot that ends it. If
      -- the server does not take that try, it is there, still, for the tenth of a second the next
      -- takes, which is less than anyone needs to see it and aim; and the stomp has the time it
      -- wants before the knocked body starts to settle (0.18 s after it is flagged).
      -- (not over one that hops: where it goes down is anyone's guess, and standing over where it was
      -- is standing in the open. Seen live against five that hopped: shot there, over it)
      if visit.swarm and O.stomp and last and not visit.over and not held and visit.tried and not visit.flak and shifty == nil then visit.over = now end
      return
    end
    -- the server has just taken a shot from here: this gun's whole turn goes at once
    if volley(gun, turn.shots, origins, hits, aim, now, character, health, armor) then visit.done[gun.name] = true end
  end
  -- One frame of the stomp. A knocked body is the server's to hold and the other client's to drop:
  -- the root is anchored where the server had it, and for a fifth of a second all of the body is
  -- drawn there. Then it shows where it is. One that stood still is there already: it is stomped at
  -- once by a body that is over it, proven there by its own shot. One that was moving is not (flying
  -- at 480 studs a second it showed 33 studs from its root), and a stomp at the root would be at
  -- nothing and keep the next from counting for half a second: that one is waited for until it shows.
  -- In the air a body falls from where it shows, and is stomped as it falls: this body goes ahead of
  -- what is drawn of it and down with it. Measured on one knocked 230 studs up: dead 0.04 to 0.06 s
  -- after the stomp, where waiting for it to land and lie still took 2 to 2.5 s. One that falls too
  -- fast for that, or goes sideways, is waited for out of reach and stomped where it comes to rest.
  -- Everywhere else the place is proven as for a shot (a round at the body: the server takes it and
  -- it does nothing), and the stomp goes the moment that is answered.
  local function stompOn(player, me, now)
    local character = player.Character
    local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
    local name = player.Name
    local held = O.stance == "hold"
    lastTarget = player
    if not torso then
      -- the body fell out of the world: only the root is left, where the server anchored it
      drop()
      pin("void")
      setStatus("stomping: " .. name .. " (no body, void)")
      return
    end
    -- already standing over it, proven there, when it dropped: the stomp goes at once
    local flat = Vector3.new(torso.Position.X, 0, torso.Position.Z)
    local already = pinned.mode == "stomp" and pinned.target == player      -- put over it before it dropped, out of a swarm
    local carried = visit ~= nil and visit.kind == "strike" and visit.player == player and visit.proved == true and hopAt <= visit.provedAt
      and pinned.mode == "strike" and pool.column and overAt ~= nil and (flat - overAt).Magnitude <= OVER_SLACK
    if visit and (visit.player ~= player or visit.kind ~= "stomp") then drop() end
    -- What is known of the body: whether what is drawn of it is where it is yet, and whether there
    -- is anything under it.
    local root = character:FindFirstChild("HumanoidRootPart")
    local since = now - (downAt[character] or now)
    local moved = (pace[character] or 0) > STILL
    local shown = since >= (moved and SHOW_LATE or SHOW) or (root ~= nil and (Vector3.new(root.Position.X, 0, root.Position.Z) - flat).Magnitude > 1.5)
      -- (or it is seen to be falling: only the body itself does that. Before it shows, what is drawn of it sinks at 3 to 10 studs a second and no faster)
      or (since >= 0.2 and torso.AssemblyLinearVelocity.Y < -SHOW_FALL)
    ignoring(character)
    local aloft = clearLine(torso.Position, torso.Position - Vector3.new(0, AIR_CLEAR, 0), strict)
    follow(character, torso, now)
    local velocity = fall.velocity
    -- In the air and shown, it is ridden down: unless it is falling too fast by now (what is drawn
    -- of it is old, and it has gained speed since), or going sideways, or will have landed by the
    -- time a stomp on it could be judged (a body that has landed is not where its fall would put it).
    local air = aloft and shown
    local rides = air and velocity.Y - workspace.Gravity * airSeen() >= -AIR_MOST and Vector3.new(velocity.X, 0, velocity.Z).Magnitude <= AIR_SIDE
    if rides then
      local till = airLead() + AIR_AHEAD
      local sinks = 0.5 * workspace.Gravity * till * till - velocity.Y * till
      rides = clearLine(torso.Position, torso.Position - Vector3.new(0, sinks + AIR_UP, 0), strict)
    end
    -- A body that cannot be ridden falls from there (380 studs in 2.1 s was seen): that is waited
    -- for out of reach. One knocked on the ground only settles where it lies, a few studs: that is
    -- waited for over it, and whether the body has been over it long enough is read off where both
    -- have been (stoodOver). Measured: leaving and coming back for it cost a second proof each time.
    local falling = (air and not rides) or (not aloft and math.abs(velocity.Y) > REST_FALL)
    -- when the soonest gun can fire the round that proves the place (never, with nothing loaded)
    local guns = loadout(me, now)
    local ready = math.huge
    for _, gun in ipairs(guns) do
      if gun.ammo > 0 then ready = math.min(ready, earliest(clock(now), gun.name, math.max(now, gun.idleAt), 1, gun.cooldown + DH.rate.margin)) end
    end
    if not visit then
      if carried then
        visit = { kind = "stomp", player = player, character = character, began = now, proved = true, provedAt = now, near = true }
      elseif falling then
        pin("void")
        setStatus("stomping: " .. name .. " (falling, void)")
        return
      elseif not already and (now - lastStomp < math.max(O.stompEvery, STOMP_MISS) - lag() or (not aloft and not held and not limbo and not O.salvo and not side.grabbing(player) and ready < math.huge and ready - now > lag())) then
        -- not yet: a missed stomp is still being waited out, or no gun can fire the proving round by
        -- the time the server would have the body there. Either is waited for away from here.
        -- (With Salvo on the guns are mostly holding shots for others: the place goes by the clock
        -- instead, and no round is spent on a body that is down. Seen in the spec: waiting for a
        -- gun took the void 2.8 s in 30 against 0.6, and a crowd went down 20% slower.)
        pin("void")
        setStatus("stomping: " .. name .. " (void)")
        return
      else
        visit = { kind = "stomp", player = player, character = character, began = now }
        -- Come here from beside the target (holding, anywhere but above it, or riding with it): the
        -- server takes a shot from within 17 studs of where it has the body, so a round from here
        -- would be taken while it still has the body at the old place, and prove nothing. This stay
        -- goes by the clock.
        local mine = B.root()
        visit.near = already or (pinned.mode == "strike" and pinned.target == player and mine ~= nil
          and (pinned.fast == true or (mine.Position - torso.Position).Magnitude < NEAR))
          -- (or from any place on the map under NEAR studs off, Salvo on: a short hop reaches the
          -- server in 0.05 to 0.13 s, and the clock for it is that and a little; no round is spent)
          or (O.salvo and mine ~= nil and (pinned.mode == "strike" or pinned.mode == "stomp" or pinned.mode == "spot") and (mine.Position - torso.Position).Magnitude < NEAR)
        -- dropped by a shot whose answer is still in the air, with the body straight over it: that answer will do
        if limbo and limbo.player == player and pinned.mode == "strike" and pool.column and overAt ~= nil and (flat - overAt).Magnitude <= OVER_SLACK then visit.after = limbo end
      end
    end
    -- Its place is not known yet. One that was moving is drawn at its root until it shows. One in
    -- the air has begun to fall, and nothing of that is drawn until it shows either: over where it
    -- hung, the stomp still counts for as long as the fall has not taken it out from under.
    local up = math.clamp(O.stompUp, STOMP_LOW, STOMP_UP)
    local sunk = 0.5 * workspace.Gravity * (since + 0.02) ^ 2
    local hidden = not shown and not visit.stomped and (moved or (aloft and up + sunk > STOMP_UP + 1))
    -- Until it shows, the wait is made inside a wall near it (with Shoot from inside walls on): over
    -- it, out in the open, that wait was where the body was shot (seen live against five: 0.26 to
    -- 0.31 s over a body, then knocked). From there the hop over it is a short one.
    if hidden and O.bunker and not visit.stomped then
      if visit.coverAt == nil then
        local offset = side.bunker(character, torso.Position, torso.Position, NEAR * 0.5)[1]
        visit.coverAt = offset and (torso.Position + offset) or false
      end
      if visit.coverAt then
        setStatus("stomping: " .. name .. " (finding it, from a wall)")
        pin("spot", visit.coverAt)
        return
      end
    end
    setStatus("stomping: " .. name .. ((hidden and " (finding it)") or (rides and " (in the air)") or ""))
    pin("stomp", player)
    pinned.air = rides or nil
    -- (its guns are free while it is here: anyone else hunted in reach. Not a reload: measured, a
    -- stomp sent while one runs does nothing, three times of three, and the same stomp after it
    -- killed in 0.05 s)
    side.cross(me, now, player)
    local remote = mainEvent()
    if not remote or hidden then return end
    if visit.proved and hopAt > visit.provedAt then visit.proved, visit.tried, visit.tries, visit.failed = nil, nil, 0, nil end
    if not visit.proved then
      if visit.after and limbo == visit.after then return end
      if falling then
        -- it is falling from a height: waited for out of reach, and the place proven when it has landed
        if held then drop() else leave() end
        setStatus("stomping: " .. name .. " (falling, void)")
        return
      end
      local here = math.min(settledFor(now), over and now - over or 0)
      if rides then
        -- A falling body is not shot at to prove the place: what is drawn of it is not where a hit
        -- on it would count. By the clock, from when this body last hopped.
        if settledFor(now) < (visit.near and lagNear() or lag() + 0.08) then return end
        visit.proved, visit.provedAt = true, now
      elseif visit.near then
        if here < lagNear() then return end
        visit.proved, visit.provedAt = true, now
      end
      -- (Bring: a pick-up is placed by the clock; a round would only cost a reload)
      if side.grabbing(player) and not visit.proved then
        if here < lag() + 0.08 then return end
        visit.proved, visit.provedAt = true, now
      end
      if not visit.proved and not visit.tried and here < math.max(O.arrive, lag() - RETRY) then return end
      -- Any gun that can fire one now without costing another gun's held shot. Not the gun whose
      -- last try at another target is still unanswered: if the server took that one, a round sent
      -- now would be held behind it for a whole cooldown, and the next reload would cancel it.
      local probe = visit.tried and entry(guns, visit.gun) or nil
      if not probe then
        for _, gun in ipairs(guns) do
          local unanswered = limbo ~= nil and limbo.gun == gun.name and now - limbo.triedAt < answerTime() + 0.06
          if not unanswered and not side.crossingGun(gun.name) and gun.ammo > 0 and now >= gun.idleAt and not inTheWay(clock(now), gun.name, now, 1, gun.cooldown) and (not probe or gun.ammo > probe.ammo) then probe = gun end
        end
      end
      local handle = probe and probe.tool:FindFirstChild("Handle")
      if visit.proved then
        -- (by the clock, above)
      elseif handle and not flagOf(effectsOf(me), "Reload") then
        attempt(visit, probe, 1, { handle.Position }, { torso.Position }, torso, now)
        if visit.failed then leave() end
        return
      elseif not O.salvo and ready < math.huge and ready - now < 0.4 then
        return                               -- a gun is about to be able to
      elseif here < lag() + 0.08 then
        return                               -- nothing to prove it with: by the clock, a little late
      end
      visit.proved, visit.provedAt = true, now
    end
    if not visit.stomped then
      if now - lastStomp < math.max(O.stompEvery, STOMP_MISS) then return end
      -- (in step with a fall: the clock above has already said the server has the body here)
      if not stoodOver(torso, (rides and AIR_DWELL) or (visit.near and lagNear()) or math.max(lag(), 0.12) + 0.03, now, rides and airLead() or nil) then
        -- not over it for long enough yet (it moved, or fell away from under a stay that was): wait, or start again
        if falling then
          if held then drop() else leave() end
        end
        return
      end
      local job = DH.job
      if job and job.kind == "bring" and job.player == player then
        -- Bring: picked up from where a stomp would be sent (measured live 2026-10-21: "Grabbing"
        -- from 3.5 studs over the torso of a knocked body held it 0.04 s later)
        remote:FireServer("Grabbing", false)
        job.grabs = (job.grabs or 0) + 1
        lastStomp, visit.stomped = now, now
        return
      end
      remote:FireServer("Stomp")
      DH.stomps += 1
      lastStomp, engaged[character], visit.stomped = now, now, now
      return
    end
    -- sent and not dead yet: a miss keeps the next from counting for a while, so that is waited out away from here
    if now - visit.stomped > math.max(0.3, answerTime() + 0.1) then
      if held then drop() else leave() end
    end
  end

  -- ---------------------------------------------------------------- one frame of the cycle
  local function step()
    local now = os.clock()
    local me, root, humanoid = B.character(), B.root(), B.humanoid()
    local effects = effectsOf(me)
    tally(now)
    watch(now)
    if not (me and root and humanoid and effects) or humanoid.Health <= 0 or flagOf(effects, "Dead") then
      if alive then
        alive = false
        DH.deaths += 1
        feed(string.format("DIED  [%d / %d]", DH.kills, DH.deaths))
      end
      visit, limbo = nil, nil
      table.clear(side.crossings)
      table.clear(fired); table.clear(estimate)
      pin(nil)
      setStatus("respawning")
      return
    end
    alive = true
    -- a try in the air is settled first, whatever has become of its target since (most often: knocked by it)
    settle(now)
    side.settle(now)
    if not me:FindFirstChild("FULLY_LOADED_CHAR") then
      pin(nil)
      setStatus("loading")
      return
    end
    -- a seat under the hover point would weld the body to it; and turned to look down at a target
    -- the humanoid takes itself to be falling over (FallingDown, the game's trip)
    DH.steady(humanoid)
    if flagOf(effects, "K.O") then
      -- knocked, the server anchors the root and takes the rest of the body: there is nowhere to go
      drop()
      pin(nil)
      setStatus("knocked")
      return
    end
    equip(me)
    -- Bring: once the body is held, home with it before anything else (a held body can read as up:
    -- its knock may run out on the way, and a reload here would hold the whole loop)
    local job = DH.job
    if job and job.kind == "bring" then
      local load = loadOf(me)
      if load and load == job.player.Character then
        DH.target = job.player
        side.bringStep(job.player, me, now)
        return
      end
    end
    local player, state = choose(now)
    DH.target = player
    local aimAt = player and player.Character and player.Character.Parent and torsoOf(player.Character)
    local fighting = (state == "up" and not (player and now - (readAt[player] or now) > DH.K.HIDE_QUIET)) or (state == "down" and O.stomp)
    if not visit then
      local list = shopping(aimAt and aimAt.Position or (home and home.Position), now, not fighting)
      if #list > 0 then
        goShopping(list)
        return
      end
      -- The cash round, in the time there is to spare: all of it when there is nobody to hunt or
      -- nothing to pay for a gun with, and else what is left before a dead target can be hurt
      -- again (a body is back 3.7 s after it died, and shielded 4.7 s more).
      local farm = DH.farm
      if farm and not limbo and farm.wanted() then
        local spare = 0
        if not player or DH.broke then spare = 30
        elseif state == "dead" or state == "none" or state == "loading" then spare = 4
        elseif state == "shield" then spare = shieldLeft(player.Character, now) - (lag() + O.shieldLead + 0.6 + side.early(player, now)) end
        if spare >= farm.LEAST and farm.visit(spare) then return end
      end
    end
    if not player then
      drop()
      pin("void")
      if not reloadOne(false) then setStatus((next(DH.marked) or DH.hunting()) and "no target here (void)" or "no target marked (void)") end
      return
    end
    if state == "up" then
      local lack = short(me, now)
      if lack then
        drop()
        pin("void")
        if lack == "none" then setStatus(#selected() == 0 and "no gun chosen (void)" or "no gun in hand (void)")
        elseif not reloadOne(true) then setStatus("out of ammo (void)") end
        return
      end
      strike(player, state, me, now)
      return
    end
    if state == "down" and (O.stomp or (job and job.player == player and (job.kind == "kill" or job.kind == "bring"))) then
      -- (picked up by someone: nothing to stomp until they put it down or are put down)
      local carrier, carried = carrierOf(player.Character)
      if carried then
        drop()
        pin("void")
        setStatus("waiting: " .. player.Name .. " (carried" .. (carrier and (" by " .. carrier.Name) or "") .. ", void)")
        return
      end
      stompOn(player, me, now)
      return
    end
    -- not ready: wait out of reach, and be back just before the shield drops
    if state == "shield" and not short(me, now) and shieldLeft(player.Character, now) <= lag() + O.shieldLead + 0.05 + side.early(player, now) then
      strike(player, state, me, now)
      return
    end
    drop()
    pin("void")
    -- (shielded: only a reload that is over before the body has to be back at it)
    local room = state == "shield" and (shieldLeft(player.Character, now) - (lag() + O.shieldLead + 0.1 + side.early(player, now))) or nil
    if not reloadOne(false, room) then
      setStatus("waiting: " .. player.Name .. " (" .. (state == "shield" and "shield" or state == "down" and "knocked" or "respawn") .. ", void)")
    end
  end

  local function ghostOff()
    if ghost.model then ghost.model:Destroy() end
    ghost.model, ghost.subject, ghost.root, ghost.tracks, ghost.playing = nil, nil, nil, nil, nil
  end
  -- The player's own view while the real body is away (in the void, or at a target). A copy of the
  -- body that exists on this client only, standing where the body stood: it walks, runs and jumps
  -- to the keys with the body's own animations, and the camera is on it. Nobody else is sent it.
  --
  -- The first one had every part anchored and was slid about in one pose: it looked broken. Now
  -- only the root is anchored and the rest hangs off it by the body's own joints, so animations
  -- play on it; it is moved by hand along the way the keys say, down with gravity onto whatever is
  -- under it, up with a jump, and not through walls.
  --
  -- Keeping the real body on screen instead was measured and dropped (two accounts, 2026-10-12):
  -- put back where it stood before each frame is drawn and away again after the physics, the
  -- other account saw it away for as long as it walked, and from its first jump on saw it where it
  -- stood. A hiding place that fails at a jump is not one.
  local MOVES = { idle = { "idle", "Animation1" }, walk = { "walk", "WalkAnim" }, run = { "run", "RunAnim" }, jump = { "jump", "JumpAnim" }, fall = { "fall", "FallAnim" },
    climb = { "climb", "ClimbAnim" } }
  local function ghostOn()
    local keep = ghost.model and ghost.cframe
    ghostOff()
    local me = B.character()
    if not (me and home) then return end
    local was = me.Archivable
    me.Archivable = true
    local copy = me:Clone()
    me.Archivable = was
    if not copy then return end
    local alpha = math.clamp(O.ghostAlpha, 0, 95) / 100
    -- Walking (not flying): a body of its own on this client, walked by its own humanoid, which is
    -- what makes it move exactly as you do (the game's own speed, sprint, steps, slopes, jumps and
    -- falls). Its trunk is solid for the ground and walls; nothing else can touch or find it.
    local physics = not O.ghostFly
    local SOLID = { HumanoidRootPart = false, UpperTorso = true, LowerTorso = true, Torso = true, Head = true }
    for _, item in ipairs(copy:GetDescendants()) do
      if item:IsA("LuaSourceContainer") or item:IsA("ForceField") or item:IsA("Sound") or item:IsA("BillboardGui") then
        item:Destroy()
      elseif item:IsA("BasePart") then
        local limb = item.Parent == copy
        if physics then
          item.Anchored = false
          item.CanCollide = limb and SOLID[item.Name] == true
          item.Massless = not limb
        else
          item.Anchored = item.Name == "HumanoidRootPart"
          item.CanCollide, item.Massless = false, true
        end
        item.CanQuery, item.CanTouch = false, false
        if alpha > 0 and item.Transparency < 1 then item.Transparency = math.max(item.Transparency, alpha) end
      elseif item:IsA("Decal") then
        if alpha > 0 then item.Transparency = math.max(item.Transparency, alpha) end
      end
    end
    local humanoid = copy:FindFirstChildOfClass("Humanoid")
    local root = copy:FindFirstChild("HumanoidRootPart")
    local mine = me:FindFirstChildOfClass("Humanoid")
    if not (humanoid and root) then copy:Destroy(); return end
    humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
    humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
    copy.Name = "Ghost"
    copy.PrimaryPart = root
    ghost.cframe = keep or home
    ghost.fall, ghost.grounded = 0, true
    -- how far under the middle of the root the soles are
    ghost.hip = (mine and mine.HipHeight or 2) + root.Size.Y / 2
    root.CFrame = ghost.cframe
    ghost.physics = physics
    if physics and mine then
      humanoid.WalkSpeed, humanoid.UseJumpPower, humanoid.JumpPower = mine.WalkSpeed, true, mine.JumpPower > 0 and mine.JumpPower or 50
      humanoid.HipHeight = mine.HipHeight
    end
    copy.Parent = folder
    if physics then
      pcall(function() humanoid:ChangeState(Enum.HumanoidStateType.GettingUp) end)
      root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
    end
    -- the body's own animations, by the names its Animate script keeps them under
    local animator = humanoid:FindFirstChildOfClass("Animator")
    if not animator then animator = Instance.new("Animator"); animator.Parent = humanoid end
    local tracks, standard = {}, {}
    local animate = me:FindFirstChild("Animate")
    for name, path in pairs(MOVES) do
      local value = animate and animate:FindFirstChild(path[1])
      local animation = value and value:FindFirstChild(path[2])
      if animation and animation:IsA("Animation") then
        standard[animation.AnimationId] = true
        local ok, track = pcall(function() return animator:LoadAnimation(animation) end)
        if ok and track then
          track.Looped = name ~= "jump"
          track.Priority = Enum.AnimationPriority.Core
          tracks[name] = track
        end
      end
    end
    -- and whatever it was doing with its arms (a gun held, say): the same, kept up
    local real = mine and mine:FindFirstChildOfClass("Animator")
    for _, track in ipairs(real and real:GetPlayingAnimationTracks() or {}) do
      local animation = track.Animation
      local id = animation and animation.AnimationId
      if id and id ~= "" and not standard[id] and track.Priority ~= Enum.AnimationPriority.Core then
        local held = Instance.new("Animation")
        held.AnimationId = id
        local ok, pose = pcall(function() return animator:LoadAnimation(held) end)
        if ok and pose then
          pose.Priority = track.Priority
          pose.Looped = true
          pose:Play(0)
        end
      end
    end
    ghost.model, ghost.subject, ghost.root, ghost.tracks, ghost.playing = copy, humanoid, root, tracks, nil
    ghost.parts = {}
    for _, item in ipairs(copy:GetDescendants()) do
      if item:IsA("BasePart") then ghost.parts[#ghost.parts + 1] = item end
    end
  end
  -- which of its animations it is in
  local function ghostPose(want, rate)
    local tracks = ghost.tracks
    if not tracks then return end
    local track = tracks[want] or tracks.idle
    if ghost.playing ~= want then
      for name, other in pairs(tracks) do
        if other ~= track and other.IsPlaying then other:Stop(name == "jump" and 0.1 or 0.18) end
      end
      if track and not track.IsPlaying then track:Play(0.15) end
      ghost.playing = want
    end
    if track and rate then track:AdjustSpeed(rate) end
  end
  -- The keys that would walk the body walk the copy: the control script still turns them into a
  -- direction for the real humanoid, pinned as it is. Walking: at the speed that is set, not into
  -- a wall, down a step or up one, off an edge into a fall, and Space jumps (as high as the game's
  -- own jump). Flying (if that is set): Space rises, Left Ctrl sinks, walls do not stop it.
  local function ghostStep(dt)
    local root = ghost.root
    if not (ghost.model and ghost.model.Parent and root) then return end
    if ghost.physics then
      -- your keys, your speed (the game writes the real body's walk every frame, sprint and all),
      -- your jump; poses from what its own humanoid is doing
      local real, mine = B.humanoid(), ghost.subject
      local typing = UIS:GetFocusedTextBox() ~= nil
      if real and mine then
        local walk = real.WalkSpeed
        mine.WalkSpeed = (O.ghostMatch ~= false and walk > 0) and walk or math.max(O.ghostSpeed, 1)
        if real.JumpPower > 0 then mine.JumpPower = real.JumpPower end
        mine:Move(typing and Vector3.new(0, 0, 0) or real.MoveDirection, false)
        if ghost.jump and not typing then mine.Jump = true end
        ghost.jump = false
      end
      ghost.cframe = root.CFrame
      local state = mine and mine:GetState()
      local velocity = root.AssemblyLinearVelocity
      local flat = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
      if state == Enum.HumanoidStateType.Jumping then ghostPose("jump")
      elseif state == Enum.HumanoidStateType.Freefall then ghostPose(velocity.Y > 8 and "jump" or "fall")
      elseif state == Enum.HumanoidStateType.Climbing then ghostPose(ghost.tracks and ghost.tracks.climb and "climb" or "idle", math.clamp(math.abs(velocity.Y) / 10, 0.3, 1.5))
      elseif flat > 0.6 then
        local run = flat >= 19 and ghost.tracks and ghost.tracks.run
        ghostPose(run and "run" or "walk", math.clamp(flat / (run and 22 or 16), 0.5, 1.8))
      else ghostPose("idle", 1) end
      -- (fallen out of the world: back where the body stood)
      if home and root.Position.Y < home.Position.Y - 400 then
        root.CFrame = home
        root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
      end
      local _ = dt
      return
    end
    -- measured live: the copy's own humanoid had made 14 of its parts solid again
    for _, part in ipairs(ghost.parts) do
      if part.CanCollide then part.CanCollide = false end
    end
    dt = math.min(dt, 0.1)
    local humanoid = B.humanoid()
    local move = humanoid and humanoid.MoveDirection or Vector3.new(0, 0, 0)
    local typing = UIS:GetFocusedTextBox() ~= nil
    local flat = Vector3.new(move.X, 0, move.Z)
    local going = flat.Magnitude > 0.05
    local speed = math.max(O.ghostSpeed, 1)
    local position = ghost.cframe.Position
    local facing = ghost.cframe.LookVector
    roam.FilterDescendantsInstances = { B.character(), folder }
    if O.ghostFly then
      local lift = typing and 0 or ((UIS:IsKeyDown(Enum.KeyCode.Space) and 1 or 0) - (UIS:IsKeyDown(Enum.KeyCode.LeftControl) and 1 or 0))
      position += (flat + Vector3.new(0, lift, 0)) * (speed * dt)
      ghost.fall, ghost.grounded = 0, false
      ghostPose(going and "walk" or "idle", going and math.clamp(speed / 16, 0.6, 1.6) or 1)
    else
      -- across: not into anything solid at knee height or at the chest
      if going then
        local step = flat.Unit * (speed * dt)
        local reach = step + flat.Unit * 1.2
        local low = position - Vector3.new(0, ghost.hip - 1.6, 0)
        if not workspace:Raycast(position, reach, roam) and not workspace:Raycast(low, reach, roam) then position += step end
      end
      -- up and down
      local hip = ghost.hip
      if ghost.grounded then
        if not typing and UIS:IsKeyDown(Enum.KeyCode.Space) then
          ghost.fall, ghost.grounded = (humanoid and humanoid.JumpPower > 0 and humanoid.JumpPower) or 50, false
        else
          -- the ground under it, a step up or a step down: gone, and it falls
          local under = workspace:Raycast(position + Vector3.new(0, 1.2 - hip + 1.6, 0), Vector3.new(0, -4.4, 0), roam)
          if under then position = Vector3.new(position.X, under.Position.Y + hip, position.Z) else ghost.grounded, ghost.fall = false, 0 end
        end
      end
      if not ghost.grounded then
        ghost.fall -= workspace.Gravity * dt
        local drop = ghost.fall * dt
        if drop < 0 then
          local under = workspace:Raycast(position - Vector3.new(0, hip - 0.5, 0), Vector3.new(0, drop - 0.5, 0), roam)
          if under then
            position = Vector3.new(position.X, under.Position.Y + hip, position.Z)
            ghost.fall, ghost.grounded = 0, true
          else
            position += Vector3.new(0, drop, 0)
          end
        else
          -- (rising: not through a ceiling)
          if workspace:Raycast(position, Vector3.new(0, drop + 2.5, 0), roam) then ghost.fall = 0 else position += Vector3.new(0, drop, 0) end
        end
        -- (fallen out of the world: back where the body stood)
        if home and position.Y < home.Position.Y - 400 then position, ghost.fall, ghost.grounded = home.Position, 0, true end
      end
      if not ghost.grounded then ghostPose(ghost.fall > 8 and "jump" or "fall")
      elseif going then ghostPose((speed >= 19 and ghost.tracks and ghost.tracks.run) and "run" or "walk", math.clamp(speed / (speed >= 19 and 22 or 16), 0.6, 1.6))
      else ghostPose("idle", 1) end
    end
    -- it turns to the way it goes, quickly but not in one frame
    if going then
      local turn = facing:Lerp(flat.Unit, math.min(1, dt * 14))
      if turn.Magnitude > 0.01 then facing = Vector3.new(turn.X, 0, turn.Z).Unit end
    end
    ghost.cframe = CFrame.lookAt(position, position + Vector3.new(facing.X, 0, facing.Z))
    root.CFrame = ghost.cframe
  end
  DH.ghost = ghost

  -- Hidden without the cycle: in the void, or with void spam on, back and forth between there and
  -- where the body stood.
  local function idle()
    local now = os.clock()
    local me, root, humanoid = B.character(), B.root(), B.humanoid()
    if not (me and root and humanoid) or humanoid.Health <= 0 or not me:FindFirstChild("FULLY_LOADED_CHAR") then
      pin(nil)
      setStatus("respawning")
      return
    end
    DH.steady(humanoid)
    if O.spam and home and (now - hideSince) % (O.spamAt + O.spamVoid) < O.spamAt then
      pin("spot", home.Position)
      setStatus("void spam")
    else
      pin("void")
      setStatus(O.spam and "void spam (void)" or "hidden (void)")
    end
  end

  -- The camera never follows the body: that is in the void, or jumping between there and a target.
  -- It rides whoever is being worked on, or stays where the body stood.
  local function camera()
    local view = workspace.CurrentCamera
    if not view then return end
    if DH.on or DH.hiding then
      -- Target: on whoever is being worked on. Yourself: on the copy that stands where the body
      -- stood. Auto: the target while the body is at it, and for a moment after, the copy the rest
      -- of the time.
      local now = os.clock()
      if pinned.mode == "strike" or pinned.mode == "stomp" then rideUntil = now + 1.1 end
      local riding = DH.on and (O.view == "target" or (O.view == "auto" and now < rideUntil))
      local player = riding and (DH.target or lastTarget) or nil
      local character = player and player.Parent and player.Character
      local humanoid = character and character.Parent and character:FindFirstChildOfClass("Humanoid")
      local torso = humanoid and torsoOf(character)
      local subject = focus
      local want = torso and torso.Position or (not riding and home and home.Position) or nil
      if want then
        -- glides after the target (a hop of a few studs is a slide, not a jolt); a long hop, a
        -- respawn or a new target is a cut
        local clock = os.clock()
        local dt = math.clamp(clock - (side.camClock or clock), 0, 0.1)
        side.camClock = clock
        local at = side.camAt
        local glide = math.clamp(O.camGlide or 60, 0, 100) / 100
        if not at or (want - at).Magnitude > (O.camCut or 90) or side.camFor ~= player or glide <= 0 then
          at = want
        else
          at = at:Lerp(want, 1 - math.exp(-dt * (4 + (1 - glide) * 40)))
        end
        side.camAt, side.camFor = at, player
        focus.CFrame = CFrame.new(at)
      end
      if ghost.subject and not (riding and torso) then subject = ghost.subject end
      if view.CameraSubject ~= subject then view.CameraSubject = subject end
      cameraHeld = true
    elseif DH.farming and pinned.mode == "void" then
      -- only the cash round has the body, and it is waiting far off: the view stays where it last worked
      if view.CameraSubject ~= focus then view.CameraSubject = focus end
      cameraHeld = true
    elseif watching then
      -- Someone is being watched. The game hands the camera back to the character now and then
      -- (a knock, a respawn), so it is asked for again every frame; between two bodies of theirs
      -- it stays where it was.
      local character = watching.Parent and watching.Character
      local humanoid = character and character.Parent and character:FindFirstChildOfClass("Humanoid")
      if humanoid and view.CameraSubject ~= humanoid then view.CameraSubject = humanoid end
      cameraHeld = true
    elseif cameraHeld then
      cameraHeld = false
      local mine = B.humanoid()
      if mine then view.CameraSubject = mine end
    end
  end

  -- ---------------------------------------------------------------- getting about
  -- For the player's own body, while nothing here is moving it (not the ragebot, not the void).
  --
  -- Speed. The game writes Humanoid.WalkSpeed itself, every frame: 16, 22 sprinting, less crouched,
  -- hurt or reloading, 0 knocked or held. And its Animate script hangs the client for good when it
  -- finds the number above what the game last wrote (checkingSPEED: ten sightings in a row and it
  -- runs `while true do end`). So the number is never touched. What is asked for over it is added
  -- to where the body stands, along the way it is walking: the body's own speed stays the game's,
  -- which is also why the game's check on ground speed (40 studs a second for a third of a second
  -- stops the walk for half a second) has nothing to say. Nothing is added while the game has the
  -- walk at 0.
  local function travel(dt)
    if not O.speed or moving() or flying() then return end
    local me, root, humanoid = B.character(), B.root(), B.humanoid()
    if not (me and root and humanoid) or humanoid.Health <= 0 or root.Anchored then return end
    local walk, direction = humanoid.WalkSpeed, humanoid.MoveDirection
    if walk <= 0 or direction.Magnitude < 0.05 or O.speedValue <= walk then return end
    local way = direction.Unit
    local step = way * ((O.speedValue - walk) * math.min(dt, 0.1))
    if O.speedWalls then
      -- not into a wall: nothing solid within the step and the body's own width past it
      roam.FilterDescendantsInstances = { me, folder }
      if workspace:Raycast(root.Position, step + way * 2, roam) then return end
    end
    root.CFrame += step
  end
  -- Jump power. The game writes that too, after the engine has moved the body each frame: 50, or 0
  -- when it says no (knocked, held, and for a second and a half after five jumps in a row). This
  -- is written after the game and before the engine reads it. Where the game wrote 0 it stays 0.
  local function spring()
    if not O.jump or moving() or flying() then return end
    local humanoid = B.humanoid()
    if not humanoid or humanoid.Health <= 0 then return end
    local power = humanoid.JumpPower
    if power > 0 and power ~= O.jumpValue then humanoid.JumpPower = O.jumpValue end
  end
  -- A jump with nothing underfoot. The game counts jumps (five in a row and it writes 0 for a
  -- second and a half), and that holds here too.
  local function airJump()
    if not O.airJump or moving() or flying() then return end
    local humanoid = B.humanoid()
    if humanoid and humanoid.Health > 0 and humanoid.FloorMaterial == Enum.Material.Air then humanoid:ChangeState(Enum.HumanoidStateType.Jumping) end
  end

  -- ---------------------------------------------------------------- other players, and places
  local onWatch = B.Signal.new()
  DH.onWatch = onWatch
  function DH.watching() return watching end
  -- watch a player's view, or with the one already watched (or nobody) go back to your own
  function DH.watch(player)
    if player == nil or player == LP or player == watching then watching = nil else watching = player end
    onWatch:fire()
    return watching
  end
  -- The body, put somewhere in one move. Hops of any length drew no correction here (25 studs to
  -- a billion). Not while the ragebot or the void has the body, and not knocked: the server holds
  -- a knocked body where it fell.
  local function hop(cframe)
    local me, root, humanoid = B.character(), B.root(), B.humanoid()
    if not (me and root and humanoid) or humanoid.Health <= 0 then return false, "You have no body just now." end
    if moving() then return false, "Switch the ragebot, Hide and the cash round off first: they are moving your body." end
    if root.Anchored or flagOf(effectsOf(me), "K.O") then return false, "You are knocked: the server is holding your body." end
    if humanoid.Sit then humanoid.Sit = false end
    root.CFrame = cframe
    root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
    return true
  end
  -- to a player: three studs behind where their body is (which, knocked, is not where their root is)
  function DH.goTo(player)
    local character = player and player ~= LP and player.Parent and player.Character
    local theirs = character and character.Parent and character:FindFirstChild("HumanoidRootPart")
    if not theirs then return false, "They have no body just now." end
    local at = (torsoOf(character) or theirs).Position
    local facing = theirs.CFrame.LookVector
    local back = Vector3.new(facing.X, 0, facing.Z)
    back = back.Magnitude > 0.01 and back.Unit or Vector3.new(0, 0, -1)
    local from = at - back * 3
    return hop(CFrame.lookAt(from, Vector3.new(at.X, from.Y, at.Z)))
  end
  -- what the shop's pads sell, each kind once
  function DH.places()
    local out, seen = {}, {}
    local ignored = workspace:FindFirstChild("Ignored")
    local shop = ignored and ignored:FindFirstChild("Shop")
    for _, pad in ipairs(shop and shop:GetChildren() or {}) do
      local item = string.match(pad.Name, "^(.-) %- %$")
      if item and not seen[item] and pad:FindFirstChild("Head") then
        seen[item] = true
        out[#out + 1] = item
      end
    end
    table.sort(out)
    return out
  end
  -- over the nearest pad that sells it, where a click on it counts (inside 15 studs of its Head)
  function DH.goToPlace(item)
    local root = B.root()
    local pad = type(item) == "string" and item ~= "" and findPad(item, root and root.Position) or nil
    local head = pad and pad:FindFirstChild("Head")
    if not head then return false, "That pad is not on the map." end
    return hop(CFrame.new(head.Position + Vector3.new(0, 4, 0)))
  end

  -- Whoever is nearest the middle of the screen (the pointer, with the hub shut and the mouse free):
  -- marked, or unmarked if they were. For a key: no list to open.
  -- (Mark by: Look = the middle of the screen; Mouse = under the pointer, within the radius set;
  -- Either = whichever of the two has someone nearer it)
  function DH.lookedAt()
    local view = workspace.CurrentCamera
    if not view then return nil end
    local middle = view.ViewportSize / 2
    local mouse = UIS:GetMouseLocation()
    local by = O.markBy or "look"
    local best, bestOff
    for _, player in ipairs(Players:GetPlayers()) do
      local character = player ~= LP and player.Character
      local torso = character and character.Parent and torsoOf(character)
      if torso then
        local point = view:WorldToViewportPoint(torso.Position)
        if point.Z > 0 then
          local flat = Vector2.new(point.X, point.Y)
          local off = math.huge
          if by ~= "mouse" then off = (flat - middle).Magnitude end
          if by ~= "look" then
            local fromMouse = (flat - mouse).Magnitude
            if fromMouse <= (O.markRadius or 90) then off = math.min(off, fromMouse * (by == "either" and 0.5 or 1)) end
          end
          if off < math.huge and (not bestOff or off < bestOff) then best, bestOff = player, off end
        end
      end
    end
    return best
  end
  function DH.markLooked()
    local best = DH.lookedAt()
    if not best then return nil end
    DH.mark(best, not DH.isMarked(best))
    Window.toast({ title = (DH.isMarked(best) and "Marked " or "Unmarked ") .. best.DisplayName, icon = "crosshair", time = 2 })
    return best
  end
  -- and whoever is nearest in the world
  function DH.markNearest()
    local root = B.root()
    local from = (home and moving() and home.Position) or (root and root.Position)
    if not from then return nil end
    local best, bestAway
    for _, player in ipairs(Players:GetPlayers()) do
      local character = player ~= LP and player.Character
      local torso = character and character.Parent and torsoOf(character)
      local away = torso and (torso.Position - from).Magnitude
      if away and (not bestAway or away < bestAway) then best, bestAway = player, away end
    end
    if not best then return nil end
    DH.mark(best, not DH.isMarked(best))
    Window.toast({ title = (DH.isMarked(best) and "Marked " or "Unmarked ") .. best.DisplayName, icon = "crosshair", time = 2 })
    return best
  end

  -- Back where the body fell. Where it stood is kept while it stands; knocked or dead, that is
  -- where it fell; and the next body, once it has loaded, is put there. Not while anything here is
  -- moving the body: the ragebot has its own place to go back to.
  local stoodAt, fellAt, fellAs = nil, nil, nil
  local function goBack()
    local me, root, humanoid = B.character(), B.root(), B.humanoid()
    if not (me and root and humanoid) then return end
    local effects = effectsOf(me)
    local down = humanoid.Health <= 0 or flagOf(effects, "Dead") or flagOf(effects, "K.O")
    if down then
      if stoodAt and not fellAt then fellAt, fellAs = stoodAt, me end
      return
    end
    if moving() or not me:FindFirstChild("FULLY_LOADED_CHAR") then return end
    if fellAt then
      local to, was = fellAt, fellAs
      fellAt, fellAs = nil, nil
      -- (the same body, up again after a knock, is where it fell already)
      if O.back and was ~= me then
        root.CFrame = to
        root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
        DH.wentBack = (DH.wentBack or 0) + 1
        return
      end
    end
    stoodAt = root.CFrame
  end

  -- the body is about to be moved: remember where it stood
  local function arm()
    local root = B.root()
    if not root then return false end
    if not moving() then
      home = root.CFrame
      angle = math.random() * math.pi * 2
      focus.CFrame = CFrame.new(home.Position)
      hideSince = os.clock()
    end
    return true
  end
  -- nothing is moving it any more: put it back
  local function release()
    if moving() then return end
    pin(nil)
    -- back where the copy is standing, if that was asked for: it is where the player has walked to
    if ghost.model and ghost.cframe and O.ghostReturn == "ghost" then home = ghost.cframe end
    ghostOff()
    local root, humanoid = B.root(), B.humanoid()
    -- Solid again, and on its feet. Measured live 2026-10-21 (ragebot on and off with H): the parts
    -- made not to collide stayed that way after it stopped (the humanoid does not put them back),
    -- and a body the bot had turned to look down at a target was left in FallingDown, the game's
    -- trip. Put back home like that, it sank through the floor and died under the map 2.5 s later.
    for part in pairs(side.unclipped) do
      if part.Parent then part.CanCollide = true end
    end
    table.clear(side.unclipped)
    if root and home then
      root.CFrame = home
      root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
      root.AssemblyAngularVelocity = Vector3.new(0, 0, 0)
    end
    if humanoid then
      humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, true)
      humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
      local me = B.character()
      local state = humanoid:GetState()
      if humanoid.Health > 0 and not flagOf(effectsOf(me), "K.O")
        and (state == Enum.HumanoidStateType.FallingDown or state == Enum.HumanoidStateType.Ragdoll or state == Enum.HumanoidStateType.PlatformStanding) then
        humanoid.PlatformStand = false
        humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
      end
    end
    camera()
    paintTint()
    setStatus(nil)
  end
  local function enable()
    if not (mainEvent() and arm()) then
      Window.toast({ title = "Ragebot needs a spawned character", icon = "triangle-alert", tone = "warn" })
      task.defer(function() Config.set("dahood.on", false) end)
      return
    end
    lastTarget, alive, visit, limbo = nil, true, nil, nil
    table.clear(estimate); table.clear(failed); table.clear(fired); table.clear(trail)
    lastPlaced = nil
    -- (with the camera kept on the target the whole time there is nothing for a copy to do)
    if O.ghost and O.view ~= "target" then ghostOn() else ghostOff() end
    DH.on = true
    camera()
    paintTint()
    setStatus("starting")
  end
  -- ---------------------------------------------------------------- jobs
  -- One player, one goal, with the whole engine: "bring" (knocked, picked up, carried home), "kill"
  -- (knocked and stomped whatever Stomp says: a bounty), "knock" (one knock: a shot from far off).
  -- Runs the bot for the job if it was off, and gives it back as it was after.
  function DH.runJob(kind, player, opts)
    if not (player and player.Parent and player ~= LP) then return false, "No such player." end
    if DH.job then return false, "Busy: " .. DH.job.kind .. " " .. DH.job.player.Name .. "." end
    if DH.hiding or DH.farming or DH.errand then return false, "Hide, the cash round or a shop run has the body." end
    opts = opts or {}
    local started = not DH.on
    DH.job = { kind = kind, player = player, began = os.clock(), limit = opts.limit or 25, started = started, why = nil }
    if started then
      enable()
      if not DH.on then DH.job = nil; return false, "You need a spawned character." end
    end
    DH.onJob:fire(DH.job)
    return true
  end
  function DH.endJob(why)
    local job = DH.job
    if not job then return end
    DH.job = nil
    job.why = why
    if job.started and DH.on and Config.get("dahood.on") ~= true then DH.disable() end
    DH.onJob:fire(nil, job)
  end
  function side.grabbing(player) local job = DH.job; return job ~= nil and job.kind == "bring" and job.player == player end
  -- Bring, once the body is held: home with it, and done when the server has us there.
  function side.bringStep(player, me, now)
    local job = DH.job
    local _ = me
    if not job.heldAt then job.heldAt = now; drop() end
    if not home then job.done = true; return true end
    pin("spot", home.Position, home.Position + home.LookVector * 3)
    setStatus("bringing: " .. player.Name .. " (home)")
    if now - job.heldAt > 0.05 and settledFor(now) >= lag() + 0.12 then job.done = true end
    return true
  end
  function side.jobCheck(now)
    local job = DH.job
    if not job then return end
    local player = job.player
    if not player.Parent then return DH.endJob("left") end
    if now - job.began > job.limit then return DH.endJob("time") end
    local state = DH.stateOf(player)
    if job.kind == "bring" then
      if job.done then return DH.endJob("brought") end
      -- (one that resets itself the moment it is knocked can never be picked up)
      if state == "dead" and not job.heldAt then return DH.endJob("dead") end
    elseif job.kind == "knock" then
      if state == "down" or state == "dead" then return DH.endJob("knocked") end
    end
  end
  onKill:connect(function(player) if DH.job and DH.job.kind == "kill" and DH.job.player == player then DH.endJob("killed") end end)
  local function disable()
    if not DH.on then return end
    if DH.job then
      local job = DH.job
      DH.job = nil
      job.why = "stopped"
      DH.onJob:fire(nil, job)
    end
    DH.on = false
    DH.target, visit, limbo = nil, nil, nil
    paintTint()
    if DH.hiding then
      pin("void")
      if O.ghost then ghostOn() end
    end
    release()
  end
  local function hide(on)
    if on then
      if not arm() then
        Window.toast({ title = "Nothing to hide yet: no character", icon = "triangle-alert", tone = "warn" })
        task.defer(function() Config.set("dahood.hide", false) end)
        return
      end
      DH.hiding = true
      if O.ghost and not DH.on then ghostOn() end
      camera()
    elseif DH.hiding then
      DH.hiding = false
      -- come back where the ghost is standing, if that was asked for
      if ghost.model and ghost.cframe and O.ghostReturn == "ghost" and not DH.on then home = ghost.cframe end
      ghostOff()
      release()
    end
  end
  DH.enable, DH.disable, DH.hide = enable, disable, hide

  -- ---------------------------------------------------------------- build
  strict = RaycastParams.new()
  strict.FilterType = Enum.RaycastFilterType.Exclude
  strict.IgnoreWater = true
  loose = RaycastParams.new()
  loose.FilterType = Enum.RaycastFilterType.Include
  loose.RespectCanCollide = true
  roam = RaycastParams.new()
  roam.FilterType = Enum.RaycastFilterType.Exclude
  roam.RespectCanCollide = true
  roam.IgnoreWater = true
  folder = Instance.new("Folder")
  folder.Name = util.randomName()
  folder.Parent = workspace
  B.own(folder)
  focus = Instance.new("Part")
  focus.Name = "Focus"
  focus.Anchored, focus.CanCollide, focus.CanQuery, focus.CanTouch = true, false, false, false
  focus.Transparency = 1
  focus.Size = Vector3.new(1, 1, 1)
  focus.Parent = folder
  tint = Instance.new("ColorCorrectionEffect")
  tint.Name = util.randomName()
  tint.Enabled = false
  tint.Parent = S.Lighting
  B.own(tint)

  local gui = B.screen(8400)
  -- (beside whoever the camera is on, not over them: the middle of the screen is where they stand)
  statusLabel = UI.new("TextLabel", { Name = "Status", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0.5, 58, 0.5, 26),
    Size = UDim2.fromOffset(520, 18), FontFace = B.F.mono500, TextSize = 13, Text = "", TextColor3 = Color3.new(1, 1, 1), TextStrokeColor3 = Color3.new(0, 0, 0),
    TextStrokeTransparency = 0.35, TextXAlignment = Enum.TextXAlignment.Left, Visible = false, Parent = gui })
  feedFrame = UI.frame(gui, { Name = "Feed", Position = UDim2.fromOffset(0, 128), Size = UDim2.fromOffset(420, 0), AutomaticSize = Enum.AutomaticSize.Y })
  UI.list(feedFrame, "y", 3)
  -- who it is on and who comes next, under the status line (Display: Target list)
  side.hud = UI.new("TextLabel", { Name = "Targets", BackgroundTransparency = 1, Position = UDim2.new(0.5, 58, 0.5, 38), Size = UDim2.fromOffset(560, 84),
    FontFace = B.F.mono400, TextSize = 12, Text = "", TextColor3 = Color3.fromRGB(225, 225, 225), TextStrokeColor3 = Color3.new(0, 0, 0), TextStrokeTransparency = 0.4,
    TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Visible = false, Parent = gui })
  -- where the server has this body (Display: Where the server has you): what the others see of it
  side.serverBox = Instance.new("Part")
  side.serverBox.Name = "Server"
  side.serverBox.Anchored, side.serverBox.CanCollide, side.serverBox.CanQuery, side.serverBox.CanTouch, side.serverBox.CastShadow = true, false, false, false, false
  side.serverBox.Material = Enum.Material.ForceField
  side.serverBox.Size = Vector3.new(2.2, 5, 1.2)
  side.serverBox.Transparency = 1
  side.serverBox.Parent = folder
  Motion.every(function()
    local label = side.hud
    if not (label and label.Parent) then return end
    local show = DH.on and O.hudTargets and O.hudStatus
    if label.Visible ~= show then label.Visible = show end
    if show then label.Text = side.lineupText(os.clock()) end
    if not moving() then side.showServer(os.clock()) end
  end, 8, "dahood.lineup")

  Config.on("dahood.on", function(on) if on then enable() else disable() end end)
  Config.on("dahood.hide", hide)
  Config.on("dahood.ghost", function(on)
    if on and (DH.hiding or DH.on) and not (DH.on and O.view == "target") then ghostOn() elseif not on then ghostOff() end
  end)
  Config.on("dahood.ghostAlpha", function() if ghost.model then ghostOn() end end)
  Config.on("dahood.ghostFly", function() if ghost.model then ghostOn() end end)
  Config.on("dahood.view", function(view)
    if not DH.on then return end
    if O.ghost and view ~= "target" then
      if not ghost.model then ghostOn() end
    elseif not DH.hiding then
      ghostOff()
    end
  end)
  Config.on("dahood.stance", function() visit = nil end)
  Config.on("dahood.hudStatus", function() if statusLabel then statusLabel.Visible = DH.status ~= nil and O.hudStatus and moving() end end)
  Config.on("dahood.hudFeed", function(on) if feedFrame then feedFrame.Visible = on end end, true)
  for _, id in ipairs({ "dahood.tint", "dahood.tintColor" }) do Config.on(id, function() task.defer(paintTint) end) end
  B.connect(RunService.Heartbeat, place, "dahood.place")
  -- Through walls: while the body is at a target (or a pad) nothing it touches pushes it off its
  -- place. Measured on 2026-10-15: put 4 over a knocked body lying inside a wall, the body was pushed
  -- 3 studs aside and down by the wall and the stomp did nothing; with its parts not colliding it
  -- stayed 0.04 studs from over the body and the stomp killed in 0.06 s. (The humanoid puts them
  -- back every frame: so they are put out of it every frame, before the physics.)
  B.connect(RunService.Stepped, function()
    if not (O.noclip and moving() and (pinned.mode == "strike" or pinned.mode == "stomp" or pinned.mode == "spot")) then return end
    local me = B.character()
    if not me then return end
    for _, part in ipairs(me:GetDescendants()) do
      if part:IsA("BasePart") and part.CanCollide then
        part.CanCollide = false
        side.unclipped[part] = true
      end
    end
  end, "dahood.noclip")
  B.connect(RunService.Heartbeat, sight, "dahood.sight")
  B.connect(Players.PlayerRemoving, function(player)
    if DH.marked[player.UserId] then side.rejoin[player.UserId] = os.clock() end
    DH.marked[player.UserId] = nil
    if watching == player then DH.watch(nil) end
    onTargets:fire()
  end, "dahood.left")
  B.connect(RunService.Heartbeat, travel, "dahood.travel")
  B.connect(RunService.Heartbeat, goBack, "dahood.back")
  B.connect(RunService.Stepped, spring, "dahood.spring")
  B.connect(UIS.JumpRequest, airJump, "dahood.airjump")
  B.connect(UIS.JumpRequest, function() if ghost.model and ghost.physics then ghost.jump = true end end, "dahood.ghostjump")
  B.connect(Players.PlayerAdded, function(player)
    local left = side.rejoin[player.UserId]
    side.rejoin[player.UserId] = nil
    if left and os.clock() - left < REJOIN_KEEP then DH.marked[player.UserId] = true end
    onTargets:fire()
  end, "dahood.joined")
  -- what the server says back: a hit it counted, and whether it was the head
  local remote = mainEvent()
  if remote then
    B.connect(remote.OnClientEvent, function(kind, head)
      if kind ~= "HitMarker" then return end
      onHit:fire(head == true, DH.on and (DH.target or lastTarget) or nil)
      if not DH.on then return end
      DH.hits += 1
      local player = DH.target or lastTarget
      -- (the line for it is written by the effects part, once it has seen what the hit took)
      if O.hudHits and player and not DH.fx then
        local label = lastGun and GUN[lastGun] and GUN[lastGun].label or "gun"
        feed(string.format("HIT  %s  %s  %s", player.Name, head == true and "head" or "body", label), "Hit")
      end
    end, "dahood.hits")
  end
  B.onUnload:connect(function()
    DH.hiding = false
    if DH.on then disable() else release() end
    -- the camera back to its owner
    if watching then
      watching = nil
      local view, mine = workspace.CurrentCamera, B.humanoid()
      if view and mine then view.CameraSubject = mine end
    end
  end)
  -- every frame, before the body is placed: the game's own scripts hand the camera back to the
  -- character now and then, and one frame of the void on screen is one too many
  B.connect(RunService.RenderStepped, function(dt)
    ghostStep(dt)
    camera()
  end, "dahood.camera")
  task.spawn(function()
    while B.alive do
      if DH.on then
        local started = B.prof and os.clock()
        B.try("dahood.step", step)
        if DH.job then B.try("dahood.job", side.jobCheck, os.clock()) end
        if started then B.charge("dahood.step", os.clock() - started) end
      elseif DH.farming and DH.farm then B.try("dahood.farm", DH.farm.step)
      elseif DH.hiding then B.try("dahood.idle", idle) end
      task.wait()
    end
  end)
  -- what the other Da Hood files are built on
  DH.api = { O = O, pin = pin, pinned = pinned, moving = moving, arm = arm, release = release, setStatus = setStatus, feed = feed, mainEvent = mainEvent,
    effectsOf = effectsOf, flagOf = flagOf, torsoOf = torsoOf, numberOf = numberOf, armorOf = armorOf, cash = cash, reserve = reserve, myTool = myTool,
    lag = lag, ping = ping, serverNow = serverNow, fired = fired, estimate = estimate, holding = holding, send = send, folder = folder, focus = focus,
    strict = strict, gui = gui, GUN = GUN, home = function() return home end, camera = camera, clearLine = clearLine, paintTint = paintTint }
  local _ = hub
end

-- ---------------------------------------------------------------- tabs
-- One click sets these (Ragebot > Presets). Worked out in the spec's crowds and the duels against
-- the published build: the Drum Shotgun brings back 7 one-shot shells in 2.02 s where the
-- Double-Barrel brings 2 in 1.57, and in a crowd two thirds of the time went to reloads.
local PRESETS = {
  { "crowd", "Crowd killer", { guns = { "[Double-Barrel SG]", "[Drum-Shotgun]", "[Rifle]" }, fire = "fastest", part = "torso", stomp = true, finish = "above", cross = true,
    salvo = true, pipeline = true, smartReload = true, priority = "smart", stick = true, hover = "adaptive", frenzy = true, radius = 59, autoGuns = true, autoAmmo = true,
    autoArmor = true, mags = 6, spreadWeight = 1.5, threatWeight = 1, cycle = false, bunker = true, noclip = true, walls = true, pounce = false, flakOpen = false, exposeMax = 0.16 } },
  { "bots", "Bot hunter", { guns = { "[Double-Barrel SG]", "[Drum-Shotgun]", "[Rifle]" }, fire = "fastest", part = "torso", stomp = true, finish = "above", cross = true,
    salvo = true, pipeline = true, smartReload = true, priority = "threat", stick = true, hover = "swarm", frenzy = true, radius = 59, flak = true, lure = true,
    ambush = true, pounce = true, bait = true, padTrap = true, autoGuns = true, autoAmmo = true, autoArmor = true, mags = 6, threatWeight = 2, cycle = false, bunker = true, noclip = true, walls = true } },
  -- Measured against five of this hub's own ragebot on 2026-10-15: flak, the lure, the bait and the
  -- pounce each stand the body somewhere for a fifth of a second or more where five can get at it,
  -- and against five that hop the flak was taken 1 time in 18. With those off: 10 kills to none in
  -- a minute, and 12 to none the next (while they were up to less, so not the last word).
  { "pack", "Pack of bots", { guns = { "[Double-Barrel SG]", "[Drum-Shotgun]", "[Rifle]" }, fire = "fastest", part = "torso", stomp = true, finish = "above", cross = true,
    salvo = true, pipeline = true, smartReload = true, priority = "smart", stick = true, hover = "adaptive", frenzy = true, radius = 59, autoGuns = true, autoAmmo = true,
    autoArmor = true, mags = 6, spreadWeight = 1.5, threatWeight = 1, cycle = false, bunker = true, noclip = true, walls = true, flakOpen = false, exposeMax = 0.16,
    flak = false, lure = false, bait = false, pounce = false, ambush = false, padTrap = false } },
  { "show", "Show-off", { hover = "orbit", cycle = true, cycleKinds = { "orbit", "helix", "figure8", "swarm" }, cycleEvery = 2.5, strafeSpeed = 1.6, strafeHeight = 22,
    strafeRandom = 0.5, radius = 45, spin = true, facing = "spin", yawSpeed = 4, tracers = true, frenzy = true } },
}
DH.PRESETS = PRESETS
-- A random set that is still a good one: the strong presets' rules (knock first, the shot over the
-- target, stomp, salvo, smart reload), and inside the ranges they were measured to work at, a pick
-- of how it moves, how far out it goes and how it turns. Returns its name for the toast.
local GOOD = {
  hovers = { "swarm", "adaptive", "figure8", "helix", "spiral", "orbit", "wave" },
  motions = { "flicker", "orbit", "spiral", "ball", "jitter" },
  facings = { "target", "random", "spin" },
  priorities = { "smart", "threat", "closest" },
}
function DH.randomSet()
  local function pick(list) return list[math.random(#list)] end
  local function range(lo, hi, step) return math.floor((lo + math.random() * (hi - lo)) / step + 0.5) * step end
  local base = math.random() < 0.6 and PRESETS[2][3] or PRESETS[1][3]
  for key, value in pairs(base) do B.Config.set("dahood." .. key, value) end
  local hover = pick(GOOD.hovers)
  local set = {
    part = "torso", hover = hover, frenzy = true, radius = range(48, 82, 1), motion = pick(GOOD.motions), motionSpeed = range(120, 260, 10),
    strafeHeight = range(40, 100, 2), strafeRadius = range(8, 30, 1), strafeSpeed = range(18, 40, 1), strafeRandom = range(0.3, 1, 0.05),
    strafeWave = range(20, 80, 1), facing = pick(GOOD.facings), yawSpeed = range(20, 90, 5), priority = pick(GOOD.priorities),
    threatWeight = range(1, 2.5, 0.1), exposeMax = range(0.04, 0.12, 0.01), lead = range(0.17, 0.24, 0.005),
    cycle = math.random() < 0.5, cycleEvery = range(3, 7, 0.5), cycleKinds = { "spiral", "helix", "figure8", "wave" },
  }
  for key, value in pairs(set) do B.Config.set("dahood." .. key, value) end
  local names = { swarm = "Swarm", adaptive = "Adaptive", figure8 = "Figure 8", helix = "Helix", spiral = "Spiral", orbit = "Orbit", wave = "Wave" }
  return string.format("%s · %d st · %s", names[hover] or hover, set.radius, set.motion)
end

-- The two player lists as the old menus have them (the Unnamed look, src/52): who is marked and
-- who is spared as two lists, a search with its result, and the buttons under it.
local function others()
  local out = {}
  for _, player in ipairs(S.Players:GetPlayers()) do
    if player ~= B.LP then out[#out + 1] = player end
  end
  table.sort(out, function(a, b) return string.lower(a.Name) < string.lower(b.Name) end)
  return out
end
local function spared(player)
  local entry = B.Roster and B.Roster.byPlayer[player]
  return entry ~= nil and B.Roster.isFriend(entry)
end
local function unnamedTargets(box)
  local DH = B.DaHood
  local found
  local targets = box:multi({ label = "targets", options = {}, empty = "--", desc = "Tick a player to hunt them.", changed = function(list)
    for _, player in ipairs(others()) do
      local on = table.find(list, player.UserId) ~= nil
      if on ~= DH.isMarked(player) then
        if on and spared(player) then B.Roster.setFriend(B.Roster.byPlayer[player], false) end
        DH.mark(player, on)
      end
    end
  end })
  local whitelist = box:multi({ label = "whitelist", options = {}, empty = "--", desc = "Never hunted by Everyone, nearby or revenge.", changed = function(list)
    for _, player in ipairs(others()) do
      local entry = B.Roster and B.Roster.byPlayer[player]
      local on = table.find(list, player.UserId) ~= nil
      if entry and on ~= spared(player) then
        B.Roster.setFriend(entry, on)
        if on then DH.mark(player, false) end
      end
    end
    DH.onTargets:fire()
  end })
  box:toggle({ id = "dahood.everyone", label = "Everyone", desc = "Every player but the whitelist." })
  box:slider({ id = "dahood.zone", label = "Zone", desc = "Within this of where you stood. 0: off.", min = 0, max = 5000, step = 10, default = 0, curve = 2, suffix = " st" })
  local result = box:label("result: --")
  local refresh
  box:field("player...", function(text) if refresh then refresh(text) end end)
  local search = ""
  box:pair({ "whitelist", function()
    if found and B.Roster and B.Roster.byPlayer[found] then
      B.Roster.setFriend(B.Roster.byPlayer[found], not spared(found))
      if spared(found) then DH.mark(found, false) end
      DH.onTargets:fire()
    end
  end }, { "target", function()
    if not found then return end
    if spared(found) then B.Roster.setFriend(B.Roster.byPlayer[found], false) end
    DH.mark(found, not DH.isMarked(found))
  end })
  box:pair({ "clear whitelist", function()
    for _, player in ipairs(others()) do
      local entry = B.Roster and B.Roster.byPlayer[player]
      if entry and spared(player) then B.Roster.setFriend(entry, false) end
    end
    DH.onTargets:fire()
  end }, { "clear targets", function() DH.clearMarks() end })
  box:pair({ "mark who you look at", function() DH.markLooked() end }, { "mark nearest", function() DH.markNearest() end })
  local status = box:label("")
  refresh = function()
    local list = others()
    local choices, marked, friends = {}, {}, {}
    for _, player in ipairs(list) do
      choices[#choices + 1] = { player.UserId, player.Name }
      if DH.isMarked(player) then marked[#marked + 1] = player.UserId end
      if spared(player) then friends[#friends + 1] = player.UserId end
    end
    targets.options(choices); targets.show(marked)
    whitelist.options(choices); whitelist.show(friends)
    -- the search: the first whose name or shown name has those letters
    found = nil
    local wanted = string.lower(search)
    if wanted ~= "" then
      for _, player in ipairs(list) do
        if string.find(string.lower(player.Name), wanted, 1, true) or string.find(string.lower(player.DisplayName), wanted, 1, true) then found = player; break end
      end
    end
    result.set(found and string.format("result: %s (%s)%s", found.Name, found.DisplayName, DH.isMarked(found) and "  marked" or (spared(found) and "  spared" or "")) or "result: --")
  end
  -- (the search box hands its text in here)
  local fieldChanged = refresh
  refresh = function(text)
    if type(text) == "string" then search = text end
    fieldChanged()
  end
  DH.onTargets:connect(function() refresh() end)
  B.connect(S.Players.PlayerAdded, function() refresh() end, "dahood.unnamed.joined")
  refresh()
  Motion.every(function()
    if not (status.frame.Parent and Window.anyOpen()) then return end
    local DH2 = B.DaHood
    status.set((DH2.on and (DH2.status or "starting") or "off") .. string.format("  ·  %d kills, %d deaths", DH2.kills, DH2.deaths))
  end, 4, "dahood.unnamed.status")
end
local function unnamedPlayers(box)
  local DH = B.DaHood
  local chosen
  local pick = box:dropdown({ label = "player", options = { { 0, "--" } }, default = 0, changed = function(id) chosen = id end })
  local function player()
    for _, other in ipairs(others()) do
      if other.UserId == chosen then return other end
    end
    return nil
  end
  box:pair({ "view", function() local who = player(); if who then DH.watch(who) end end }, { "go to", function()
    local who = player()
    if not who then return end
    local ok, why = DH.goTo(who)
    if not ok then Window.toast({ title = "Not moved", text = why, icon = "triangle-alert", tone = "warn" }) end
  end })
  box:pair({ "bring", function()
    local who = player()
    if not who then return end
    local ok, why = DH.runJob("bring", who)
    if not ok then Window.toast({ title = "Not brought", text = why, icon = "triangle-alert", tone = "warn" }) end
  end }, { "back to yourself", function() DH.watch(nil) end })
  local line = box:label("")
  local function refresh()
    local choices = {}
    for _, other in ipairs(others()) do choices[#choices + 1] = { other.UserId, other.Name } end
    if #choices == 0 then choices[1] = { 0, "--" } end
    pick.options(choices)
    local watched = DH.watching()
    line.set(watched and ("viewing " .. watched.Name) or "")
  end
  DH.onTargets:connect(refresh)
  DH.onWatch:connect(refresh)
  refresh()
end
function DH.applyPreset(id)
  for _, preset in ipairs(PRESETS) do
    if preset[1] == id then
      for key, value in pairs(preset[3]) do Config.set("dahood." .. key, type(value) == "table" and table.clone(value) or value) end
      return preset[2]
    end
  end
  return nil
end

local function ragebotPage(hub)
  hub:page({ id = "ragebot", title = "Ragebot", icon = "crosshair", build = function(page)
    local presets = page:section({ title = "Presets", icon = "sparkles", desc = "The best settings for each kind of fight, in one click." })
    local options = {}
    for _, preset in ipairs(PRESETS) do options[#options + 1] = { preset[1], preset[2] } end
    presets:dropdown({ id = "dahood.preset", label = "Preset", desc = "Crowd: many players. Bots: other ragebots. Show-off: looks.", options = options, default = "crowd" })
    presets:button({ id = "dahood.presetApply", label = "Apply", desc = "Sets every setting it covers.", text = "Apply", run = function()
      local name = DH.applyPreset(Config.get("dahood.preset"))
      if name then Window.toast({ title = name, text = "Settings applied.", icon = "sparkles", time = 2.5 }) end
    end })
    presets:button({ id = "dahood.randomSet", label = "Random good set", desc = "A random mix, kept inside what works.", text = "Roll", run = function()
      local name = B.DaHood.randomSet()
      Window.toast({ title = "Random good set", text = name, icon = "dices", time = 3 })
    end })
    local main = page:section({ title = "Ragebot", icon = "skull", desc = "Kills every marked player, over and over." })
    main:toggle({ id = "dahood.on", label = "Ragebot", desc = "Tap its key: on/off. Hold it: pick who to hunt." })
    main:segmented({ id = "dahood.stance", label = "Stance", desc = "Blink: one strike, then gone. Hold: stays on the target.",
      options = { { "blink", "Blink" }, { "hold", "Hold" } }, default = "blink", width = 150 })
    main:button({ id = "dahood.markLook", label = "Mark looked at", desc = "The one you look at or point at. Bind it to a key.", text = "Mark", run = function() B.DaHood.markLooked() end })
    main:segmented({ id = "dahood.markBy", label = "Mark by", desc = "Look: the middle of the screen. Mouse: under the pointer.",
      options = { { "look", "Look" }, { "mouse", "Mouse" }, { "either", "Either" } }, default = "either", width = 210 })
    main:slider({ id = "dahood.markRadius", label = "Mouse reach", desc = "How near the pointer they must be.", min = 20, max = 300, step = 5, default = 90, suffix = " px" })
    main:button({ id = "dahood.markNear", label = "Mark nearest", desc = "Again unmarks them.", text = "Mark", run = function() B.DaHood.markNearest() end })
    main:button({ id = "dahood.markClear", label = "Clear marks", text = "Clear", run = function() B.DaHood.clearMarks() end })
    local line = main:note({ icon = "activity", text = "Off." })
    local function show()
      local DH = B.DaHood
      line.set((DH.on and (DH.status or "starting") or "Off.") .. string.format("    %d kills, %d deaths, %d shots sent, %d taken%s", DH.kills, DH.deaths, DH.shots, DH.taken,
        DH.lag and string.format(", server %.2f s behind", DH.lag) or ""))
    end
    B.DaHood.onStatus:connect(show)
    B.DaHood.onTargets:connect(show)
    show()

    local aim = page:section({ title = "Targeting", icon = "crosshair", desc = "Who goes first, and how many at once." })
    aim:dropdown({ id = "dahood.priority", label = "Priority", desc = "Who goes first of those that can be shot.",
      options = { { "smart", "Smart" }, { "closest", "Closest" }, { "weakest", "Weakest" }, { "threat", "Threat first" }, { "spread", "Spread kills" }, { "random", "Random" } },
      default = "smart" })
    aim:slider({ id = "dahood.threatWeight", label = "Threat weight", desc = "Smart: how much a gun out, a shot or aim at you counts.", min = 0, max = 10, step = 0.1, default = 1 })
    aim:slider({ id = "dahood.spreadWeight", label = "Spread weight", desc = "Smart: how much one not killed lately counts.", min = 0, max = 10, step = 0.1, default = 1.5 })
    aim:toggle({ id = "dahood.stick", label = "Stick to target", desc = "Keeps on a target once a stay has begun.", default = true })
    aim:toggle({ id = "dahood.salvo", label = "Salvo", desc = "Each gun's next shot goes at someone else in reach.", default = true, children = function(sub)
      sub:slider({ id = "dahood.salvoWait", label = "Salvo wait", desc = "How long a held shot may wait for one that stands.", min = 0, max = SALVO_WAIT, step = 0.05, default = SALVO_WAIT, suffix = " s" })
    end })
    aim:toggle({ id = "dahood.pipeline", label = "Pipeline", desc = "Shoots another while a body is not ready to stomp.", default = true })
    aim:toggle({ id = "dahood.walls", label = "Walls", desc = "Aims just outside a wall at one hiding in it.", default = true })
    extend("ragebot", page)

    local guns = page:section({ title = "Guns", icon = "swords" })
    local options = {}
    for _, gun in ipairs(GUNS) do options[#options + 1] = { gun.name, gun.label } end
    guns:multi({ id = "dahood.guns", label = "Guns", desc = "All held at once. Fists and wallet are put away.",
      options = options, default = { "[Rifle]", "[AUG]" }, empty = "None" })
    guns:segmented({ id = "dahood.fire", label = "Fire mode", desc = "Knock first: hardest shot first. Every gun: each gun takes a turn.",
      options = { { "fastest", "Knock first" }, { "all", "Every gun" } }, default = "fastest", width = 190 })
    guns:segmented({ id = "dahood.part", label = "Aim at", desc = "Head: twice the damage. Torso: what you asked for.", options = { { "head", "Head" }, { "torso", "Torso" } }, default = "torso" })
    guns:toggle({ id = "dahood.smartReload", label = "Smart reload", desc = "Reloads the gun that brings back the most kills first.", default = true })
    guns:note({ icon = "info", text = "Head hits do double. Drum Shotgun: 7 one-shot shells a reload." })

    local ahead = page:section({ title = "Prediction", icon = "activity", desc = "Aims ahead of targets that keep moving." })
    ahead:segmented({ id = "dahood.predict", label = "Lead", desc = "Auto: from your ping. Manual: a fixed time. Custom: base + ping x.",
      options = { { "auto", "Auto" }, { "manual", "Manual" }, { "custom", "Custom" } }, default = "auto", width = 220 })
    ahead:slider({ id = "dahood.lead", label = "Lead time", desc = "How far ahead a moving target is aimed.", min = 0, max = 1, step = 0.005, default = SEEN_LATE, suffix = " s" })
    ahead:slider({ id = "dahood.leadBase", label = "Lead base", desc = "The fixed part. Auto uses 0.1.", min = 0, max = 0.5, step = 0.005, default = LEAD_BASE, suffix = " s" })
    ahead:slider({ id = "dahood.leadMult", label = "Ping multiplier", desc = "Times your ping. Auto uses 2.", min = 0, max = 8, step = 0.05, default = 2, suffix = "x" })

    local after = page:section({ title = "Stomp", icon = "footprints" })
    after:toggle({ id = "dahood.stomp", label = "Stomp", desc = "Stomps the moment you are over the body, in the air too. A carrier is shot down first.", default = true, children = function(sub)
      sub:segmented({ id = "dahood.finish", label = "Knock from", desc = "From above: fastest stomp. Same place: shoots from your Hover spot.",
        options = { { "above", "From above" }, { "same", "Same place" } }, default = "above", width = 190 })
      sub:slider({ id = "dahood.stompUp", label = "Stomp height", desc = "It counts from 1.5 to 9.5 studs up.", min = STOMP_LOW, max = STOMP_UP, step = 0.5, default = 3.5, suffix = " st" })
      sub:slider({ id = "dahood.stompEvery", label = "Stomp retry", desc = "A missed stomp blocks the next for 0.55 s.", min = STOMP_MISS, max = 2, step = 0.05, default = STOMP_MISS, suffix = " s" })
    end })
    after:toggle({ id = "dahood.cross", label = "Cross fire", desc = "A free gun knocks anyone else hunted in reach.", default = true })

    local timing = page:section({ title = "Timing", icon = "timer", desc = "When shots go after you arrive." })
    timing:slider({ id = "dahood.arrive", label = "Arrive delay", desc = "Wait after a long hop before the first shot.", min = ARRIVE, max = 1, step = 0.01, default = ARRIVE, suffix = " s" })
    timing:toggle({ id = "dahood.bait", label = "Bait", desc = "With Lure off: stops at home so a follower comes to you.", default = true })
    timing:toggle({ id = "dahood.flak", label = "Flak", desc = "A target that never holds still is shot at the places it has been.", default = true })
    timing:toggle({ id = "dahood.flakOpen", label = "Open flak", desc = "Off: flak only from inside a wall. Safer against many.", default = true })
    timing:toggle({ id = "dahood.lure", label = "Lure", desc = "Shows for a blink so a hider or follower comes, then shoots where it does.", default = true })
    timing:toggle({ id = "dahood.ambush", label = "Ambush", desc = "One that shows itself is shot where it goes next, from far off.", default = true })
    timing:toggle({ id = "dahood.pounce", label = "Pounce", desc = "With a gun that knocks in one shot, it goes in close instead.", default = true })
    timing:toggle({ id = "dahood.padTrap", label = "Armor pad trap", desc = "One that loses armor is shot on the pad it buys it back at.", default = true })
    timing:slider({ id = "dahood.seen", label = "Seen time", desc = "How long a target must hold still first.", min = 0, max = 0.5, step = 0.01, default = 0.05, suffix = " s" })
    timing:slider({ id = "dahood.shieldLead", label = "Shield lead", desc = "How early you are in place before a shield ends.", min = 0, max = 1, step = 0.05, default = 0.1, suffix = " s" })
    timing:slider({ id = "dahood.margin", label = "Rate margin", min = RATE_MARGIN, max = 0.2, step = 0.005, default = RATE_MARGIN, suffix = " s" })
    timing:slider({ id = "dahood.switchWait", label = "Switch gap", desc = "Closer than 0.14 s and one shot is lost.", min = SWITCH_GAP, max = 0.6, step = 0.01, default = SWITCH_GAP, suffix = " s" })

    page:custom(nil, function(frame)
      local DH = B.DaHood
      local card = UI.surface(frame, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
      UI.stroke(card, "ink", "strokeA")
      local stack = UI.frame(card, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
      UI.list(stack, "y", 0)
      local top = UI.frame(stack, { Name = "Top", Size = UDim2.new(1, 0, 0, 52), LayoutOrder = 0 })
      local count = UI.text(top, "Targets", "heading", "ink", { Position = UDim2.new(0, 16, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5) })
      local clear = Controls.pillButton(top, "Clear", nil, function() DH.clearMarks() end)
      clear.AnchorPoint, clear.Position = Vector2.new(1, 0.5), UDim2.new(1, -14, 0.5, 0)
      -- a search: a few letters of a name or a display name, and the list is whoever has them
      local shownNow = {}
      local every = Controls.pillButton(top, "All", nil, function()
        for _, player in ipairs(shownNow) do DH.mark(player, true) end
      end)
      every.Name = "MarkAll"
      every.AnchorPoint, every.Position = Vector2.new(1, 0.5), UDim2.new(1, -76, 0.5, 0)
      local search, box = Controls.field(top, { Width = 150, PlaceholderText = "Search a name" })
      search.Name = "Search"
      search.AnchorPoint, search.Position = Vector2.new(1, 0.5), UDim2.new(1, -128, 0.5, 0)
      local list = UI.frame(stack, { Name = "List", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1 })
      UI.list(list, "y", 0)
      UI.pad(list, 0, 0, 6, 0)
      local rows = {}
      local WORDS = { up = "up", down = "knocked", shield = "shielded", dead = "dead", loading = "loading", none = "no body", gone = "left" }
      local function rebuild()
        for _, row in ipairs(rows) do row.frame:Destroy() end
        table.clear(rows)
        local players = S.Players:GetPlayers()
        -- the marked first, then by name
        table.sort(players, function(a, b)
          local am, bm = DH.isMarked(a), DH.isMarked(b)
          if am ~= bm then return am end
          return string.lower(a.Name) < string.lower(b.Name)
        end)
        local wanted = string.lower(box.Text)
        table.clear(shownNow)
        local marked, others = 0, 0
        for index, player in ipairs(players) do
          if player ~= B.LP then others += 1 end
          if player ~= B.LP and (wanted == "" or string.find(string.lower(player.Name), wanted, 1, true) or string.find(string.lower(player.DisplayName), wanted, 1, true)) then
            shownNow[#shownNow + 1] = player
            local row = UI.frame(list, { Name = player.Name, Size = UDim2.new(1, 0, 0, 46), LayoutOrder = index })
            UI.frame(row, { Size = UDim2.new(1, -28, 0, 1), Position = UDim2.fromOffset(14, 0), Theme = { BackgroundColor3 = "ink", BackgroundTransparency = "strokeA" } })
            local face = UI.new("ImageLabel", { Size = UDim2.fromOffset(30, 30), Position = UDim2.new(0, 14, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), BackgroundTransparency = 0.9,
              Theme = { BackgroundColor3 = "ink" }, Image = "rbxthumb://type=AvatarHeadShot&id=" .. player.UserId .. "&w=150&h=150", Parent = row })
            UI.corner(face, true)
            UI.text(row, player.DisplayName, "label", "ink", { Position = UDim2.fromOffset(56, 6), Size = UDim2.new(1, -250, 0, 18), AutomaticSize = Enum.AutomaticSize.None,
              TextTruncate = Enum.TextTruncate.AtEnd })
            UI.text(row, "@" .. player.Name, "caption", "faint", { Position = UDim2.fromOffset(56, 24), Size = UDim2.new(1, -250, 0, 16), AutomaticSize = Enum.AutomaticSize.None,
              TextTruncate = Enum.TextTruncate.AtEnd, TextSize = 11.5 })
            local state = UI.text(row, "", "mono", "sub", { Name = "State", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -184, 0.5, 0) })
            local on = DH.isMarked(player)
            if on then marked += 1 end
            local entry = B.Roster.byPlayer[player]
            local friend = entry ~= nil and B.Roster.isFriend(entry)
            -- a mark and a friend are one or the other
            local button = Controls.pillButton(row, on and "Marked" or "Mark", on and "primary" or nil, function()
              local marking = not DH.isMarked(player)
              if marking and entry and B.Roster.isFriend(entry) then B.Roster.setFriend(entry, false) end
              DH.mark(player, marking)
            end)
            button.Name = "Mark"
            button.AnchorPoint, button.Position = Vector2.new(1, 0.5), UDim2.new(1, -14, 0.5, 0)
            -- Spare: never hunted by Everyone, Anyone near you or Whoever hurts you (a mark still is)
            local spare = Controls.pillButton(row, friend and "Spared" or "Spare", nil, function()
              if not entry then return end
              local sparing = not B.Roster.isFriend(entry)
              B.Roster.setFriend(entry, sparing)
              if sparing then DH.mark(player, false) else DH.onTargets:fire() end
            end)
            spare.Name = "Spare"
            spare.AnchorPoint, spare.Position = Vector2.new(1, 0.5), UDim2.new(1, -96, 0.5, 0)
            rows[#rows + 1] = { frame = row, player = player, state = state }
          end
        end
        count.Text = others == 0 and "No one else is here" or (#rows == 0 and "No such name") or (marked .. " of " .. #rows .. " marked")
      end
      local waiting = false
      local function soon()
        if waiting then return end
        waiting = true
        task.delay(0.1, function()
          waiting = false
          if list.Parent then rebuild() end
        end)
      end
      DH.onTargets:connect(soon)
      box:GetPropertyChangedSignal("Text"):Connect(soon)
      rebuild()
      Motion.every(function()
        if not (list.Parent and Window.anyOpen()) then return end
        for _, row in ipairs(rows) do
          local character = row.player.Character
          local humanoid = character and character:FindFirstChildOfClass("Humanoid")
          local word = WORDS[DH.stateOf(row.player)] or ""
          if humanoid and word == "up" then
            local effects = character:FindFirstChild("BodyEffects")
            local armor = effects and effects:FindFirstChild("Armor")
            local extra = armor and tonumber(armor.Value) or 0
            word = extra > 0 and string.format("%d hp +%d", math.floor(humanoid.Health + 0.5), extra) or string.format("%d hp", math.floor(humanoid.Health + 0.5))
          end
          row.state.Text = word
        end
      end, 4, "dahood.targets")
    end, unnamedTargets)
  end })
end

local function movementPage(hub)
  local function studs(v) return util.comma(v) .. " st" end
  hub:page({ id = "movement", title = "Maneuvers", icon = "ghost", build = function(page)
    local at = page:section({ title = "Position", icon = "orbit", desc = "Where you shoot from." })
    at:dropdown({ id = "dahood.hover", label = "Hover", desc = "Where you shoot from. Orbit to Wave are paths round them.",
      options = { { "above", "Above" }, { "around", "Around" }, { "circle", "Circle" }, { "behind", "Behind" }, { "random", "Random" }, { "swarm", "Swarm" },
        { "adaptive", "Adaptive" }, { "orbit", "Orbit" }, { "spiral", "Spiral" }, { "helix", "Helix" }, { "figure8", "Figure 8" }, { "wave", "Wave" } }, default = "above" })
    at:toggle({ id = "dahood.frenzy", label = "Frenzy", desc = "Hops between places of that shape and shakes in each. Uses at least 60 studs.", default = true })
    at:toggle({ id = "dahood.noclip", label = "Noclip", desc = "Your body passes through walls while it works.", default = true })
    at:toggle({ id = "dahood.bunker", label = "Bunker", desc = "Stands inside a wall or floor: their shots hit the wall.", default = true })
    at:slider({ id = "dahood.exposeMax", label = "Expose max", desc = "Then on to a new place. 0 is no limit.", min = 0, max = 1, step = 0.01, default = 0, suffix = " s" })
    at:note({ icon = "info", text = "Frenzy off: the knocking shot comes from straight above." })
    at:slider({ id = "dahood.radius", label = "Radius", desc = "For every place but Above. Kept inside your guns' reach.", min = 3, max = HOVER_MAX, step = 0.5, default = 6, suffix = " st" })
    at:toggle({ id = "dahood.jitter", label = "Jitter", desc = "Keeps moving while it is there.", default = true, children = function(sub)
      sub:dropdown({ id = "dahood.motion", label = "Motion", desc = "How it moves about its place.",
        options = { { "jitter", "Jitter" }, { "orbit", "Orbit" }, { "spiral", "Spiral" }, { "flicker", "Flicker" }, { "ball", "Ball" } }, default = "jitter" })
      sub:slider({ id = "dahood.motionSpeed", label = "Speed", desc = "Turns a second.", min = 0.5, max = 240, step = 0.5, default = 6, curve = 2.5, suffix = " /s" })
      sub:slider({ id = "dahood.motionSize", label = "Size", desc = "Up to 7 studs. More and shots stop counting.", min = 0.5, max = WOBBLE, step = 0.5, default = 4, suffix = " st" })
    end })
    at:toggle({ id = "dahood.spin", label = "Spin", desc = "Off: faces the target.", default = true, children = function(sub)
      sub:dropdown({ id = "dahood.facing", label = "Facing", options = { { "random", "Random" }, { "spin", "Spin" }, { "target", "Face target" } }, default = "random" })
      sub:slider({ id = "dahood.yawSpeed", label = "Yaw speed", min = 0, max = 60, step = 0.5, default = 3, curve = 2, suffix = " /s" })
      sub:slider({ id = "dahood.yawOffset", label = "Yaw offset", min = -180, max = 180, step = 5, default = 0, suffix = " deg" })
    end })

    local strafe = page:section({ title = "Strafe", icon = "orbit", desc = "For Orbit, Spiral, Helix, Figure 8 and Wave." })
    strafe:slider({ id = "dahood.strafeHeight", label = "Height", desc = "Over the target.", min = 0, max = 250, step = 1, default = 14, suffix = " st" })
    strafe:slider({ id = "dahood.strafeSpeed", label = "Speed", desc = "Turns a second. Held under 560 st/s so shots count.", min = 0.1, max = 30, step = 0.1, default = 1.2, curve = 2, suffix = " /s" })
    strafe:slider({ id = "dahood.strafeRandom", label = "Random", desc = "Turns back and swings out now and then: harder to predict.", min = 0, max = 1, step = 0.05, default = 0.35 })
    strafe:slider({ id = "dahood.strafeWave", label = "Wave", desc = "Wave only.", min = 0, max = 80, step = 1, default = 8, suffix = " st" })
    strafe:toggle({ id = "dahood.cycle", label = "Cycle", desc = "Changes Hover every few seconds.", default = false, children = function(sub)
      sub:slider({ id = "dahood.cycleEvery", label = "Every", min = 0.2, max = 30, step = 0.1, default = 3, suffix = " s" })
      sub:multi({ id = "dahood.cycleKinds", label = "Kinds", options = { { "above", "Above" }, { "around", "Around" }, { "circle", "Circle" }, { "behind", "Behind" },
        { "swarm", "Swarm" }, { "adaptive", "Adaptive" }, { "orbit", "Orbit" }, { "spiral", "Spiral" }, { "helix", "Helix" }, { "figure8", "Figure 8" }, { "wave", "Wave" } },
        default = { "swarm", "orbit", "above" }, empty = "None" })
    end })

    local between = page:section({ title = "Wait", icon = "wind", desc = "Where you wait between shots." })
    between:dropdown({ id = "dahood.wait", label = "Wait in", desc = "Where you are between strikes.",
      options = { { "void", "The void" }, { "cloud", "A cloud round the target" }, { "cyclone", "A cyclone round the target" } }, default = "void" })
    between:slider({ id = "dahood.cloud", label = "Cloud size", min = 40, max = 5000, step = 10, default = 150, curve = 3, suffix = " st" })

    local void = page:section({ title = "Void", icon = "cloud-fog", desc = "Far out and high up, where nobody can hit you." })
    void:toggle({ id = "dahood.hide", label = "Void", desc = "Sends you to the void. Off: back where you stood.", default = false })
    void:toggle({ id = "dahood.voidRoam", label = "Void roam", desc = "A new side of the map every frame, not one corner.", default = true })
    void:slider({ id = "dahood.voidFar", label = "Void far", desc = "Held at a billion studs.", min = 5000, max = VOID_MAX, step = 1000, default = 40000, curve = 6, valueWidth = 110, format = studs })
    void:slider({ id = "dahood.voidJitter", label = "Void jitter", desc = "It never stays on one spot there.", min = 500, max = 10000000, step = 500, default = 6000, curve = 4, valueWidth = 110, format = studs })
    void:slider({ id = "dahood.voidHigh", label = "Void high", min = VOID_FLOOR, max = 1000000, step = 500, default = VOID_FLOOR, curve = 3, valueWidth = 110, format = studs })
    void:note({ icon = "info", text = "Nobody can hit you there. Knocked, you cannot go anywhere." })

    local spy = page:section({ title = "Ghost", icon = "ghost", desc = "A copy of you that only you see, while your body is away." })
    spy:toggle({ id = "dahood.ghost", label = "Ghost", desc = "It walks, runs and jumps as you do.", default = true })
    spy:toggle({ id = "dahood.ghostMatch", label = "Walk like you", desc = "Your own speed, sprint and jumps. Off: the speed below.", default = true })
    spy:slider({ id = "dahood.ghostSpeed", label = "Speed", desc = "The game walks at 16 and sprints at 22.", min = 16, max = 400, step = 1, default = 24, curve = 2.5, suffix = " st/s" })
    spy:toggle({ id = "dahood.ghostFly", label = "Ghost fly", desc = "Space up, Left Ctrl down, through walls.", default = false })
    spy:slider({ id = "dahood.ghostAlpha", label = "See-through", desc = "0: it looks like you.", min = 0, max = 95, step = 5, default = 0, suffix = "%" })
    spy:segmented({ id = "dahood.ghostReturn", label = "Return to", options = { { "ghost", "Where you walked" }, { "home", "Where it stood" } }, default = "ghost",
      width = 230 })

    local spam = page:section({ title = "Void spam", icon = "zap", desc = "Flick between the void and where you stood." })
    spam:toggle({ id = "dahood.spam", label = "Void spam", desc = "Flicks between the void and where you stood.", default = false })
    spam:slider({ id = "dahood.spamAt", label = "Spam at", min = 0.02, max = 3, step = 0.01, default = 0.45, suffix = " s" })
    spam:slider({ id = "dahood.spamVoid", label = "Spam void", min = 0.02, max = 3, step = 0.01, default = 0.15, suffix = " s" })
    spam:note({ icon = "info", text = "A stay under 0.12 s is never seen by the server." })
    extend("movement", page)
  end })
end

local function loadoutPage(hub)
  hub:page({ id = "loadout", title = "Arsenal", icon = "package", build = function(page)
    local buying = page:section({ title = "Restock", icon = "gem", desc = "Buys what you run out of." })
    buying:toggle({ id = "dahood.autoGuns", label = "Auto guns", desc = "Whenever one is missing.", default = true })
    buying:toggle({ id = "dahood.autoAmmo", label = "Auto ammo", desc = "When a gun is under one magazine in reserve.", default = true })
    buying:slider({ id = "dahood.mags", label = "Mags", min = 1, max = 50, step = 1, default = 3 })
    buying:slider({ id = "dahood.reloadBelow", label = "Reload below", desc = "Reloads in the void below this. Never over a held shot.", min = 0, max = 100, step = 5, default = 100, suffix = "%" })
    buying:toggle({ id = "dahood.autoArmor", label = "Auto armor", desc = "High-Medium Armor (130).", default = true, children = function(sub)
      sub:slider({ id = "dahood.armorBelow", label = "Armor below", min = 10, max = 130, step = 5, default = 100 })
    end })
    buying:slider({ id = "dahood.shopSafe", label = "Safe shopping", desc = "Another pad when someone stands this near one. 0: off.", min = 0, max = 120, step = 5, default = 0, suffix = " st" })

    local owned = page:section({ title = "In hand", icon = "box" })
    local line = owned:note({ icon = "info", text = "" })
    Motion.every(function()
      if not (line.frame.Parent and Window.anyOpen()) then return end
      local DH = B.DaHood
      local parts = {}
      for _, gun in ipairs(GUNS) do
        if table.find(DH.options.guns, gun.name) then
          local tool = DH.tool(gun.name)
          local ammo, max = tool and tool:FindFirstChild("Ammo"), tool and tool:FindFirstChild("MaxAmmo")
          parts[#parts + 1] = gun.label .. ": " .. (tool and string.format("%s / %s, %d in reserve", ammo and tostring(ammo.Value) or "?", max and tostring(max.Value) or "?", DH.reserve(gun.name)) or "not owned")
        end
      end
      line.set((#parts > 0 and table.concat(parts, "\n") or "No gun chosen.") .. "\nCash: $" .. util.comma(DH.cash()))
    end, 2, "dahood.owned")
    extend("loadout", page)
  end })
end

local function playerPage(hub)
  hub:page({ id = "player", title = "Player", icon = "footprints", build = function(page)
    local DH = B.DaHood
    local about = page:section({ title = "Movement", icon = "zap", desc = "For your own body, while the ragebot is off." })
    about:toggle({ id = "dahood.speed", label = "Speed", desc = "Added to where you stand. Walk speed is left alone: the game hangs if it is raised.", default = false, children = function(sub)
      sub:slider({ id = "dahood.speedValue", label = "Speed value", desc = "The game gives 16 walking, 22 sprinting.", min = 20, max = 400, step = 1, default = 60, curve = 2, suffix = " st/s" })
      sub:toggle({ id = "dahood.speedWalls", label = "Speed walls", desc = "Off: goes through them.", default = true })
    end })
    about:toggle({ id = "dahood.jump", label = "Jump", desc = "The game gives 50. Not while the game says no jumping.", default = false, children = function(sub)
      sub:slider({ id = "dahood.jumpValue", label = "Jump power", desc = "The game caps upward speed at 80 with its Anti-fling on.", min = 50, max = 250, step = 1, default = 75 })
    end })
    about:toggle({ id = "dahood.airJump", label = "Air jump", desc = "Space jumps again in the air.", default = false })
    about:toggle({ id = "dahood.back", label = "Respawn back", desc = "Your next body is put where the last one went down.", default = false })

    page:custom(nil, function(frame)
      local card = UI.surface(frame, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
      UI.stroke(card, "ink", "strokeA")
      local stack = UI.frame(card, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
      UI.list(stack, "y", 0)
      local top = UI.frame(stack, { Name = "Top", Size = UDim2.new(1, 0, 0, 52), LayoutOrder = 0 })
      local count = UI.text(top, "Players", "heading", "ink", { Position = UDim2.new(0, 16, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5) })
      local own = Controls.pillButton(top, "Back to yourself", nil, function() DH.watch(nil) end)
      own.Name = "Own"
      own.AnchorPoint, own.Position = Vector2.new(1, 0.5), UDim2.new(1, -14, 0.5, 0)
      local list = UI.frame(stack, { Name = "List", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1 })
      UI.list(list, "y", 0)
      UI.pad(list, 0, 0, 6, 0)
      local rows = {}
      local function rebuild()
        for _, row in ipairs(rows) do row.frame:Destroy() end
        table.clear(rows)
        local players = S.Players:GetPlayers()
        table.sort(players, function(a, b) return string.lower(a.Name) < string.lower(b.Name) end)
        local watched = DH.watching()
        for index, player in ipairs(players) do
          if player ~= B.LP then
            local row = UI.frame(list, { Name = player.Name, Size = UDim2.new(1, 0, 0, 46), LayoutOrder = index })
            UI.frame(row, { Size = UDim2.new(1, -28, 0, 1), Position = UDim2.fromOffset(14, 0), Theme = { BackgroundColor3 = "ink", BackgroundTransparency = "strokeA" } })
            local face = UI.new("ImageLabel", { Size = UDim2.fromOffset(30, 30), Position = UDim2.new(0, 14, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), BackgroundTransparency = 0.9,
              Theme = { BackgroundColor3 = "ink" }, Image = "rbxthumb://type=AvatarHeadShot&id=" .. player.UserId .. "&w=150&h=150", Parent = row })
            UI.corner(face, true)
            UI.text(row, player.DisplayName, "label", "ink", { Position = UDim2.fromOffset(56, 6), Size = UDim2.new(1, -396, 0, 18), AutomaticSize = Enum.AutomaticSize.None,
              TextTruncate = Enum.TextTruncate.AtEnd })
            UI.text(row, "@" .. player.Name, "caption", "faint", { Position = UDim2.fromOffset(56, 24), Size = UDim2.new(1, -396, 0, 16), AutomaticSize = Enum.AutomaticSize.None,
              TextTruncate = Enum.TextTruncate.AtEnd, TextSize = 11.5 })
            local away = UI.text(row, "", "mono", "sub", { Name = "Away", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -244, 0.5, 0) })
            local view = Controls.pillButton(row, watched == player and "Viewing" or "View", watched == player and "primary" or nil, function() DH.watch(player) end)
            view.Name = "Watch"
            view.AnchorPoint, view.Position = Vector2.new(1, 0.5), UDim2.new(1, -140, 0.5, 0)
            -- Bring: knocked, picked up and carried back to where you stand (already down: straight to the pick-up)
            local bring = Controls.pillButton(row, "Bring", nil, function()
              local ok, why = DH.runJob("bring", player)
              Window.toast(ok and { title = "Bringing " .. player.DisplayName, icon = "hand", time = 2 }
                or { title = "Not brought", text = why, icon = "triangle-alert", tone = "warn" })
            end)
            bring.Name = "Bring"
            bring.AnchorPoint, bring.Position = Vector2.new(1, 0.5), UDim2.new(1, -72, 0.5, 0)
            local go = Controls.pillButton(row, "Go", nil, function()
              local ok, why = DH.goTo(player)
              if not ok then Window.toast({ title = "Not moved", text = why, icon = "triangle-alert", tone = "warn" }) end
            end)
            go.Name = "GoTo"
            go.AnchorPoint, go.Position = Vector2.new(1, 0.5), UDim2.new(1, -14, 0.5, 0)
            rows[#rows + 1] = { frame = row, player = player, away = away }
          end
        end
        count.Text = #rows == 0 and "No one else is here" or (watched and ("Viewing " .. watched.DisplayName) or "Players")
        own.Visible = watched ~= nil
      end
      local waiting = false
      local function soon()
        if waiting then return end
        waiting = true
        task.delay(0.1, function()
          waiting = false
          if list.Parent then rebuild() end
        end)
      end
      DH.onTargets:connect(soon)
      DH.onWatch:connect(soon)
      rebuild()
      Motion.every(function()
        if not (list.Parent and Window.anyOpen()) then return end
        local mine = B.root()
        for _, row in ipairs(rows) do
          local character = row.player.Character
          local theirs = character and character:FindFirstChild("HumanoidRootPart")
          row.away.Text = (mine and theirs) and (util.comma(math.floor((theirs.Position - mine.Position).Magnitude + 0.5)) .. " st") or ""
        end
      end, 4, "dahood.players")
    end, unnamedPlayers)

    extend("player", page)

    local places = page:section({ title = "Teleports", icon = "map-pin", desc = "Shop pads, by what they sell." })
    local kinds = {}
    for _, item in ipairs(DH.places()) do kinds[#kinds + 1] = { item, item } end
    if #kinds == 0 then kinds[1] = { "", "The shop has not loaded" } end
    -- (a pad chosen before that this map does not have is not kept)
    local chosen = Config.get("dahood.place")
    local known = false
    for _, kind in ipairs(kinds) do known = known or kind[1] == chosen end
    if not known then Config.set("dahood.place", kinds[1][1], true) end
    places:dropdown({ id = "dahood.place", label = "Shop pad", options = kinds, default = "" })
    places:button({ id = "dahood.placeGo", label = "Teleport", text = "Go", run = function()
      local ok, why = DH.goToPlace(Config.get("dahood.place"))
      if not ok then Window.toast({ title = "Not moved", text = why, icon = "triangle-alert", tone = "warn" }) end
    end })

    local stay = page:section({ title = "Stay online", icon = "shield-check" })
    stay:toggle({ id = "world.antiAfk", label = "Anti-AFK", desc = "Stops the 20 minute idle kick. On by default.", bindable = false })
    local line = stay:note({ icon = "activity", text = "" })
    Motion.every(function()
      if not (line.frame.Parent and Window.anyOpen()) then return end
      local afk = B.World and B.World.afk
      if not afk then return end
      if not Config.get("world.antiAfk") then
        line.set("Off: left alone for twenty minutes, you will be dropped.")
      elseif afk.answered == 0 then
        line.set("On. Nothing to answer yet: you have not been idle.")
      else
        local gone = os.clock() - afk.last
        line.set(string.format("On. Answered %d time%s, the last %s ago.", afk.answered, afk.answered == 1 and "" or "s", gone < 90 and (math.floor(gone) .. " s") or (math.floor(gone / 60) .. " min")))
      end
    end, 1, "dahood.afk")
  end })
end

local function displayPage(hub)
  hub:page({ id = "display", title = "HUD", icon = "eye", build = function(page)
    local view = page:section({ title = "Camera", icon = "camera" })
    view:segmented({ id = "dahood.view", label = "View", desc = "Auto: the target while it is shot at, you the rest of the time.",
      options = { { "auto", "Auto" }, { "target", "Target" }, { "home", "Yourself" } }, default = "auto", width = 210 })
    view:slider({ id = "dahood.camGlide", label = "Glide", desc = "How softly the view follows. 0: stuck to them.", min = 0, max = 100, step = 5, default = 60, suffix = "%" })
    view:slider({ id = "dahood.camCut", label = "Cut after", desc = "A hop longer than this cuts instead of gliding.", min = 20, max = 500, step = 10, default = 90, suffix = " st" })
    view:toggle({ id = "dahood.hudStatus", label = "Status line", desc = "What it is doing, mid screen.", default = true })
    view:toggle({ id = "dahood.hudFeed", label = "Kill feed", desc = "Each kill, top left.", default = true })
    view:toggle({ id = "dahood.hudHits", label = "Hits in the feed", desc = "A line for every hit.", default = true })
    view:toggle({ id = "dahood.hudTargets", label = "Target list", desc = "Who it is on and who is next, under the status.", default = true })
    view:toggle({ id = "dahood.desync", label = "Show server body", desc = "A box where the others see your body.", default = false })

    local shots = page:section({ title = "Shot effects", icon = "zap" })
    shots:toggle({ id = "dahood.tracers", label = "Bullet tracers", default = true, children = function(sub)
      sub:color({ id = "dahood.tracerColor", label = "Colour", default = Color3.fromRGB(255, 45, 45) })
      sub:slider({ id = "dahood.tracerLife", label = "Stay for", min = 0.05, max = 5, step = 0.05, default = 0.35, suffix = " s" })
    end })
    shots:toggle({ id = "dahood.tint", label = "World tint", desc = "Only while it runs.", default = false, children = function(sub)
      sub:color({ id = "dahood.tintColor", label = "Colour", default = Color3.fromRGB(255, 120, 120) })
    end })
    extend("display", page)
  end })
end

B.game({
  id = "dahood",
  name = "Da Hood",
  tagline = "Hunt. Farm. Vanish.",
  universes = { 1008451066 },
  places = { 2788229376 },
  icon = "crosshair",
  universal = { "visuals" },          -- ESP and the rest of that tab; nothing else of Universal starts
  tabs = function(hub)
    start(hub)
    for _, part in ipairs(DH.parts) do
      if part.start then B.try("dahood." .. part.id, part.start, hub) end
    end
    ragebotPage(hub)
    movementPage(hub)
    playerPage(hub)
    loadoutPage(hub)
    extend("page", hub)
    displayPage(hub)
  end,
})
end
do -- dahood_bounty.lua
-- ============================================================================
--  Da Hood     the bounty hunter: someone has a price on their head, it goes
--              and collects it
--
--  Read from the game (version 3275): a bounty is set at one of the posters
--  (workspace.MAP.BountyPosters, a prompt on each) through
--  Remotes.SetBounty(name, amount), $100k to $8m ("Amount is out of range
--  bounds [100k - 8m]", answered live). Every poster shows it: Texts.PlayerName
--  and Texts.Bounty, each a SurfaceGui label. The server also tells everyone of
--  one of a million or more (MainEvent "HighBounty", player, amount).
--
--  A bounty found is a "kill" job for the ragebot engine: knocked and stomped
--  whatever Stomp is set to, then back where the body stood.
-- ============================================================================
local B = B or ...
local S, Config, Window = B.S, B.Config, B.Window
local DH = B.DaHood

local bounty = { seen = {}, hunted = 0, claimed = 0, last = nil }
DH.bounty = bounty

-- "$1,250,000", "1.25M", "250K" -> a number
local function amountOf(text)
  text = string.upper(tostring(text or ""))
  local digits = string.gsub(text, "[^%d%.KMB]", "")
  local number, unit = string.match(digits, "([%d%.]+)([KMB]?)")
  number = tonumber(number)
  if not number then return 0 end
  if unit == "K" then number *= 1e3 elseif unit == "M" then number *= 1e6 elseif unit == "B" then number *= 1e9
  elseif not string.find(text, "%.", 1, true) then number = tonumber((string.gsub(text, "[^%d]", ""))) or number end
  return number
end
-- the player a poster names: "@name", a display name, or the name itself
local function playerOf(text)
  text = string.lower((string.gsub(tostring(text or ""), "^%s*@", "")))
  text = string.gsub(text, "%s+$", "")
  if text == "" then return nil end
  for _, player in ipairs(S.Players:GetPlayers()) do
    if string.lower(player.Name) == text then return player end
  end
  for _, player in ipairs(S.Players:GetPlayers()) do
    if string.lower(player.DisplayName) == text then return player end
  end
  return nil
end
bounty.amountOf, bounty.playerOf = amountOf, playerOf

local function start()
  local LP = B.LP
  local O
  local map = {}
  for id, default in pairs({ bounty = false, bountyMin = 100000, bountyFriends = false, bountyBusy = false }) do
    Config.define("dahood." .. id, default)
    map[id] = "dahood." .. id
  end
  O = Config.mirror(map)
  bounty.options = O

  local announced = {}             -- player -> amount, from the server's own notice
  local function read()
    local found = {}
    local map = workspace:FindFirstChild("MAP")
    local posters = map and map:FindFirstChild("BountyPosters")
    for _, poster in ipairs(posters and posters:GetChildren() or {}) do
      local texts = poster:FindFirstChild("Texts")
      local nameLabel = texts and texts:FindFirstChild("PlayerName") and texts.PlayerName:FindFirstChildWhichIsA("SurfaceGui", true)
      local amountLabel = texts and texts:FindFirstChild("Bounty") and texts.Bounty:FindFirstChildWhichIsA("SurfaceGui", true)
      nameLabel = nameLabel and nameLabel:FindFirstChildWhichIsA("TextLabel")
      amountLabel = amountLabel and amountLabel:FindFirstChildWhichIsA("TextLabel")
      local player = nameLabel and playerOf(nameLabel.Text)
      if player then
        local amount = amountOf(amountLabel and amountLabel.Text)
        if not found[player] or amount > found[player] then found[player] = amount end
      end
    end
    for player, amount in pairs(announced) do
      if player.Parent and not found[player] then found[player] = amount end
    end
    return found
  end
  bounty.read = read
  local remote = DH.api.mainEvent()
  if remote then
    B.connect(remote.OnClientEvent, function(kind, who, amount)
      if kind == "HighBounty" and typeof(who) == "Instance" and who:IsA("Player") then announced[who] = tonumber(amount) or 0 end
    end, "dahood.bounty.notice")
  end
  local function friend(player)
    local roster = B.Roster
    local entry = roster and roster.byPlayer and roster.byPlayer[player]
    return entry ~= nil and roster.isFriend(entry)
  end
  local function step()
    local found = read()
    bounty.seen = found
    -- (a bounty that is gone from the posters was collected, by us or someone else)
    for player in pairs(announced) do
      if not player.Parent then announced[player] = nil end
    end
    if not O.bounty or DH.job then return end
    -- (with the ragebot running on its own targets, only if that is asked for)
    if DH.on and not O.bountyBusy then return end
    if DH.hiding or DH.farming or DH.errand then return end
    local best, most
    for player, amount in pairs(found) do
      if player ~= LP and amount >= O.bountyMin and (O.bountyFriends or not friend(player)) then
        local state = DH.stateOf(player)
        if (state == "up" or state == "down" or state == "shield") and (not most or amount > most) then best, most = player, amount end
      end
    end
    if best then
      local ok = DH.runJob("kill", best, { limit = 40 })
      if ok then
        bounty.hunted += 1
        bounty.last = string.format("%s ($%s)", best.Name, B.util.comma(math.floor(most)))
        Window.toast({ title = "Bounty: " .. best.DisplayName, text = "$" .. B.util.comma(math.floor(most)), icon = "crosshair", time = 3 })
      end
    end
  end
  DH.onJob:connect(function(job, over)
    if job == nil and over and over.kind == "kill" and over.why == "killed" then
      bounty.claimed += 1
      announced[over.player] = nil
    end
  end)
  B.Motion.every(step, 2, "dahood.bounty")
end

local function ragebot(page)
  local Motion = B.Motion
  local box = page:section({ title = "Bounty hunter", icon = "trophy", desc = "Someone gets a bounty: it goes, knocks, stomps and collects." })
  box:toggle({ id = "dahood.bounty", label = "Auto bounty", desc = "Hunts whoever is on the bounty posters.", default = false })
  box:slider({ id = "dahood.bountyMin", label = "At least", desc = "Only bounties this big.", min = 100000, max = 8000000, step = 50000, default = 100000, curve = 2, format = function(v) return "$" .. B.util.comma(v) end })
  box:toggle({ id = "dahood.bountyBusy", label = "Even while hunting", desc = "Leaves your marked targets for a bounty.", default = false })
  box:toggle({ id = "dahood.bountyFriends", label = "Friends too", desc = "Off: friends are never hunted for one.", default = false })
  local line = box:note({ icon = "info", text = "" })
  Motion.every(function()
    if not (line.frame.Parent and Window.anyOpen()) then return end
    local b = DH.bounty
    local names = {}
    for player, amount in pairs(b.seen or {}) do names[#names + 1] = string.format("%s $%s", player.Name, B.util.comma(math.floor(amount))) end
    line.set((#names == 0 and "No bounties up." or ("Up now: " .. table.concat(names, ", ") .. "."))
      .. (b.hunted > 0 and string.format("  Hunted %d, collected %d.", b.hunted, b.claimed) or ""))
  end, 1, "dahood.bounty.line")
end

DH.parts[#DH.parts + 1] = { id = "bounty", start = start, ragebot = ragebot }
end
do -- dahood_cash.lua
-- ============================================================================
--  Da Hood     the cash round
--
--  Breaks the cashiers and picks up what falls out of them. Run by hand, or by
--  the ragebot itself in the time it has to spare: all of it when it cannot pay
--  for a gun, and otherwise the seconds before a dead target can be hurt again.
--
--  Measured on the live server (2026-10-12, version 3267, two accounts):
--    * workspace.Cashiers holds 29 "CA$HIER" with a Humanoid of 100 health. A
--      gun hurts one: a Rifle shot took 99, one Double-Barrel shell 115.5. The
--      shooter has to be in range (refused from 1,147 studs). The vaults are left
--      alone: eleven shells at one were all taken and did nothing.
--    * Fists do too: a light punch 6.3 to 8.1, a punch held 1.6 s 70 (held 1.2 s
--      it is a light one). About 5 s a cashier.
--    * A broken one drops four "MoneyDrop" parts in the same frame, 3.8 to 4.7
--      studs from it ($225 to $500 each). A click on one counts from 14 studs
--      (20 was refused), not for the first 0.05 s after arriving, and only one
--      pick-up is taken every 0.52 s: clicks every 0.1 s took the four at 0.07,
--      0.69, 1.21 and 1.73 s after the break.
--    * A cashier is whole again 240.0 s after it broke.
--  So a round of all of them is about 70 s for some $43,000, every four minutes.
--
--  Fists are what it uses unless guns are asked for. On 2026-10-13 the second
--  account was kicked by the game (its message: "Stop.", error 267) 17 s into a
--  round with a shotgun, about a cashier every two seconds. With its fists, a
--  cashier every eight or nine seconds, it had done eight minutes of rounds that
--  day and was not. Which of the two it was (the gun, or how fast) was not found
--  out: that would have taken more kicks.
-- ============================================================================
local B = B or ...
local S, util, Motion, Config, Window = B.S, B.util, B.Motion, B.Config, B.Window
local DH = B.DaHood

local REACH = 11             -- studs from a drop a click on it is made from: 14 was taken, 20 refused
local CLICK_EVERY = 0.06     -- s between clicks on a drop: one that is refused costs nothing
local PICK_GAP = 0.52        -- s between two pick-ups the server takes
local RESPAWN = 240          -- s until a broken cashier is whole again
local STAND = 6              -- studs from a cashier it is shot from: its drops fall 3.8 to 4.7 studs from it
local FIST = 3.4             -- and punched from (3.6 was taken)
local CHARGE = 1.65          -- s a punch is held to be the heavy one
local RETRY = 0.07           -- s between two tries of a shot, at the least
local SETTLE = 0.16          -- s after arriving until the server is taken to have the body there (less, if the ragebot has timed it as less)
local LEAST = 2.6            -- s one cashier takes with a gun at the most: with less to spare none is begun
local LEAST_FIST = 7         -- and with fists
local GIVE_UP = 60           -- s a cashier that could not be broken is left alone
local OTHER_SIDE = 3         -- s before another side of one is tried, after a stay that took nothing off it
local NO_USE = 2.6           -- s of punching that takes nothing off a cashier before the stay is given up
local SIDES = {}
for index = 0, 7 do
  local turn = index * math.pi / 4
  SIDES[#SIDES + 1] = Vector3.new(math.cos(turn), 0, math.sin(turn))
end

local farm = { LEAST = LEAST, earned = 0, broken = 0, picked = 0, status = nil, PICK_GAP = PICK_GAP, RESPAWN = RESPAWN }
DH.farm = farm

local function start()
  local api = DH.api
  local LP = B.LP
  local O
  -- (kept for good: a table that forgets loses a cashier's time with nothing else holding it)
  local downAt = {}                                     -- per cashier: when it was seen broken
  local bad = {}                                        -- per cashier: until when it is left alone
  local skipped = {}                                    -- per drop: until when it is left alone
  local sides = {}                                      -- per cashier: the sides of it a stay took nothing from
  local worked = {}                                     -- per cashier: the side it was last broken from (it is the same one when it comes back)
  local noReload = {}                                   -- per gun: until when a reload that did nothing is not asked for again
  local shotAt = {}                                     -- per gun: when it last fired at a cashier
  local lastAt                                          -- where the last one worked on stands
  local began, beganCash                                -- when this run started, and with how much
  local params = RaycastParams.new()
  params.FilterType = Enum.RaycastFilterType.Exclude
  params.IgnoreWater = true

  local map = {}
  for id, default in pairs({ cash = false, cashAuto = true, cashGoal = 0, cashTool = "fists", cashLoose = true, cashAvoid = 40, cashWait = "void", cashGrab = false }) do
    Config.define("dahood." .. id, default)
    map[id] = "dahood." .. id
  end
  -- never armed by a saved setting: it moves the character the moment it is on
  if Config.get("dahood.cash") then Config.set("dahood.cash", false) end
  O = Config.mirror(map)
  farm.options = O

  local function running() return B.alive and (DH.on or O.cash) end
  -- waits, and says whether the round is still meant to be going
  local function rest(seconds)
    local untilAt = os.clock() + seconds
    repeat task.wait() until os.clock() >= untilAt or not running()
    return running()
  end
  local function say(text)
    farm.status = text
    api.setStatus(text)
  end

  -- ---------------------------------------------------------------- what is on the map
  local function cashiers()
    local out = {}
    local folder = workspace:FindFirstChild("Cashiers")
    for _, model in ipairs(folder and folder:GetChildren() or {}) do
      if model.Name == "CA$HIER" then
        local humanoid, head = model:FindFirstChildOfClass("Humanoid"), model:FindFirstChild("Head")
        if humanoid and head and head:IsA("BasePart") then
          local whole = humanoid.Health > 0
          if whole then downAt[model] = nil elseif not downAt[model] then downAt[model] = os.clock() end
          out[#out + 1] = { model = model, humanoid = humanoid, head = head, whole = whole }
        end
      end
    end
    return out
  end
  -- a drop that is gone is forgotten (they come and go by the hundred)
  local function forget()
    for drop in pairs(skipped) do
      if not drop.Parent then skipped[drop] = nil end
    end
  end
  local function drops()
    forget()
    local ignored = workspace:FindFirstChild("Ignored")
    local folder = ignored and ignored:FindFirstChild("Drop")
    local out = {}
    for _, item in ipairs(folder and folder:GetChildren() or {}) do
      if item.Name == "MoneyDrop" and item:IsA("BasePart") and item:FindFirstChildOfClass("ClickDetector") then out[#out + 1] = item end
    end
    return out
  end
  -- is anyone else standing within `reach` of there? (someone knocked or dead is nobody)
  local function crowded(position, reach)
    if reach <= 0 then return false end
    for _, player in ipairs(S.Players:GetPlayers()) do
      if player ~= LP then
        local state = DH.stateOf(player)
        local character = player.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        if root and (state == "up" or state == "shield") and (root.Position - position).Magnitude <= reach then return true end
      end
    end
    return false
  end
  farm.cashiers, farm.drops, farm.crowded = cashiers, drops, crowded
  -- s until a broken one is whole again (at the most, for one that was broken before it was first seen)
  function farm.left(model, now)
    local at = downAt[model]
    return at and math.max(0, at + RESPAWN - (now or os.clock())) or nil
  end
  -- how many are whole, how many there are, and how long until the next one is
  function farm.count()
    local whole, soonest = 0, nil
    local list = cashiers()
    local now = os.clock()
    for _, cashier in ipairs(list) do
      if cashier.whole then whole += 1 else
        local left = math.max(0, (downAt[cashier.model] or now) + RESPAWN - now)
        if not soonest or left < soonest then soonest = left end
      end
    end
    return whole, #list, soonest
  end

  -- ---------------------------------------------------------------- what to break one with
  -- every gun that is on us with a round in it, the hardest shot first
  local function loaded(me)
    local out = {}
    if O.cashTool == "fists" then return out end
    for _, kind in ipairs(DH.GUNS) do
      local tool = api.myTool(kind.name)
      if tool and tool:FindFirstChild("Handle") and api.numberOf(tool, "Ammo", 0) > 0 then
        out[#out + 1] = { name = kind.name, tool = tool, hits = kind.hits or 1, cooldown = api.numberOf(tool, "ShootingCooldown", kind.cooldown),
          shot = api.numberOf(tool, "Damage", kind.damage) * (kind.hits or 1) }
      end
    end
    table.sort(out, function(a, b) return a.shot > b.shot end)
    local _ = me
    return out
  end
  local function fists() return (api.myTool("Combat")) end
  -- "gun", "fist" or nil
  local function weapon(me)
    if #loaded(me) > 0 then return "gun" end
    return fists() and "fist" or nil
  end
  farm.weapon = function() local me = B.character(); return me and weapon(me) or nil end

  -- Where to stand for a cashier: on a floor beside it with nothing between the body and its Head,
  -- the side nearest its own height first (its drops fall beside it, and have to be in reach).
  local function standFor(cashier, distance)
    local me = B.character()
    local centre = cashier.model:GetBoundingBox().Position
    local best
    local tried = sides[cashier.model]
    local known = worked[cashier.model]
    for index, side in ipairs(SIDES) do
      local at = centre + side * distance
      params.FilterDescendantsInstances = { me, cashier.model, api.folder }
      local floor = workspace:Raycast(at + Vector3.new(0, 3, 0), Vector3.new(0, -14, 0), params)
      if floor then
        local feet = Vector3.new(at.X, floor.Position.Y + 3, at.Z)
        local eye = feet + Vector3.new(0, 1.5, 0)
        params.FilterDescendantsInstances = { me, api.folder }
        local hit = workspace:Raycast(eye, cashier.head.Position - eye, params)
        if hit and hit.Instance:IsDescendantOf(cashier.model) and not (tried and tried[index]) then
          -- (the side it was broken from before, before any other)
          local score = math.abs(feet.Y - centre.Y) - (index == known and 1000 or 0)
          if not best or score < best.score then best = { at = feet, score = score, centre = centre, side = index } end
        end
      end
    end
    return best, centre
  end

  -- With a gun: the hardest loaded shot, sent again every RETRY until the round count answers,
  -- then the next gun (or the same one when its cooldown is over) until the cashier is broken.
  -- The first try goes out when the server is taken to have the body there, not before (sent on
  -- arriving and every 0.07 s after, the tries at 0, 0.07, 0.13 and 0.20 s were refused and the one
  -- at 0.24 taken). A try that is taken is answered a trip there and back later: the next waits
  -- for that, or a second shell goes into a cashier the first has already broken (a shotgun's
  -- second shot is held by the server and fired a cooldown later).
  local function shootDown(cashier, deadline)
    local me, pack = B.character(), LP:FindFirstChildOfClass("Backpack")
    local lastGun, lastFire, misses, useless = nil, -math.huge, 0, 0
    if not rest(math.min(DH.lag or SETTLE, SETTLE) + 0.02) then return false end
    while cashier.humanoid.Health > 0 and os.clock() < deadline and running() do
      local root = B.root()
      if not (root and me.Parent) then return false end
      local now = os.clock()
      local pick
      for _, gun in ipairs(loaded(me)) do
        local ready = (shotAt[gun.name] or -math.huge) + gun.cooldown + DH.rate.margin
        if lastGun and lastGun ~= gun.name then ready = math.max(ready, lastFire + DH.gap(lastGun, gun.name)) end
        if ready <= now then pick = gun; break end
      end
      if not pick then
        if #loaded(me) == 0 then return false end
        task.wait()
      else
        -- the first tool in the hand has to be a gun, or the server takes no shot at all
        if pack then
          for _, item in ipairs(me:GetChildren()) do
            if item:IsA("Tool") and not api.GUN[item.Name] then item.Parent = pack end
          end
        end
        if pick.tool.Parent ~= me then pick.tool.Parent = me end
        local before, was = api.numberOf(pick.tool, "Ammo", 0), cashier.humanoid.Health
        api.send(pick, root.Position + Vector3.new(0, 1.5, 0), cashier.head.Position, cashier.head)
        local sent = os.clock()
        local gap = math.max(RETRY, (DH.answer or (api.ping() * 2 + 0.05)) + 0.04)
        repeat task.wait() until api.numberOf(pick.tool, "Ammo", 0) < before or cashier.humanoid.Health <= 0 or os.clock() - sent >= gap
        if api.numberOf(pick.tool, "Ammo", 0) < before then
          local at = os.clock()
          shotAt[pick.name], lastGun, lastFire, misses = at, pick.name, at, 0
          -- (on the ragebot's own books too: it plans its next strike by when each gun last fired)
          api.fired[pick.name] = { at = at, shots = 1, step = pick.cooldown + DH.rate.margin }
          api.estimate[pick.name] = nil
          -- A shot the server took shows on the cashier with it. Two that took nothing off it:
          -- something is in the way, and every one more is a round thrown away.
          local seen = os.clock()
          while cashier.humanoid.Health >= was - 0.5 and os.clock() - seen < 0.25 and running() do task.wait() end
          if cashier.humanoid.Health >= was - 0.5 then
            useless += 1
            if useless >= 2 then return false end
          end
        else
          misses += 1
          if misses > 14 then return false end
        end
      end
    end
    return cashier.humanoid.Health <= 0
  end
  -- Nothing loaded, and a gun with rounds in reserve: it is reloaded. Only on its own: with the
  -- ragebot on the ragebot reloads, in the void and never over a shot the server is holding.
  local function reload(me)
    if O.cashTool == "fists" or #loaded(me) > 0 then return false end
    local remote, pack = api.mainEvent(), LP:FindFirstChildOfClass("Backpack")
    if not remote then return false end
    local now = os.clock()
    local pick, hardest
    for _, kind in ipairs(DH.GUNS) do
      local tool = api.myTool(kind.name)
      if tool and tool:FindFirstChild("Handle") and api.numberOf(tool, "MaxAmmo", 0) > 0 and api.reserve(kind.name) > 0 and not (noReload[kind.name] and noReload[kind.name] > now) then
        local shot = api.numberOf(tool, "Damage", kind.damage) * (kind.hits or 1)
        if not hardest or shot > hardest then pick, hardest = tool, shot end
      end
    end
    if not pick then return false end
    say("cash: reloading")
    -- (it is reloaded in the hand, and a gun has to be the first thing there)
    if pack then
      for _, item in ipairs(me:GetChildren()) do
        if item:IsA("Tool") and not api.GUN[item.Name] then item.Parent = pack end
      end
    end
    if pick.Parent ~= me then pick.Parent = me end
    local before, began, seen = api.numberOf(pick, "Ammo", 0), os.clock(), false
    remote:FireServer("Reload", pick)
    while os.clock() - began < 5 and running() do
      task.wait()
      local busy = api.flagOf(api.effectsOf(B.character()), "Reload")
      seen = seen or busy
      if not busy and (api.numberOf(pick, "Ammo", 0) > before or (not seen and os.clock() - began > 0.7)) then break end
    end
    if api.numberOf(pick, "Ammo", 0) <= before then noReload[pick.Name] = os.clock() + 20 end
    api.estimate[pick.Name] = nil
    farm.reloads = (farm.reloads or 0) + 1
    return true
  end
  -- With fists: one heavy punch, then light ones as fast as they go.
  local function punchDown(cashier, deadline)
    local me, humanoid = B.character(), B.humanoid()
    local combat = fists()
    if not (me and humanoid and combat) then return false end
    local effects = api.effectsOf(me)
    humanoid:EquipTool(combat)
    if not rest(0.35) then return false end
    if cashier.humanoid.Health > 30 then
      combat:Activate()
      local ok = rest(CHARGE)
      combat:Deactivate()
      if not (ok and rest(0.45)) then return false end
    end
    -- (a punch that lands shows on the cashier at once: NO_USE of punching with nothing to show is given up)
    local least, since = cashier.humanoid.Health, os.clock()
    while cashier.humanoid.Health > 0 and os.clock() < deadline and running() do
      if cashier.humanoid.Health < least - 0.5 then least, since = cashier.humanoid.Health, os.clock() end
      if os.clock() - since > NO_USE then break end
      if not api.flagOf(effects, "Attacking") then
        combat:Activate()
        task.wait(0.03)
        combat:Deactivate()
      end
      task.wait()
    end
    humanoid:UnequipTools()
    return cashier.humanoid.Health <= 0
  end

  -- Every drop within `radius` of `around`, the nearest to the body first: a click every
  -- CLICK_EVERY until it is gone (the server takes one pick-up in half a second).
  local function collect(around, radius, deadline)
    local took = 0
    while os.clock() < deadline and running() do
      local root = B.root()
      if not root then break end
      local now = os.clock()
      local best, bestAway
      for _, drop in ipairs(drops()) do
        if (drop.Position - around).Magnitude <= radius and not (skipped[drop] and skipped[drop] > now) then
          local away = (drop.Position - root.Position).Magnitude
          if not bestAway or away < bestAway then best, bestAway = drop, away end
        end
      end
      if not best then break end
      if bestAway > REACH then
        -- over it: a move of a few studs is the same place to the server
        api.pin("spot", best.Position + Vector3.new(0, 3.2, 0))
        if bestAway > REACH + 9 and not rest(math.max(api.lag(), 0.16)) then break end
      end
      local detector = best:FindFirstChildOfClass("ClickDetector")
      local tried = os.clock()
      while best.Parent and detector and os.clock() < deadline and os.clock() - tried < 2.2 and running() do
        fireclickdetector(detector)
        if not rest(CLICK_EVERY) then break end
      end
      if best.Parent then skipped[best] = os.clock() + 20 else
        took += 1
        farm.picked += 1
      end
    end
    return took
  end
  farm.collect = collect

  -- the nearest whole cashier nobody is standing at
  local function nextCashier(from)
    local now = os.clock()
    local best, bestAway
    for _, cashier in ipairs(cashiers()) do
      if cashier.whole and not (bad[cashier.model] and bad[cashier.model] > now) and not crowded(cashier.head.Position, O.cashAvoid) then
        local away = (cashier.head.Position - from).Magnitude
        if not bestAway or away < bestAway then best, bestAway = cashier, away end
      end
    end
    return best
  end
  -- loose cash that nobody is standing at, the nearest first
  local function strayDrop(from)
    local now = os.clock()
    local best, bestAway
    for _, drop in ipairs(drops()) do
      if not (skipped[drop] and skipped[drop] > now) and not crowded(drop.Position, O.cashAvoid) then
        local away = (drop.Position - from).Magnitude
        if not bestAway or away < bestAway then best, bestAway = drop, away end
      end
    end
    return best
  end

  function farm.wanted()
    if type(fireclickdetector) ~= "function" then return false end
    return O.cash or (O.cashAuto and DH.broke ~= nil)
  end
  -- One cashier, or one lot of loose cash, inside `spare` seconds. True when something was done.
  function farm.visit(spare)
    local me, root = B.character(), B.root()
    if not (me and root) then return false end
    local from = lastAt or (api.home() and api.home().Position) or root.Position
    local kind = weapon(me)
    local need = kind == "gun" and LEAST or LEAST_FIST
    local cashier = kind and spare >= need and nextCashier(from) or nil
    local before = api.cash()
    local started = os.clock()
    if cashier then
      local stand, centre = standFor(cashier, kind == "gun" and STAND or FIST)
      if not stand then
        bad[cashier.model] = started + GIVE_UP
        return true
      end
      local deadline = started + math.min(spare, kind == "gun" and 6 or 12) - 0.25
      local healthWas = cashier.humanoid.Health
      say("cash: breaking a cashier" .. (kind == "fist" and " (fists)" or ""))
      lastAt = centre
      api.focus.CFrame = CFrame.new(centre)
      api.pin("spot", stand.at, Vector3.new(centre.X, stand.at.Y, centre.Z))
      local broke
      if kind == "gun" then broke = shootDown(cashier, deadline) else
        broke = rest(math.max(api.lag(), 0.2)) and punchDown(cashier, deadline)
      end
      if broke then
        farm.broken += 1
        downAt[cashier.model] = os.clock()
        say("cash: picking up")
        -- (what falls out is on this client a frame or two after the cashier is seen to break:
        -- seen live, the first one of a round was left with all four lying there)
        local seen = os.clock()
        local function fallen()
          for _, drop in ipairs(drops()) do
            if (drop.Position - centre).Magnitude <= 16 then return true end
          end
          return false
        end
        while not fallen() and os.clock() - seen < 0.6 and running() do task.wait() end
        sides[cashier.model] = nil
        worked[cashier.model] = stand.side
        collect(centre, 16, math.max(deadline, os.clock() + math.min(2.4, math.max(spare - (os.clock() - started) - 0.2, 0))))
      elseif cashier.humanoid.Health > 0 and running() and cashier.humanoid.Health >= healthWas - 0.5 then
        -- Nothing taken off it in the whole stay: that side of it is no good (seen live: fists at
        -- one cashier for two minutes and more with not a point off it). Another side next time;
        -- and when no side is left, it is left alone for as long as a broken one takes to come back.
        local tried = sides[cashier.model]
        if not tried then tried = {}; sides[cashier.model] = tried end
        tried[stand.side] = true
        local left = 0
        for index = 1, #SIDES do
          if not tried[index] then left += 1 end
        end
        bad[cashier.model] = os.clock() + (left > 0 and OTHER_SIDE or RESPAWN)
        if left == 0 then sides[cashier.model] = nil end
        farm.gaveUp = (farm.gaveUp or 0) + 1
      elseif cashier.humanoid.Health > 0 and os.clock() >= deadline - 0.05 and kind == "gun" then
        bad[cashier.model] = os.clock() + GIVE_UP        -- shot at for the whole stay and still standing: something is in the way
      end
    elseif O.cashLoose and spare >= 1.2 then
      local drop = strayDrop(from)
      if not drop then return false end
      say("cash: picking up loose cash")
      lastAt = drop.Position
      api.focus.CFrame = CFrame.new(drop.Position)
      api.pin("spot", drop.Position + Vector3.new(0, 3.2, 0))
      if rest(math.max(api.lag(), 0.16)) then collect(drop.Position, 14, started + math.min(spare, 6) - 0.2) end
    else
      return false
    end
    farm.earned += math.max(0, api.cash() - before)
    if DH.on then api.pin("void") end
    return true
  end

  -- On its own (the ragebot off): cashier after cashier, and somewhere out of the way in between.
  function farm.step()
    local me, root, humanoid = B.character(), B.root(), B.humanoid()
    local effects = api.effectsOf(me)
    if not (me and root and humanoid and effects) or humanoid.Health <= 0 or api.flagOf(effects, "Dead") or not me:FindFirstChild("FULLY_LOADED_CHAR") then
      api.pin(nil)
      say("cash: respawning")
      return
    end
    if api.flagOf(effects, "K.O") then
      api.pin(nil)
      say("cash: knocked")
      return
    end
    if DH.steady then DH.steady(humanoid) elseif humanoid:GetStateEnabled(Enum.HumanoidStateType.Seated) then humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, false) end
    if O.cashGoal > 0 and api.cash() >= O.cashGoal then
      Window.toast({ title = "Cash round done", text = "$" .. util.comma(api.cash()) .. " in hand.", icon = "gem", tone = "ok" })
      Config.set("dahood.cash", false)
      return
    end
    local home = api.home()
    -- (a reload takes a second or two: out of the way for it)
    if #loaded(me) == 0 and O.cashTool ~= "fists" then
      local dry = false
      for _, kind in ipairs(DH.GUNS) do
        local tool = api.myTool(kind.name)
        if tool and api.reserve(kind.name) > 0 and not (noReload[kind.name] and noReload[kind.name] > os.clock()) then dry = true end
      end
      if dry then
        if O.cashWait == "void" or not home then api.pin("void") else api.pin("spot", home.Position) end
        if reload(me) then return end
      end
    end
    if farm.visit(30) then return end
    local whole, total, soonest = farm.count()
    if O.cashWait == "void" or not home then api.pin("void") else api.pin("spot", home.Position) end
    if not weapon(me) then say("cash: no loaded gun and no fists")
    elseif whole > 0 then say("cash: " .. whole .. " of " .. total .. " up, someone is at each")
    else say(string.format("cash: next cashier in %d s", math.ceil(soonest or RESPAWN))) end
  end

  local function switch(on)
    if on then
      if not (api.mainEvent() and api.arm()) then
        Window.toast({ title = "The cash round needs a spawned character", icon = "triangle-alert", tone = "warn" })
        task.defer(function() Config.set("dahood.cash", false) end)
        return
      end
      began, beganCash = os.clock(), api.cash()
      farm.began = began
      lastAt = nil
      DH.farming = true
      api.camera()
    elseif DH.farming then
      DH.farming = false
      farm.status = nil
      local humanoid = B.humanoid()
      if humanoid then pcall(function() humanoid:UnequipTools() end) end
      if not DH.on and not DH.hiding then
        api.pin(nil)
        api.release()
      end
    end
  end
  Config.on("dahood.cash", switch)
  B.onUnload:connect(function() DH.farming = false end)
  local _ = beganCash

  -- Cash near the player's own feet, while nothing here is moving the body: one drop in reach is
  -- clicked every CLICK_EVERY (the server takes one in half a second anyway).
  task.spawn(function()
    while B.alive do
      if O.cashGrab and not api.moving() and type(fireclickdetector) == "function" then
        local root = B.root()
        if root then
          local best, bestAway
          for _, drop in ipairs(drops()) do
            local away = (drop.Position - root.Position).Magnitude
            if away <= REACH and (not bestAway or away < bestAway) then best, bestAway = drop, away end
          end
          local detector = best and best:FindFirstChildOfClass("ClickDetector")
          if detector then
            local before = api.cash()
            B.try("dahood.grab", fireclickdetector, detector)
            task.wait(CLICK_EVERY)
            if api.cash() > before then
              farm.earned += api.cash() - before
              farm.picked += 1
            end
          end
        end
      end
      task.wait(O.cashGrab and CLICK_EVERY or 0.5)
    end
  end)
end

local function page(hub)
  hub:page({ id = "cash", title = "Cash", icon = "gem", build = function(page)
    local round = page:section({ title = "Cash farm", icon = "gem", desc = "Breaks cashiers and picks up what falls." })
    round:toggle({ id = "dahood.cash", label = "Cash farm", desc = "With the ragebot on, it goes between kills. Never on at launch." })
    round:toggle({ id = "dahood.cashAuto", label = "Auto farm", desc = "The ragebot does a round by itself when it cannot pay.", default = true })
    round:slider({ id = "dahood.cashGoal", label = "Goal", desc = "The farm stops at this much cash.", min = 0, max = 2000000, step = 5000, default = 0, curve = 2.4, valueWidth = 96,
      format = function(v) return v <= 0 and "Never" or ("$" .. util.comma(v)) end })
    local line = round:note({ icon = "activity", text = "" })

    local how = page:section({ title = "Farm", icon = "wrench" })
    how:segmented({ id = "dahood.cashTool", label = "Tool", desc = "Guns are faster. A test account was kicked 17 s into a round with one.", options = { { "fists", "Fists" }, { "auto", "Guns" } }, default = "fists", width = 150 })
    how:toggle({ id = "dahood.cashLoose", label = "Loose cash", desc = "Picks up cash lying about the map.", default = true })
    how:slider({ id = "dahood.cashAvoid", label = "Avoid range", desc = "Skips a cashier with someone this near. 0: never.", min = 0, max = 300, step = 5, default = 40, suffix = " st" })
    how:segmented({ id = "dahood.cashWait", label = "Wait in", desc = "While every cashier is broken.", options = { { "void", "The void" }, { "home", "Home" } }, default = "void", width = 150 })
    how:note({ icon = "info", text = "Fists: about 8 s a cashier. Each comes back after 4 minutes." })

    local own = page:section({ title = "On foot", icon = "footprints" })
    own:toggle({ id = "dahood.cashGrab", label = "Cash grab", desc = "Picks up any cash within reach as you walk.", default = false })

    Motion.every(function()
      if not (line.frame.Parent and Window.anyOpen()) then return end
      local farm = B.DaHood.farm
      local whole, total, soonest = farm.count()
      local text = string.format("Cash $%s    earned $%s    %d broken    %d picked up", util.comma(B.DaHood.cash()), util.comma(farm.earned), farm.broken, farm.picked)
      if farm.began and farm.earned > 0 and B.DaHood.farming then
        local hours = math.max(os.clock() - farm.began, 1) / 3600
        text = text .. string.format("    $%s an hour", util.comma(farm.earned / hours))
      end
      text = text .. string.format("\nCashiers up: %d of %d%s", whole, total, (soonest and whole < total) and string.format(", the next in %d s", math.ceil(soonest)) or "")
      if B.DaHood.broke then text = text .. "\nShort of $" .. util.comma(B.DaHood.broke) .. " for what the ragebot needs." end
      line.set(text)
    end, 2, "dahood.cash")
  end })
end

DH.parts[#DH.parts + 1] = { id = "cash", start = start, page = page }
end
do -- dahood_combat.lua
-- ============================================================================
--  Da Hood     Combat: your own shooting, made better
--
--  Aimbot, silent aim, a FOV ring, a shot from far (the bot hops in range for
--  it), rapid fire, kill aura, target strafe, a cursor of its own, anti slow,
--  no jump cooldown, rocket and grenade dodge, no recoil, a longer zoom.
--
--  How the shooting works here (read from the game, version 3275, and checked
--  live): every gun asks ReplicatedStorage.Modules.GunHandler where it is
--  aimed (getAim) at the moment it fires, and `require` from here gives the
--  very same table the game uses (one in memory). So silent aim is that one
--  function answering with a direction to the target: the gun's own script
--  then shoots, with its own spread, sound and effects, and sends what the
--  server expects. One Double-Barrel shell through it: getAim 10 times,
--  shoot 5 (a pellet each), 1 shell spent.
--  A rocket is a Model in workspace.Ignored holding a MeshPart "Launcher",
--  about 60 studs a second; a thrown grenade a Part "Handle" there, gone
--  2.2 s later; both leave an "explosion" part where they burst.
--  Recoil is the server's "ShootingRecoil", which turns the camera a little.
--  Not working any more (measured with two accounts): NetworkIsSleeping
--  "desync" (the other screen saw every stud walked) and velocity spoofing
--  (half a second of jitter, then the true path).
-- ============================================================================
local B = B or ...
local S, Config, Window, UI, Motion, util = B.S, B.Config, B.Window, B.UI, B.Motion, B.util
local DH = B.DaHood

local combat = { target = nil, point = nil, shots = 0, dodges = 0, auraShots = 0 }
DH.combat = combat

local PARTS = { torso = { "UpperTorso", "Torso" }, head = { "Head" }, root = { "HumanoidRootPart" } }

local function start()
  local api = DH.api
  local LP = B.LP
  local UIS, RS = S.UserInputService, S.RunService
  local O
  local map = {}
  for id, default in pairs({
    aimbot = false, aimSmooth = 35, aimPart = "torso", aimPredict = true, aimFov = 180, aimVisible = true, aimKnocked = true, aimFriends = true,
    silent = false, silentChance = 100, fovShow = true, fovFollow = "mouse", fovColor = Color3.fromRGB(255, 255, 255), fovFill = 96,
    bulletTp = false, bulletKill = false, rapid = false, aura = false, auraRange = 60, strafe = false, strafeRadius = 12, strafeHeight = 4,
    strafeSpeed = 6, cursor = false, cursorSize = 18, cursorSpin = 90, cursorPulse = true, cursorColor = Color3.fromRGB(255, 255, 255),
    cursorColor2 = Color3.fromRGB(120, 170, 255), targetMark = true, antiSlow = false, noJumpCd = false, dodge = false, dodgeRange = 28,
    noRecoil = false, camZoom = false, camZoomMax = 400, noSpread = false, noSpreadAmount = 100,
  }) do
    Config.define("dahood." .. id, default)
    map[id] = "dahood." .. id
  end
  O = Config.mirror(map)
  combat.options = O

  local function friend(player)
    local roster = B.Roster
    local entry = roster and roster.byPlayer and roster.byPlayer[player]
    return entry ~= nil and roster.isFriend(entry)
  end
  local function partOf(character, kind)
    for _, name in ipairs(PARTS[kind] or PARTS.torso) do
      local part = character:FindFirstChild(name)
      if part and part:IsA("BasePart") then return part end
    end
    return character:FindFirstChild("HumanoidRootPart")
  end
  local sight = RaycastParams.new()
  sight.FilterType = Enum.RaycastFilterType.Exclude
  sight.IgnoreWater = true
  local function visible(from, part, character)
    local ignore = { B.character(), character }
    local ignored = workspace:FindFirstChild("Ignored")
    if ignored then ignore[#ignore + 1] = ignored end
    sight.FilterDescendantsInstances = ignore
    local hit = workspace:Raycast(from, part.Position - from, sight)
    return hit == nil
  end
  -- where to aim at a body: its part, led by how it is moving (what is drawn of another player is old)
  local function aimPoint(character, part)
    local point = part.Position
    if O.aimPredict then
      local root = character:FindFirstChild("HumanoidRootPart")
      local velocity = root and root.AssemblyLinearVelocity or Vector3.new()
      if velocity.Magnitude < 400 then point += velocity * (DH.lead and DH.lead() or 0.12) end
    end
    return point
  end
  combat.aimPoint = aimPoint
  -- the FOV ring's middle: the pointer, or the middle of the screen
  local function centre()
    local view = workspace.CurrentCamera
    if O.fovFollow == "centre" and view then return view.ViewportSize / 2 end
    return UIS:GetMouseLocation()
  end
  -- the one to aim at: inside the ring, nearest its middle
  local function pick(range)
    local view = workspace.CurrentCamera
    if not view then return nil end
    local middle = centre()
    local camPos = view.CFrame.Position
    local best, bestOff, bestPart
    for _, player in ipairs(S.Players:GetPlayers()) do
      local character = player ~= LP and player.Character
      if character and character.Parent and not (O.aimFriends and friend(player)) then
        local state = DH.stateOf(player)
        if state == "up" or (state == "down" and not O.aimKnocked) then
          local part = partOf(character, O.aimPart)
          if part then
            local screen, on = view:WorldToViewportPoint(part.Position)
            -- (GetMouseLocation and WorldToViewportPoint share one space)
            local off = Vector2.new(screen.X, screen.Y) - middle
            if on and screen.Z > 0 and off.Magnitude <= (range or O.aimFov) and (not O.aimVisible or visible(camPos, part, character)) then
              if not bestOff or off.Magnitude < bestOff then best, bestOff, bestPart = player, off.Magnitude, part end
            end
          end
        end
      end
    end
    return best, bestPart
  end
  combat.pick = pick
  -- the nearest in the world within `range` studs with a clear line from this body (kill aura)
  local function nearest(range)
    local root = B.root()
    if not root then return nil end
    local best, bestAway, bestPart
    for _, player in ipairs(S.Players:GetPlayers()) do
      local character = player ~= LP and player.Character
      if character and character.Parent and not friend(player) and DH.stateOf(player) == "up" then
        local part = partOf(character, O.aimPart)
        local away = part and (part.Position - root.Position).Magnitude
        if away and away <= range and (not bestAway or away < bestAway) and visible(root.Position, part, character) then best, bestAway, bestPart = player, away, part end
      end
    end
    return best, bestPart
  end
  local function gunInHand()
    local me = B.character()
    if not me then return nil end
    for _, tool in ipairs(me:GetChildren()) do
      if tool:IsA("Tool") and api.GUN[tool.Name] and tool:FindFirstChild("Ammo") then return tool end
    end
    return nil
  end
  local function automatic(tool) return tool:FindFirstChild("GunClientAutomatic") ~= nil end
  local function playing() return not Window.anyOpen() and UIS:GetFocusedTextBox() == nil end

  -- ---------------------------------------------------------------- silent aim: the game's own aim, answered
  -- (looked for on a thread of its own: a game without it would hold every tab back while it waited)
  task.spawn(function()
    local handler
    pcall(function() handler = require(S.ReplicatedStorage:WaitForChild("Modules", 5):WaitForChild("GunHandler", 5)) end)
    B.identity()
    local original = handler and handler.getAim
    if type(original) == "function" and B.alive then
      local function ours(origin, range, ...)
        local point = combat.point
        if point and typeof(origin) == "Vector3" and (O.silent or combat.forced) then
          local off = point - origin
          if off.Magnitude > 0.05 then return off.Unit, off.Magnitude end
        end
        return original(origin, range, ...)
      end
      handler.getAim = ours
      B.onUnload:connect(function() if handler.getAim == ours then handler.getAim = original end end)
      combat.hooked = true
    end
    -- no spread: a shotgun asks GunHandler.shotgunSpread(gun) for its five pellets' offsets (the game's
    -- Spread.roll, seeded by the server's key) and the index it sends with the shot. The server does not
    -- hold a pellet to its offset (measured 2026-10-10: five of five claimed at one point counted, at 5,
    -- 40 and 100 studs), so the offsets are cut by the amount asked for and nothing else changes.
    local roll = handler and handler.shotgunSpread
    if type(roll) == "function" and B.alive then
      local function tight(gun, ...)
        local offsets, index = roll(gun, ...)
        if O.noSpread and type(offsets) == "table" then
          combat.tightened = (combat.tightened or 0) + 1
          local keep = math.clamp(1 - O.noSpreadAmount / 100, 0, 1)
          local out = {}
          for i, offset in ipairs(offsets) do out[i] = typeof(offset) == "Vector3" and offset * keep or offset end
          return out, index
        end
        return offsets, index
      end
      handler.shotgunSpread = tight
      B.onUnload:connect(function() if handler.shotgunSpread == tight then handler.shotgunSpread = roll end end)
    end
  end)

  -- ---------------------------------------------------------------- on screen: the ring, the mark, the cursor
  local gui = B.screen(8650)
  local ring = UI.frame(gui, { Name = "Fov", AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Visible = false })
  UI.corner(ring, true)
  local ringLine = Instance.new("UIStroke"); ringLine.Thickness = 1.5; ringLine.Parent = ring
  local dot = UI.frame(gui, { Name = "TargetDot", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(7, 7), BackgroundColor3 = Color3.fromRGB(255, 70, 70),
    BackgroundTransparency = 0, Visible = false })
  UI.corner(dot, true)
  local mark = Instance.new("Highlight")
  mark.FillTransparency, mark.OutlineTransparency = 0.75, 0
  mark.FillColor, mark.OutlineColor = Color3.fromRGB(255, 60, 60), Color3.fromRGB(255, 60, 60)
  mark.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
  mark.Enabled = false
  mark.Parent = gui
  -- the cursor: four arms and a dot, turning and breathing, in two colours
  local cursor = UI.frame(gui, { Name = "Cursor", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(40, 40), Visible = false })
  local arms = {}
  for index = 1, 4 do
    local arm = UI.frame(cursor, { Name = "Arm" .. index, AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 0, BackgroundColor3 = Color3.new(1, 1, 1) })
    local edge = Instance.new("UIStroke"); edge.Color = Color3.new(0, 0, 0); edge.Transparency = 0.35; edge.Parent = arm
    local shade = Instance.new("UIGradient"); shade.Parent = arm
    arms[index] = { frame = arm, shade = shade }
  end
  local core = UI.frame(cursor, { Name = "Dot", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(3, 3), BackgroundTransparency = 0 })
  UI.corner(core, true)
  local spin, cursorOn = 0, false
  local function showCursor(on)
    if on == cursorOn then return end
    cursorOn = on
    cursor.Visible = on
    UIS.MouseIconEnabled = not on
  end
  B.onUnload:connect(function() UIS.MouseIconEnabled = true end)

  -- ---------------------------------------------------------------- each frame
  local swing = 0
  local strafeHome, strafing = nil, false
  local function stopStrafe()
    if not strafing then return end
    strafing = false
    DH.strafing = false
    api.release()
  end
  RS:BindToRenderStep("BasedCombat", Enum.RenderPriority.Camera.Value + 1, B.safe("dahood.combat", function(dt)
    local view = workspace.CurrentCamera
    if not view then return end
    local now = os.clock()
    local wantAim = O.aimbot or O.silent or O.strafe or O.bulletTp
    local target, part
    if wantAim and B.character() then target, part = pick() end
    -- the kill aura's own target takes the shot when there is one
    local auraTarget, auraPart
    -- (the aura is on its own: it works with the menu open too, only not while typing)
    if O.aura and UIS:GetFocusedTextBox() == nil then auraTarget, auraPart = nearest(O.auraRange) end
    combat.target = auraTarget or target
    local aimingAt = auraTarget or target
    local aimingPart = auraPart or part
    combat.point = aimingPart and aimPoint(aimingAt.Character, aimingPart) or nil
    if combat.point and O.silentChance < 100 and math.random(100) > O.silentChance then combat.point = nil end
    combat.forced = auraTarget ~= nil
    -- the aimbot: the camera turned onto the target (smoothly, unless set to 0)
    if O.aimbot and target and part and playing() then
      local point = aimPoint(target.Character, part)
      local goal = CFrame.lookAt(view.CFrame.Position, point)
      local alpha = O.aimSmooth <= 0 and 1 or math.clamp(dt * (60 / math.max(O.aimSmooth, 1)) * 2.2, 0.02, 1)
      view.CFrame = view.CFrame:Lerp(goal, alpha)
    end
    -- the ring
    local showRing = O.fovShow and (O.aimbot or O.silent or O.bulletTp) and playing()
    ring.Visible = showRing
    if showRing then
      local at = centre()
      local size = O.aimFov * 2
      ring.Position = UDim2.fromOffset(at.X, at.Y)
      ring.Size = UDim2.fromOffset(size, size)
      ringLine.Color = O.fovColor
      ring.BackgroundColor3 = O.fovColor
      ring.BackgroundTransparency = math.clamp(O.fovFill / 100, 0, 1)
    end
    -- the target: a dot on the point and the body lit
    local markOn = O.targetMark and combat.target ~= nil and combat.point ~= nil
    if markOn then
      local screen, on = view:WorldToViewportPoint(combat.point)
      dot.Visible = on and screen.Z > 0
      dot.Position = UDim2.fromOffset(screen.X, screen.Y)
      if mark.Adornee ~= combat.target.Character then mark.Adornee = combat.target.Character end
      mark.Enabled = true
    else
      dot.Visible = false
      mark.Enabled = false
    end
    -- the cursor
    local wantCursor = O.cursor and playing()
    showCursor(wantCursor)
    if wantCursor then
      local mouse = UIS:GetMouseLocation()
      cursor.Position = UDim2.fromOffset(mouse.X, mouse.Y)
      spin = (spin + dt * O.cursorSpin) % 360
      swing = swing + dt
      local size = O.cursorSize
      local gap = size * 0.28 + (O.cursorPulse and math.sin(swing * 5) * size * 0.08 or 0)
      local length = size * 0.42
      cursor.Rotation = spin
      for index, arm in ipairs(arms) do
        local angle = (index - 1) * math.pi / 2
        local offset = gap + length / 2
        arm.frame.Position = UDim2.new(0.5, math.cos(angle) * offset, 0.5, math.sin(angle) * offset)
        arm.frame.Size = (index % 2 == 1) and UDim2.fromOffset(length, 2) or UDim2.fromOffset(2, length)
        arm.frame.BackgroundColor3 = Color3.new(1, 1, 1)
        arm.shade.Color = ColorSequence.new(O.cursorColor, O.cursorColor2)
        arm.shade.Rotation = (index % 2 == 1) and 0 or 90
      end
      core.BackgroundColor3 = O.cursorColor
    end
    -- rapid fire: the gun's own trigger, pulled every frame while the button is held (each gun keeps
    -- its own rate; a semi-auto fires as fast as it is allowed)
    if O.rapid and playing() and UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
      local tool = gunInHand()
      if tool and not automatic(tool) then pcall(function() tool:Activate() end) end
    end
    local _ = now
  end))
  B.onUnload:connect(function() pcall(function() RS:UnbindFromRenderStep("BasedCombat") end) end)

  -- ---------------------------------------------------------------- the kill aura's trigger
  local auraHeld = nil
  Motion.every(function()
    if not O.aura then
      if auraHeld then pcall(function() auraHeld:Deactivate() end); auraHeld = nil end
      return
    end
    local tool = gunInHand()
    -- empty with rounds to spare: reloaded (one at a time, as the game allows)
    if tool and api.numberOf(tool, "Ammo", 0) == 0 and api.reserve(tool.Name) > 0 and os.clock() - (combat.reloadAt or 0) > 1.2
      and not api.flagOf(api.effectsOf(B.character()), "Reload") then
      combat.reloadAt = os.clock()
      local remote = api.mainEvent()
      if remote then remote:FireServer("Reload", tool) end
    end
    if combat.forced and tool and UIS:GetFocusedTextBox() == nil and not api.moving() then
      if automatic(tool) then
        if auraHeld ~= tool then pcall(function() tool:Activate() end); auraHeld = tool end
      else
        pcall(function() tool:Activate() end)
      end
      combat.auraShots += 1
    elseif auraHeld then
      pcall(function() auraHeld:Deactivate() end)
      auraHeld = nil
    end
  end, 20, "dahood.aura")

  -- ---------------------------------------------------------------- a shot from far: the bot goes in range for it
  B.connect(UIS.InputBegan, function(input, processed)
    if input.UserInputType ~= Enum.UserInputType.MouseButton1 or processed or not O.bulletTp or not playing() then return end
    local target = combat.target
    local character = target and target.Character
    local root, tool = B.root(), gunInHand()
    if not (character and root) then return end
    local part = partOf(character, O.aimPart)
    if not part then return end
    -- in reach of the gun in the hand, with a line to it: the gun's own shot does it
    local reach = tool and tool:FindFirstChild("Range") and tool.Range.Value or 0
    if tool and (part.Position - root.Position).Magnitude <= reach * 0.92 and visible(root.Position, part, character) then return end
    local ok, why = DH.runJob(O.bulletKill and "kill" or "knock", target, { limit = O.bulletKill and 12 or 4 })
    if ok then combat.shots += 1
    elseif why then Window.toast({ title = "No shot from far", text = why, icon = "triangle-alert", tone = "warn", time = 2 }) end
  end, "dahood.bullettp")

  -- ---------------------------------------------------------------- target strafe
  B.connect(RS.Heartbeat, function(dt)
    local target = O.strafe and combat.target
    local character = target and target.Character
    local torso = character and api.torsoOf(character)
    local me, root, humanoid = B.character(), B.root(), B.humanoid()
    local able = me and root and humanoid and humanoid.Health > 0 and not api.flagOf(api.effectsOf(me), "K.O")
    if not (torso and able and playing()) or (api.moving() and not strafing) or DH.job then
      stopStrafe()
      return
    end
    if not strafing then
      if not api.arm() then return end
      strafing, DH.strafing = true, true
      strafeHome = root.CFrame
    end
    DH.steady(humanoid)
    swing += dt * O.strafeSpeed
    local at = torso.Position + Vector3.new(math.cos(swing) * O.strafeRadius, O.strafeHeight, math.sin(swing) * O.strafeRadius)
    root.CFrame = CFrame.lookAt(at, torso.Position)
    root.AssemblyLinearVelocity = Vector3.new()
  end, "dahood.strafe")
  Config.on("dahood.strafe", function(on) if not on then stopStrafe() end end)
  local _ = strafeHome

  -- ---------------------------------------------------------------- anti slow, and no jump cooldown
  -- The game writes the walk and jump itself every frame (never touched here: its Animate script
  -- hangs the client when the walk is above what it last wrote). Slowed (blocking walks at 5,
  -- reloading and hurt take some off, tasers and spray stop it), the body is carried on along the
  -- way it walks to the normal 16. A jump the game says no to only for jumping too often (five in
  -- a row: 1.5 s of 0) is given back; knocked, held, cuffed or stunned stays no.
  B.connect(RS.Heartbeat, function(dt)
    if not O.antiSlow or api.moving() or DH.strafing then return end
    local me, root, humanoid = B.character(), B.root(), B.humanoid()
    if not (me and root and humanoid) or humanoid.Health <= 0 or root.Anchored then return end
    local walk, direction = humanoid.WalkSpeed, humanoid.MoveDirection
    local normal = (Config.get("dahood.speed") and math.max(Config.get("dahood.speedValue") or 16, 16)) or 16
    if walk <= 0 or walk >= normal or direction.Magnitude < 0.05 or Config.get("dahood.speed") then return end
    root.CFrame += direction.Unit * ((normal - walk) * math.min(dt, 0.1))
  end, "dahood.antislow")
  B.connect(RS.Stepped, function()
    if not O.noJumpCd then return end
    local me, humanoid = B.character(), B.humanoid()
    local effects = me and api.effectsOf(me)
    if not (humanoid and effects) or humanoid.Health <= 0 or humanoid.JumpPower > 0 then return end
    if api.flagOf(effects, "K.O") or api.flagOf(effects, "Cuff") or me:FindFirstChild("GRABBING_CONSTRAINT") then return end
    local movement = effects:FindFirstChild("Movement")
    if movement and (movement:FindFirstChild("NoJumping") or movement:FindFirstChild("NoWalkSpeed")) then return end
    local grabbed = effects:FindFirstChild("Grabbed")
    if grabbed and grabbed.Value then return end
    humanoid.JumpPower = Config.get("dahood.jump") and Config.get("dahood.jumpValue") or 50
  end, "dahood.nojumpcd")

  -- ---------------------------------------------------------------- rockets and grenades: out of the way
  local threats = {}          -- part -> true: a rocket (Launcher) or a thrown grenade (a Handle in Ignored)
  local function watchThreat(item)
    if not item:IsA("BasePart") then return end
    if item.Name == "Launcher" and item.Parent and item.Parent:IsA("Model") and item.Parent.Parent and item.Parent.Parent.Name == "Ignored" then threats[item] = os.clock()
    elseif item.Name == "Handle" and item.Parent and item.Parent.Name == "Ignored" then threats[item] = os.clock() end
  end
  local ignored = workspace:FindFirstChild("Ignored")
  if ignored then
    B.connect(ignored.DescendantAdded, function(item) task.defer(watchThreat, item) end, "dahood.threats")
  end
  local dodging, clearSince = false, nil
  B.connect(RS.Heartbeat, function()
    local root = B.root()
    local danger = false
    for part in pairs(threats) do
      if not part.Parent then threats[part] = nil
      elseif O.dodge and root then
        -- where it is, and where it will be in the next half second
        local velocity = part.AssemblyLinearVelocity
        local from = part.Position
        local mine = (dodging and api.home() and api.home().Position) or root.Position
        for step = 0, 5 do
          if ((from + velocity * (step * 0.1)) - mine).Magnitude <= O.dodgeRange then danger = true; break end
        end
      end
    end
    if danger and not dodging then
      if api.moving() or DH.job or not root then return end
      if not api.arm() then return end
      dodging, DH.dodging, clearSince = true, true, nil
      combat.dodges += 1
      DH.hiding = true
      api.pin("void")
      api.setStatus("dodging (void)")
    elseif dodging and not danger then
      clearSince = clearSince or os.clock()
      -- (a burst is over in a moment: back a quarter second after the last one has gone)
      if os.clock() - clearSince >= 0.25 then
        dodging, DH.dodging = false, false
        DH.hiding = false
        api.release()
      end
    end
  end, "dahood.dodge")

  -- ---------------------------------------------------------------- no recoil, a longer zoom
  local lastView
  RS:BindToRenderStep("BasedRecoil", Enum.RenderPriority.Last.Value, function()
    local view = workspace.CurrentCamera
    if view then lastView = view.CFrame end
  end)
  B.onUnload:connect(function() pcall(function() RS:UnbindFromRenderStep("BasedRecoil") end) end)
  local remote = api.mainEvent()
  if remote then
    B.connect(remote.OnClientEvent, function(kind)
      if kind ~= "ShootingRecoil" or not O.noRecoil then return end
      local before = lastView
      task.defer(function()
        local view = workspace.CurrentCamera
        if view and before then view.CFrame = CFrame.new(view.CFrame.Position) * before.Rotation end
      end)
    end, "dahood.norecoil")
  end
  local zoomWas
  local function zoom()
    if O.camZoom then
      zoomWas = zoomWas or LP.CameraMaxZoomDistance
      LP.CameraMaxZoomDistance = O.camZoomMax
    elseif zoomWas then
      LP.CameraMaxZoomDistance = zoomWas
      zoomWas = nil
    end
  end
  Config.on("dahood.camZoom", zoom, true)
  -- the void cannot kill here either: the universal one, standing aside while anything here moves the body
  local void = B.Void
  if void and void.start then
    void.aside = function() return api.moving() or DH.job ~= nil or DH.strafing == true end
    void.start()
  end
  Config.on("dahood.camZoomMax", zoom)
  B.onUnload:connect(function() if zoomWas then LP.CameraMaxZoomDistance = zoomWas end end)
end

local function page(hub)
  hub:page({ id = "combat", title = "Combat", icon = "swords", build = function(tab)
    local aim = tab:section({ title = "Aim", icon = "crosshair", desc = "Who it aims at: inside the ring, nearest the middle." })
    aim:toggle({ id = "dahood.aimbot", label = "Aimbot", desc = "Turns your camera onto them. Bind it as hold.", default = false })
    aim:slider({ id = "dahood.aimSmooth", label = "Smooth", desc = "0: snaps on.", min = 0, max = 100, step = 1, default = 35 })
    aim:toggle({ id = "dahood.silent", label = "Silent aim", desc = "Your shots go to them wherever you point.", default = false })
    aim:slider({ id = "dahood.silentChance", label = "Hit chance", min = 1, max = 100, step = 1, default = 100, suffix = "%" })
    aim:segmented({ id = "dahood.aimPart", label = "Aim at", options = { { "torso", "Torso" }, { "head", "Head" }, { "root", "Root" } }, default = "torso", width = 210 })
    aim:toggle({ id = "dahood.aimPredict", label = "Lead", desc = "Aims where they are going.", default = true })
    aim:toggle({ id = "dahood.aimVisible", label = "Visible only", default = true })
    aim:toggle({ id = "dahood.aimKnocked", label = "Skip knocked", default = true })
    aim:toggle({ id = "dahood.aimFriends", label = "Skip friends", default = true })
    aim:toggle({ id = "dahood.targetMark", label = "Show target", desc = "Lights them and dots the aim point.", default = true })

    local fov = tab:section({ title = "FOV", icon = "circle-dot" })
    fov:toggle({ id = "dahood.fovShow", label = "Show ring", default = true })
    fov:slider({ id = "dahood.aimFov", label = "Size", min = 20, max = 900, step = 5, default = 180, suffix = " px" })
    fov:segmented({ id = "dahood.fovFollow", label = "Centre", options = { { "mouse", "Mouse" }, { "centre", "Screen" } }, default = "mouse", width = 170 })
    fov:color({ id = "dahood.fovColor", label = "Colour", default = Color3.fromRGB(255, 255, 255) })
    fov:slider({ id = "dahood.fovFill", label = "See-through", min = 50, max = 100, step = 1, default = 96, suffix = "%" })

    local guns = tab:section({ title = "Guns", icon = "zap" })
    guns:toggle({ id = "dahood.bulletTp", label = "Bullet TP", desc = "Out of reach: you hop over, shoot, hop back.", default = false })
    guns:toggle({ id = "dahood.bulletKill", label = "Stomp after", desc = "Bullet TP stomps them too.", default = false })
    guns:toggle({ id = "dahood.rapid", label = "Rapid fire", desc = "Hold to fire as fast as the gun allows.", default = false })
    guns:toggle({ id = "dahood.aura", label = "Kill aura", desc = "Shoots anyone near with the gun in your hand.", default = false })
    guns:slider({ id = "dahood.auraRange", label = "Aura range", min = 5, max = 250, step = 5, default = 60, suffix = " st" })
    guns:toggle({ id = "dahood.noRecoil", label = "No recoil", default = false })
    guns:toggle({ id = "dahood.noSpread", label = "No spread", desc = "Every shotgun pellet goes where you aim.", default = false, children = function(sub)
      sub:slider({ id = "dahood.noSpreadAmount", label = "Spread cut", min = 0, max = 100, step = 5, default = 100, suffix = "%" })
    end })

    local move = tab:section({ title = "Movement", icon = "move" })
    move:toggle({ id = "dahood.strafe", label = "Target strafe", desc = "Circles your target. Bind it as hold.", default = false })
    move:slider({ id = "dahood.strafeRadius", label = "Distance", min = 3, max = 60, step = 1, default = 12, suffix = " st" })
    move:slider({ id = "dahood.strafeHeight", label = "Height", min = -10, max = 40, step = 1, default = 4, suffix = " st" })
    move:slider({ id = "dahood.strafeSpeed", label = "Speed", min = 1, max = 40, step = 1, default = 6 })
    move:toggle({ id = "dahood.antiSlow", label = "Anti slow", desc = "Blocking, reloading or hurt: full speed anyway.", default = false })
    move:toggle({ id = "dahood.noJumpCd", label = "No jump cooldown", desc = "Jump as often as you like. Not flying.", default = false })
    move:toggle({ id = "dahood.dodge", label = "Dodge", desc = "A rocket or grenade near: into the void until it bursts.", default = false })
    move:slider({ id = "dahood.dodgeRange", label = "Dodge within", min = 8, max = 80, step = 1, default = 28, suffix = " st" })

    local look = tab:section({ title = "Cursor", icon = "mouse-pointer-2" })
    look:toggle({ id = "dahood.cursor", label = "Cursor", desc = "Replaces your mouse with a moving crosshair.", default = false })
    look:slider({ id = "dahood.cursorSize", label = "Size", min = 8, max = 60, step = 1, default = 18, suffix = " px" })
    look:slider({ id = "dahood.cursorSpin", label = "Spin", min = 0, max = 720, step = 10, default = 90, suffix = "°/s" })
    look:toggle({ id = "dahood.cursorPulse", label = "Breathe", default = true })
    look:color({ id = "dahood.cursorColor", label = "Colour", default = Color3.fromRGB(255, 255, 255) })
    look:color({ id = "dahood.cursorColor2", label = "Second colour", default = Color3.fromRGB(120, 170, 255) })
    look:toggle({ id = "dahood.camZoom", label = "Zoom out", default = false })
    look:slider({ id = "dahood.camZoomMax", label = "Max zoom", min = 30, max = 2000, step = 10, default = 400, suffix = " st" })
  end })
end

local function player(tab)
  local void = tab:section({ title = "Void", icon = "shield" })
  void:toggle({ id = "move.noVoid", label = "Anti void", desc = "Falling off the map never kills you.", default = true, bindable = false })
  void:toggle({ id = "move.voidRescue", label = "Catch falls", desc = "A long fall puts you back where you stood.", default = true, bindable = false })
end

DH.parts[#DH.parts + 1] = { id = "combat", start = start, page = page, player = player }
end
do -- dahood_esp.lua
-- ============================================================================
--  Da Hood     what ESP can read here, and marks on the map
--
--  Everything below is replicated to every client by the game itself (read on
--  2026-10-12, version 3267, one account looking at the other):
--    BodyEffects.Armor (130 with High-Medium Armor on) and FireArmor, the flags
--    K.O / Dead / Reload / Attacking / Grabbed / Cuff, a "Block" child while
--    blocking, a GRABBING_CONSTRAINT on a body that is being carried, the Ammo
--    and MaxAmmo of the tool in a hand, DataFolder.Currency and
--    leaderstats.Wanted.
--  And on the map: the cashiers (whole or broken, and since when) and cash
--  lying on the ground with what it is worth.
-- ============================================================================
local B = B or ...
local S, util, UI, Config = B.S, B.util, B.UI, B.Config
local DH = B.DaHood
local Esp = B.Esp

local ARMOR_FULL = 130       -- High-Medium Armor
local MARKS = 60             -- cashiers and drops marked at once, at the most (the nearest)
local AIM_NEAR = 6           -- studs from this body that someone's mouse point has to be, for them to be aiming at it

local function money(amount)
  if amount >= 999500 then return string.format("$%.1fM", amount / 1e6) end
  if amount >= 9950 then return string.format("$%.0fk", amount / 1000) end
  return "$" .. util.comma(amount)
end

local function start()
  local api = DH.api
  local LP = B.LP
  local O
  local map = {}
  for id, default in pairs({ espCashiers = false, espDrops = false, espWorldRange = 600, espCashierColor = Color3.fromRGB(126, 231, 135), espDropColor = Color3.fromRGB(255, 209, 102) }) do
    Config.define("dahood." .. id, default)
    map[id] = "dahood." .. id
  end
  O = Config.mirror(map)
  -- Once: the armor bar, the ammo and the flags join whatever was already drawn here, so they are
  -- seen without being looked for. After that the list is the player's own again.
  Config.define("dahood.espAdded", false)
  if not Config.get("dahood.espAdded") and type(Config.get("esp.elements")) == "table" then
    local list = table.clone(Config.get("esp.elements"))
    for _, name in ipairs({ "armor", "ammo", "flags" }) do
      if not table.find(list, name) then list[#list + 1] = name end
    end
    Config.set("esp.elements", list)
    Config.set("dahood.espAdded", true)
  end

  -- ---------------------------------------------------------------- what ESP reads of a player
  local extras = Esp.extras
  function extras.armor(entry)
    local character = entry.character
    if not character then return nil end
    local effects = api.effectsOf(character)
    local fire = effects and effects:FindFirstChild("FireArmor")
    local value = api.armorOf(character) + (fire and tonumber(fire.Value) or 0)
    return math.clamp(value / ARMOR_FULL, 0, 1), value
  end
  function extras.ammo(entry)
    local character = entry.character
    local tool = character and character:FindFirstChildOfClass("Tool")
    local ammo = tool and tool:FindFirstChild("Ammo")
    if not ammo then return nil end
    local max = tool:FindFirstChild("MaxAmmo")
    return tostring(ammo.Value) .. "/" .. tostring(max and max.Value or "?")
  end
  function extras.money(entry)
    local player = entry.player
    if not player then return nil end
    local data = player:FindFirstChild("DataFolder")
    local cash = data and data:FindFirstChild("Currency")
    local stats = player:FindFirstChild("leaderstats")
    local wanted = stats and stats:FindFirstChild("Wanted")
    local text = cash and money(tonumber(cash.Value) or 0) or nil
    local level = wanted and tonumber(wanted.Value) or 0
    if level > 0 then text = (text and (text .. "  ·  ") or "") .. "wanted " .. util.comma(level) end
    return text
  end
  function extras.flags(entry)
    local character = entry.character
    if not character then return nil end
    local effects = api.effectsOf(character)
    local out = {}
    -- Their mouse is on this body, with a gun out. (BodyEffects.MousePos is where each player's
    -- mouse points, sent to every client: read on 2026-10-14.)
    local mouse = effects and effects:FindFirstChild("MousePos")
    local tool = character:FindFirstChildOfClass("Tool")
    local mine = not api.moving() and B.root()
    if mine and mouse and tool and tool:FindFirstChild("Ammo") and typeof(mouse.Value) == "Vector3" and (mouse.Value - mine.Position).Magnitude <= AIM_NEAR then out[#out + 1] = "AIMING AT YOU" end
    if api.flagOf(effects, "K.O") then out[#out + 1] = "KNOCKED" end
    if character:FindFirstChild("GRABBING_CONSTRAINT") then out[#out + 1] = "CARRIED" end
    if character:FindFirstChildOfClass("ForceField") then out[#out + 1] = "SHIELD" end
    if effects then
      local grabbed = effects:FindFirstChild("Grabbed")
      if grabbed and grabbed.Value ~= nil then out[#out + 1] = "CARRYING" end
      if effects:FindFirstChild("Block") then out[#out + 1] = "BLOCKING" end
      if api.flagOf(effects, "Reload") then out[#out + 1] = "RELOADING" end
      if api.flagOf(effects, "Attacking") then out[#out + 1] = "SWINGING" end
      if api.flagOf(effects, "Cuff") then out[#out + 1] = "CUFFED" end
    end
    if entry.player and DH.isMarked(entry.player) then out[#out + 1] = "MARKED" end
    if #out == 0 then return nil end
    return table.concat(out, "\n", 1, math.min(#out, 4))
  end
  extras.sample = { armorMax = ARMOR_FULL, ammo = "2/2", money = "$12.4k  ·  wanted 585", flags = "RELOADING\nMARKED", tool = "[Double-Barrel SG]", team = false }

  -- ---------------------------------------------------------------- marks on the map
  local gui = B.screen(7990)
  local layer = UI.frame(gui, { Name = "World", Size = UDim2.fromScale(1, 1) })
  local pool, used = {}, 0
  local function label()
    used += 1
    local item = pool[used]
    if not item then
      item = UI.new("TextLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(180, 14), FontFace = B.F.mono500, TextSize = 11,
        TextStrokeColor3 = Color3.new(0, 0, 0), TextStrokeTransparency = 0.45, Text = "", Visible = false, Parent = layer })
      pool[used] = item
    end
    return item
  end
  local found = {}
  local function nearer(a, b) return a.away < b.away end
  local function step()
    used = 0
    local camera = workspace.CurrentCamera
    if camera and (O.espCashiers or O.espDrops) then
      local from = camera.CFrame.Position
      local now = os.clock()
      table.clear(found)
      if O.espCashiers and DH.farm and DH.farm.cashiers then
        for _, cashier in ipairs(DH.farm.cashiers()) do
          local away = (cashier.head.Position - from).Magnitude
          if away <= O.espWorldRange then found[#found + 1] = { at = cashier.head.Position, away = away, cashier = cashier } end
        end
      end
      if O.espDrops and DH.farm and DH.farm.drops then
        for _, drop in ipairs(DH.farm.drops()) do
          local away = (drop.Position - from).Magnitude
          if away <= O.espWorldRange then found[#found + 1] = { at = drop.Position, away = away, drop = drop } end
        end
      end
      if #found > MARKS then table.sort(found, nearer) end
      for index = 1, math.min(#found, MARKS) do
        local thing = found[index]
        local point = camera:WorldToViewportPoint(thing.at)
        if point.Z > 0 then
          local item = label()
          local text, color, alpha
          if thing.cashier then
            if thing.cashier.whole then
              text, color, alpha = string.format("ATM  %s st", util.studs(thing.away)), O.espCashierColor, 0.05
            else
              local left = DH.farm.left and DH.farm.left(thing.cashier.model, now)
              text, color, alpha = left and string.format("ATM  back in %d s", math.ceil(left)) or "ATM  broken", O.espCashierColor, 0.55
            end
          else
            local tag = thing.drop:FindFirstChildWhichIsA("TextLabel", true)
            text, color, alpha = string.format("%s  %s st", tag and tag.Text or "cash", util.studs(thing.away)), O.espDropColor, 0.05
          end
          if item.Text ~= text then item.Text = text end
          item.TextColor3 = color
          item.TextTransparency = alpha
          item.Position = UDim2.fromOffset(point.X, point.Y)
          if not item.Visible then item.Visible = true end
        end
      end
    end
    for index = used + 1, #pool do
      if pool[index].Visible then pool[index].Visible = false end
    end
  end
  B.connect(S.RunService.RenderStepped, step, "dahood.world")
  local _ = LP
end

-- its own section on the Visuals tab
Esp.sections[#Esp.sections + 1] = function(page)
  if not (B.Registry and B.Registry.active and B.Registry.active.id == "dahood") then return end
  local world = page:section({ title = "Da Hood ESP", icon = "map-pin", column = 2, weight = 4, desc = "Marks on the map. Armor, ammo, cash and flags are under Elements." })
  world:toggle({ id = "dahood.espCashiers", label = "Cashiers", desc = "Every ATM: whole, or how long until it is.", default = false, children = function(sub)
    sub:color({ id = "dahood.espCashierColor", label = "Colour", default = Color3.fromRGB(126, 231, 135) })
  end })
  world:toggle({ id = "dahood.espDrops", label = "Drops", desc = "Each drop and what it is worth.", default = false, children = function(sub)
    sub:color({ id = "dahood.espDropColor", label = "Colour", default = Color3.fromRGB(255, 209, 102) })
  end })
  world:slider({ id = "dahood.espWorldRange", label = "Within", min = 50, max = 3000, step = 50, default = 600, curve = 2, suffix = " st" })
end

DH.parts[#DH.parts + 1] = { id = "esp", start = start }
end
do -- dahood_fly.lua
-- ============================================================================
--  Da Hood     flight: the universal flight's clips, booms, trails and sounds,
--              carried the way this game takes it
--
--  The universal flight (src/26_flight.lua) carries the body with a LinearVelocity and
--  an AlignOrientation and parks the humanoid in a state of its own. Here it does none of
--  that (Flight.body = "frame"): the body is put where it should be every frame, the way
--  the ragebot has carried it in this game every day, with its velocity held at zero. Its
--  path is looked along first, so no speed carries it through a wall or the floor; it is
--  never lower than 60 studs over the height at which the game takes a body to have fallen
--  out of the world; walk speed and jump power are not touched. The same fourteen clips,
--  the same booms at every Mach tier, the launch, the trails, the wind and the timed
--  landing. It stands aside while the ragebot, the void or the cash round has the body.
-- ============================================================================
local B = B or ...
local Config, Motion, util = B.Config, B.Motion, B.util
local DH = B.DaHood

local function start()
  local Flight = B.Flight
  if not Flight then return end
  Flight.body = "frame"
  Flight.flag = "dahood.fly"
  Flight.blocked = function() return DH.on or DH.hiding or DH.farming == true or DH.errand == true or DH.strafing == true end
  Flight.start()
end

local function studs(v) return util.comma(math.floor(v + 0.5)) .. " st/s" end

local function player(page)
  local Flight = B.Flight
  if not (Flight and Flight.started) then return end
  local fly = page:section({ title = "Flight", icon = "plane", desc = "Fly with the universal flight's moves, built for Da Hood." })
  local live = fly:note({ icon = "gauge", text = "" })
  Motion.every(function()
    if not (live.frame and live.frame.Parent) then return end
    if not (B.Window.anyOpen and B.Window.anyOpen()) then return end
    local label, speed, mach = Flight.status()
    local text = label
    if Flight.state == "flying" then text = string.format("%s  ·  %s%s", label, studs(speed or 0), (mach or 0) >= 1 and string.format("  ·  Mach %.1f", mach) or "") end
    if (DH.on or DH.hiding or DH.farming == true) and Config.get("dahood.fly") then text = "Waiting: the ragebot has your body" end
    live.set(text)
  end, 6, "dahood.fly.live")
  fly:toggle({ id = "dahood.fly", label = "Fly", desc = "Hold Space on the ground to charge, let go to launch." })
  fly:slider({ id = "move.flySpeed", label = "Cruise speed", min = 10, max = 5000, step = 5, curve = 3.5, valueWidth = 88, format = studs })
  fly:slider({ id = "fly.top", label = "Top speed", desc = "What a held boost builds up to.", min = 100, max = 100000, step = 25, curve = 4, valueWidth = 96, format = studs })
  fly:multi({ id = "fly.idles", label = "Idles", desc = "Pick one, or several to take turns.", empty = "Float", menuWidth = 210, options = {
    { "a", "Float", icon = "feather" }, { "b", "Menace", icon = "swords" }, { "c", "Arms crossed", icon = "shield" }, { "d", "On watch", icon = "binoculars" } } })
  fly:toggle({ id = "fly.autoLand", label = "Auto land", desc = "Fly down at the ground to land, feet first.", bindable = false })
  fly:note({ icon = "info", text = "WASD steers, Space climbs, Left Ctrl comes down, Left Shift boosts. Nothing is added to your body: walls and the floor stop you at any speed." })

  local boom = page:section({ title = "Launch", icon = "rocket" })
  boom:slider({ id = "fly.chargeTime", label = "Charge time", desc = "How long Space is held for the strongest launch.", min = 0.2, max = 10, step = 0.1, curve = 2, suffix = " s" })
  boom:slider({ id = "fly.launch", label = "Launch", min = 100, max = 20000, step = 10, curve = 3.5, valueWidth = 88, format = studs })
  boom:slider({ id = "fly.rampTime", label = "Ramp time", min = 0.5, max = 60, step = 0.25, curve = 2, suffix = " s" })
  boom:slider({ id = "fly.sonic", label = "Sonic", desc = "Mach 1. Every doubling past it booms again, bigger.", min = 150, max = 100000, step = 25, curve = 4,
    valueWidth = 96, format = studs })

  local look = page:section({ title = "Effects", icon = "sparkles" })
  look:multi({ id = "fly.effects", label = "Effects", empty = "None", menuWidth = 244, options = {
    { "sonic", "Sonic booms", icon = "zap" }, { "lines", "Mach 2+ screen effects", icon = "scan-line" }, { "takeoff", "Launch burst", icon = "rocket" },
    { "boost", "Charge and boost rings", icon = "circle-dot" }, { "trails", "Limb trails", icon = "spline" }, { "streaks", "Wind streaks", icon = "wind" },
    { "haze", "Pressure wave", icon = "droplets" }, { "crater", "Landing crater", icon = "mountain" }, { "shake", "Camera shake and bank", icon = "vibrate" },
    { "fov", "Speed field of view", icon = "aperture" } } })
  look:color({ id = "fly.trailColor", label = "Trail colour" })
  look:toggle({ id = "fly.sound", label = "Flight sounds", bindable = false, children = function(sub)
    sub:slider({ id = "fly.volume", label = "Volume", min = 0, max = 150, step = 5, suffix = "%" })
  end })
  look:toggle({ id = "fly.animations", label = "Flight animations", desc = "R15 only. Off, or on R6, the body simply leads head first.", bindable = false })
  look:keybind({ id = "fly.key.boost", label = "Boost key", default = "LeftShift" })
  look:keybind({ id = "fly.key.down", label = "Descend key", default = "LeftControl" })
end

DH.parts[#DH.parts + 1] = { id = "fly", start = start, player = player }
end
do -- dahood_fx.lua
-- ============================================================================
--  Da Hood     what a hit looks and sounds like
--
--  The server tells this client of every hit it counted ("HitMarker", and
--  whether it was the head), whoever fired it: the ragebot or the player. On
--  each one: a sound from the pack, a mark where the body is (or mid screen),
--  and the damage as a figure, read off the health and armor the body lost.
--  A knock gets a sound and a mark of its own. All of it is this client's own:
--  nobody else hears or sees any of it.
--
--  The sounds are made by based/tools/hitsounds.py from sines, sweeps and
--  noise: nobody's recording.
-- ============================================================================
local B = B or ...
local S, util, Motion, UI, Config, Window, Assets = B.S, B.util, B.Motion, B.UI, B.Config, B.Window, B.Assets
local DH = B.DaHood

local HIT_SOUNDS = { { "off", "None" }, { "tick", "Tick" }, { "pop", "Pop" }, { "blip", "Blip" }, { "clack", "Clack" }, { "snap", "Snap" }, { "chirp", "Chirp" },
  { "thud", "Thud" }, { "punch", "Punch" }, { "bell", "Bell" }, { "ding", "Ding" }, { "glass", "Glass" }, { "coin", "Coin" }, { "zap", "Zap" } }
local KNOCK_SOUNDS = { { "off", "None" }, { "kill_chime", "Chime" }, { "kill_bass", "Bass drop" }, { "kill_coins", "Coins" }, { "kill_gong", "Gong" }, { "kill_sweep", "Sweep" },
  { "bell", "Bell" }, { "glass", "Glass" }, { "punch", "Punch" } }
local STYLES = { { "cross", "Cross" }, { "plus", "Plus" }, { "ring", "Ring" }, { "burst", "Burst" }, { "square", "Square" } }
local VOICES = 3             -- copies of a sound: quick hits overlap instead of cutting each other off
local STREAK = 1.2           -- s between hits that still count as one run: the pitch climbs along it
local SEEN = 0.4             -- s either side of the server's word in which a body's loss is taken to be that hit
local MARKS = 28             -- marks and figures on screen at once, at the most

local fx = { hits = 0, knocks = 0, HIT_SOUNDS = HIT_SOUNDS, KNOCK_SOUNDS = KNOCK_SOUNDS, STYLES = STYLES }
DH.fx = fx

local function start()
  local api = DH.api
  local LP = B.LP
  local O
  -- The player's own sounds: any .mp3, .ogg or .wav put in BasedHub/hitsounds is offered beside
  -- the pack, under its file name. (They stay on this machine: nothing here sends them anywhere.)
  fx.own = 0
  local has = {}
  for _, file in ipairs(B.fs.list(B.fs.path("hitsounds"))) do
    local base, kind = string.match(file, "([^/]+)%.(%w+)$")
    kind = kind and string.lower(kind)
    if base and (kind == "mp3" or kind == "ogg" or kind == "wav") then
      local label = string.gsub(string.gsub(base, "^Nebula_", ""), "_", " ")
      local key = "file:" .. base .. "." .. kind
      HIT_SOUNDS[#HIT_SOUNDS + 1] = { key, label }
      KNOCK_SOUNDS[#KNOCK_SOUNDS + 1] = { key, label }
      has[key] = true
      fx.own += 1
    end
  end
  local map = {}
  for id, default in pairs({ hitSound = "tick", headSound = has["file:Nebula_RustHeadshot.mp3"] and "file:Nebula_RustHeadshot.mp3" or "glass", knockSound = "kill_chime",
    hitVolume = 60, hitPitch = true, marker = true, markerStyle = "cross",
    markerSize = 16, markerTime = 0.4, markerWorld = true, markerColor = Color3.fromRGB(255, 255, 255), markerHead = Color3.fromRGB(255, 209, 102),
    markerKnock = Color3.fromRGB(255, 84, 84), damage = true, card = true, shotSound = "off", shotVolume = 50, muteGuns = "auto", muteAll = false, muteHit = true,
    hitGhost = false, hitGhostColor = Color3.fromRGB(255, 80, 120), hitGhostLife = 1.2, ring = false, ringColor = Color3.fromRGB(255, 70, 110) }) do
    Config.define("dahood." .. id, default)
    map[id] = "dahood." .. id
  end
  O = Config.mirror(map)
  fx.options = O
  -- (a sound that was chosen and is not there any more: its file was taken away)
  for _, id in ipairs({ "hitSound", "headSound", "knockSound", "shotSound" }) do
    local chosen = O[id]
    if type(chosen) == "string" and string.sub(chosen, 1, 5) == "file:" and not has[chosen] then Config.set("dahood." .. id, id == "shotSound" and "off" or "tick", true) end
  end

  -- ---------------------------------------------------------------- sound
  local host
  local voices = {}
  local function play(name, volume, speed)
    if not name or name == "off" or volume <= 0 then return false end
    local id
    if string.sub(name, 1, 5) == "file:" then id = Assets.id("hitsounds/" .. string.sub(name, 6)) else id = Assets.sound("hit_" .. name) end
    if not id then return false end
    if not (host and host.Parent) then
      host = Instance.new("Folder")
      host.Name = util.randomName()
      host.Parent = S.SoundService
      B.own(host)
      table.clear(voices)
    end
    local set = voices[name]
    if not set then set = { at = 0 }; voices[name] = set end
    set.at = set.at % VOICES + 1
    local sound = set[set.at]
    if not sound then
      sound = Instance.new("Sound")
      sound.SoundId = id
      sound.Parent = host
      set[set.at] = sound
    end
    sound.Volume = volume
    sound.PlaybackSpeed = speed or 1
    sound:Play()
    return true
  end
  fx.play = function(name) return play(name, O.hitVolume / 100, 1) end

  -- ---------------------------------------------------------------- marks
  local layer = UI.frame(api.gui, { Name = "Hits", Size = UDim2.fromScale(1, 1) })
  local live = {}              -- marks and figures being drawn: { frame, world, dx, dy, rise }
  local function bar(parent, color, angle)
    local frame = Instance.new("Frame")
    frame.BorderSizePixel = 0
    frame.AnchorPoint = Vector2.new(0.5, 0.5)
    frame.BackgroundColor3 = color
    frame.Rotation = angle
    local edge = Instance.new("UIStroke")
    edge.Color = Color3.new(0, 0, 0)
    edge.Transparency = 0.55
    edge.Thickness = 1
    edge.Parent = frame
    frame.Parent = parent
    return frame, edge
  end
  -- One mark: its pieces spread and fade over `life`. `world` keeps it on a place in the game
  -- as the view moves; without one it sits where it was put on screen.
  local function mark(style, color, size, life, x, y, world)
    while #live >= MARKS do
      local old = table.remove(live, 1)
      old.dead = true
      old.frame:Destroy()
    end
    local holder = UI.frame(layer, { Name = "Mark", Size = UDim2.fromOffset(0, 0), Position = UDim2.fromOffset(x, y) })
    local entry = { frame = holder, world = world }
    live[#live + 1] = entry
    local pieces = {}
    local ring, ringEdge
    if style == "ring" then
      ring = Instance.new("Frame")
      ring.BackgroundTransparency = 1
      ring.AnchorPoint = Vector2.new(0.5, 0.5)
      ring.Position = UDim2.fromOffset(0, 0)
      UI.corner(ring, true)
      ringEdge = Instance.new("UIStroke")
      ringEdge.Color = color
      ringEdge.Thickness = math.max(1.5, size * 0.13)
      ringEdge.Parent = ring
      ring.Parent = holder
    else
      local count = style == "burst" and 8 or 4
      local turn = (style == "cross" or style == "square") and 45 or (style == "burst" and 22.5 or 0)
      for index = 1, count do
        local angle = turn + (index - 1) * (360 / count)
        local piece, edge = bar(holder, color, style == "square" and angle + 90 or angle)
        pieces[index] = { piece, edge, math.rad(angle) }
      end
    end
    local thick = math.max(2, math.floor(size * 0.16 + 0.5))
    Motion.tween(math.max(life, 0.08), Motion.ease.outCubic, function(p)
      if entry.dead then return end
      local fade = p * p
      if ring then
        local across = size * (0.7 + 1.5 * p)
        ring.Size = UDim2.fromOffset(across, across)
        ringEdge.Transparency = fade
      else
        local out = size * (style == "burst" and (0.5 + 1.1 * p) or (0.42 + 0.5 * p))
        local long = size * (style == "burst" and 0.42 or (style == "square" and 0.9 or 0.62)) * (1 - 0.35 * p)
        for _, item in ipairs(pieces) do
          local piece, edge, angle = item[1], item[2], item[3]
          piece.Size = UDim2.fromOffset(long, thick)
          piece.Position = UDim2.fromOffset(math.cos(angle) * out, math.sin(angle) * out)
          piece.BackgroundTransparency = fade
          edge.Transparency = 0.55 + 0.45 * fade
        end
      end
    end, function()
      entry.dead = true
      local at = table.find(live, entry)
      if at then table.remove(live, at) end
      holder:Destroy()
    end)
    return entry
  end
  -- a figure that rises from where it was put and fades
  local function figure(text, color, x, y, world, size)
    while #live >= MARKS do
      local old = table.remove(live, 1)
      old.dead = true
      old.frame:Destroy()
    end
    local label = UI.new("TextLabel", { Name = "Figure", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(160, 22),
      Position = UDim2.fromOffset(x, y), FontFace = B.F.text700, TextSize = size or 15, Text = text, TextColor3 = color, TextStrokeColor3 = Color3.new(0, 0, 0),
      TextStrokeTransparency = 0.4, Parent = layer })
    local entry = { frame = label, world = world, rise = 0, side = (math.random() * 2 - 1) * 14 }
    live[#live + 1] = entry
    Motion.tween(0.85, Motion.ease.outCubic, function(p)
      if entry.dead then return end
      entry.rise = 34 * p
      label.TextTransparency = p * p
      label.TextStrokeTransparency = 0.4 + 0.6 * p * p
    end, function()
      entry.dead = true
      local at = table.find(live, entry)
      if at then table.remove(live, at) end
      label:Destroy()
    end)
    return entry
  end
  -- marks that belong to a place in the game follow it as the view moves
  B.connect(S.RunService.RenderStepped, function()
    if #live == 0 then return end
    local camera = workspace.CurrentCamera
    if not camera then return end
    for _, entry in ipairs(live) do
      if entry.world and not entry.dead then
        local point = camera:WorldToViewportPoint(entry.world)
        local shown = point.Z > 0
        if entry.frame.Visible ~= shown then entry.frame.Visible = shown end
        if shown then entry.frame.Position = UDim2.fromOffset(point.X + (entry.side or 0), point.Y - (entry.rise or 0)) end
      elseif entry.rise and not entry.dead then
        entry.frame.Position = UDim2.fromOffset(entry.x + (entry.side or 0), entry.y - entry.rise)
      end
    end
  end, "dahood.marks")

  -- ---------------------------------------------------------------- whom, and how much
  -- What every body near has just lost: health and armor together, by the frame. The server's
  -- word that a hit counted comes within a few frames of the loss being seen, before or after.
  local totals = {}                                    -- per character: { total, losses = { { at, amount } }, knocked } (a body that is gone is taken out below)
  local function vitalsOf(character)
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if not humanoid then return nil end
    return humanoid.Health + api.armorOf(character)
  end
  -- The loss that goes with a hit told at `at`: the one nearest to it in time that no other hit has
  -- been given, inside SEEN before it and up to now. One hit, one loss: a gun that fires every
  -- 0.05 s has the next hit's loss on the body before this one's line is written.
  local function lossFor(record, at, upTo)
    local best, bestGap
    for _, loss in ipairs(record.losses) do
      if not loss[3] and loss[1] >= at - SEEN and loss[1] <= upTo then
        local gap = math.abs(loss[1] - at)
        if not bestGap or gap < bestGap then best, bestGap = loss, gap end
      end
    end
    return best, bestGap
  end
  local lastHit = { at = -math.huge, run = 0 }
  local recent = {}                                    -- per player: when a hit of ours was last put down to them
  local card = { player = nil, at = -math.huge }

  local function placeOf(player, head)
    local character = player and player.Parent and player.Character
    if not (character and character.Parent) then return nil end
    local part = head and character:FindFirstChild("Head") or api.torsoOf(character)
    return part and part.Position or nil
  end
  local function screenOf(world)
    local camera = workspace.CurrentCamera
    local view = B.viewport()
    if world and camera and O.markerWorld then
      local point = camera:WorldToViewportPoint(world)
      if point.Z > 0 and point.X > -40 and point.X < view.X + 40 and point.Y > -40 and point.Y < view.Y + 40 then return point.X, point.Y, world end
    end
    return view.X * 0.5, view.Y * 0.5, nil
  end

  -- the hit ghost: a see-through copy of the body as it stood when the hit landed, fading where it was
  -- (each part copied on its own, with nothing inside it: no welds, no scripts, nothing that moves)
  function fx.ghost(character)
    local folder = api.folder
    if not (character and character.Parent and folder and folder.Parent) then return end
    local pieces = {}
    for _, part in ipairs(character:GetChildren()) do
      if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" and part.Transparency < 1 then
        local ok, copy = pcall(function()
          local was = part.Archivable
          part.Archivable = true
          local made = part:Clone()
          part.Archivable = was
          return made
        end)
        if ok and copy then
          copy:ClearAllChildren()
          copy.Anchored, copy.CanCollide, copy.CanQuery, copy.CanTouch, copy.CastShadow, copy.Massless = true, false, false, false, false, true
          copy.Material = Enum.Material.ForceField
          copy.Color = O.hitGhostColor
          copy.Transparency = 0.15
          copy.CFrame = part.CFrame
          copy.Name = "HitGhost"
          if copy:IsA("MeshPart") then pcall(function() copy.TextureID = "" end) end
          copy.Parent = folder
          pieces[#pieces + 1] = copy
        end
      end
    end
    if #pieces == 0 then return end
    Motion.tween(math.max(O.hitGhostLife, 0.1), Motion.ease.linear, function(p)
      for _, piece in ipairs(pieces) do if piece.Parent then piece.Transparency = 0.15 + 0.85 * p end end
    end, function()
      for _, piece in ipairs(pieces) do piece:Destroy() end
    end)
  end
  -- the target ring: a ring at the feet of whom the ragebot (or the aim) is on, turning slowly
  local ring = Instance.new("CylinderHandleAdornment")
  ring.Name = "TargetRing"
  ring.Radius, ring.InnerRadius, ring.Height = 3.2, 2.7, 0.12
  ring.AlwaysOnTop, ring.ZIndex, ring.Transparency = false, 1, 0.15
  ring.Visible = false
  ring.Parent = api.folder
  B.own(ring)
  B.connect(S.RunService.RenderStepped, function()
    local whom = O.ring and ((DH.on and DH.target) or (DH.combat and DH.combat.target)) or nil
    local character = whom and typeof(whom) == "Instance" and whom:IsA("Player") and whom.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local show = root ~= nil and DH.stateOf(whom) ~= "dead"
    if ring.Visible ~= show then ring.Visible = show end
    if not show then return end
    if ring.Adornee ~= root then ring.Adornee = root end
    ring.Color3 = O.ringColor
    local turn = os.clock() * 1.6
    local pulse = 1 + 0.08 * math.sin(os.clock() * 5)
    ring.Radius, ring.InnerRadius = 3.2 * pulse, 2.7 * pulse
    ring.CFrame = CFrame.new(0, -2.95, 0) * CFrame.Angles(0, turn, 0) * CFrame.Angles(math.pi / 2, 0, 0)
  end, "dahood.ring")

  -- a hit the server counted: `known` is who the ragebot was shooting at, when it was the one shooting
  local function onHit(head, known)
    local now = os.clock()
    fx.hits += 1
    -- (a shell is five pellets and the server says so five times in one frame: that is one hit to hear and to see)
    if now - lastHit.at < 0.04 then return end
    lastHit.run = (now - lastHit.at <= STREAK) and math.min(lastHit.run + 1, 12) or 0
    lastHit.at = now
    local pitch = 1
    if O.hitPitch then pitch = 1 + lastHit.run * 0.035 end
    local name = head and O.headSound ~= "off" and O.headSound or O.hitSound
    play(name, O.hitVolume / 100, pitch)
    -- who it was: the ragebot's target, or whoever is seen to lose health about now (a few frames
    -- are given for that to show)
    task.delay(0.09, function()
      if not B.alive then return end
      local stamp = os.clock()
      local victim, amount = known, 0
      local mine
      if known and known.Character and totals[known.Character] then
        mine = lossFor(totals[known.Character], now, stamp)
      else
        -- (nobody was being shot at by the ragebot: whoever lost health nearest to that moment)
        local nearest
        for _, player in ipairs(S.Players:GetPlayers()) do
          local record = player ~= LP and player.Character and totals[player.Character]
          local loss, gap = nil, nil
          if record then loss, gap = lossFor(record, now, stamp) end
          if loss and (not nearest or gap < nearest) then victim, mine, nearest = player, loss, gap end
        end
      end
      if mine then
        mine[3] = true
        amount = mine[2]
      end
      if victim then
        recent[victim] = stamp
        card.player, card.at = victim, stamp
      end
      local world = placeOf(victim, head)
      local x, y, anchor = screenOf(world)
      if api.O.hudHits then
        local who = victim and victim.Name or "someone"
        local where = head and "Head" or "Body"
        api.feed(amount >= 0.5 and string.format("Hit %s for %d in the %s", who, math.floor(amount + 0.5), where) or string.format("Hit %s in the %s", who, where), "Hit")
      end
      if O.marker then mark(O.markerStyle, head and O.markerHead or O.markerColor, O.markerSize, O.markerTime, x, y, anchor) end
      if O.hitGhost and victim then fx.ghost(victim.Character) end
      if O.damage and amount >= 0.5 then
        local entry = figure(string.format("-%d", math.floor(amount + 0.5)), head and O.markerHead or O.markerColor, x, y - O.markerSize, anchor and (anchor + Vector3.new(0, 1.6, 0)) or nil)
        entry.x, entry.y = x, y - O.markerSize
      end
    end)
  end
  DH.onHit:connect(onHit)
  fx.onHit = onHit

  -- a knock: one of ours if a hit was put down to that body a moment before
  local function onKnock(player, character)
    local now = os.clock()
    local ours = (recent[player] and now - recent[player] < 1.2) or (DH.on and DH.target == player)
    if not ours then return end
    fx.knocks += 1
    play(O.knockSound, O.hitVolume / 100, 1)
    local torso = api.torsoOf(character)
    local x, y, anchor = screenOf(torso and torso.Position or nil)
    if O.marker then mark(O.markerStyle == "ring" and "burst" or "ring", O.markerKnock, O.markerSize * 1.5, O.markerTime * 1.6, x, y, anchor) end
  end
  B.connect(S.Players.PlayerRemoving, function(player) recent[player] = nil end, "dahood.vitals.left")
  B.connect(S.RunService.Heartbeat, function()
    local now = os.clock()
    for character in pairs(totals) do
      if not character.Parent then totals[character] = nil end
    end
    for _, player in ipairs(S.Players:GetPlayers()) do
      local character = player ~= LP and player.Character
      if character and character.Parent then
        local total = vitalsOf(character)
        if total then
          local record = totals[character]
          if not record then
            record = { total = total, losses = {}, knocked = false }
            totals[character] = record
          end
          if total < record.total - 0.4 then
            local losses = record.losses
            losses[#losses + 1] = { now, record.total - total }
            while #losses > 0 and now - losses[1][1] > 2 do table.remove(losses, 1) end
          end
          record.total = total
          local down = api.flagOf(api.effectsOf(character), "K.O")
          if down and not record.knocked then
            -- (the flag follows the last hit by a few frames: the hit's own bookkeeping goes first)
            task.delay(0.12, function() if B.alive then B.try("dahood.knock", onKnock, player, character) end end)
          end
          record.knocked = down
        end
      end
    end
  end, "dahood.vitals")

  -- ---------------------------------------------------------------- shots
  -- A sound on every shot. The ragebot's are told by the engine as the server takes them: when the
  -- first of a turn fired, and how many it holds behind it, each a cooldown later. A shot the
  -- player fires by hand is told by the gun's own sound being played (the game plays it for those).
  local function shot()
    if O.shotSound ~= "off" then play(O.shotSound, O.shotVolume / 100, 0.97 + math.random() * 0.06) end
    fx.shots = (fx.shots or 0) + 1
  end
  fx.shot = shot
  DH.onShot:connect(function(gun, shots, first)
    local kind = api.GUN[gun]
    local step = (kind and kind.cooldown or 0.1) + DH.rate.margin
    local now = os.clock()
    for index = 0, math.max(shots, 1) - 1 do
      local due = (first or now) + index * step - now
      if due <= 0.02 then shot() else task.delay(due, function() if B.alive then shot() end end) end
    end
  end)
  -- The game's own gun sounds: each gun's Handle has a ShootSound (and the game plays copies of it
  -- called MG and DefaultShoot) and a NoAmmo. Hushed here, on this client only, by setting their
  -- volume to nothing and putting it back after.
  local GUN_SOUNDS = { ShootSound = true, MG = true, DefaultShoot = true, NoAmmo = true }
  -- (what the game sets them to: a sound found at nothing with no record of what it was is given this back)
  local GAME_VOLUME = { ShootSound = 0.5, MG = 0.5, DefaultShoot = 0.5, NoAmmo = 0.4 }
  -- Kept for good, not in a table that forgets: seen live, the record of a hushed sound was
  -- collected while the sound lived on, and it stayed silent after the ragebot stopped.
  local hushed = {}                                      -- sound -> the volume it had
  local wired = {}                                       -- a gun's ShootSound -> its Played link
  local function mineOf(sound)
    local me, pack = B.character(), LP:FindFirstChildOfClass("Backpack")
    return (me ~= nil and sound:IsDescendantOf(me)) or (pack ~= nil and sound:IsDescendantOf(pack))
  end
  local function quiet() return O.muteGuns == "always" or (O.muteGuns == "auto" and (DH.on or DH.farming == true)) end
  local function hush(sound)
    if hushed[sound] == nil then hushed[sound] = sound.Volume > 0 and sound.Volume or (GAME_VOLUME[sound.Name] or 0.5) end
    if sound.Volume ~= 0 then sound.Volume = 0 end
  end
  local function unhush()
    for sound, volume in pairs(hushed) do
      if sound.Parent then sound.Volume = volume end
    end
    table.clear(hushed)
  end
  local function tend(sound)
    if not (sound:IsA("Sound") and GUN_SOUNDS[sound.Name]) then return end
    local mine = mineOf(sound)
    if sound.Name == "ShootSound" and mine and not wired[sound] then
      wired[sound] = sound.Played:Connect(B.safe("dahood.shot", function() if not DH.on then shot() end end))
    end
    if quiet() and (mine or O.muteAll) then hush(sound) end
  end
  local function sweep()
    local on = quiet()
    if not on then unhush() end
    -- (a sound that is gone, with its gun or its body: forgotten, and its link let go)
    for sound in pairs(hushed) do
      if not sound.Parent then hushed[sound] = nil end
    end
    for sound, link in pairs(wired) do
      if not sound.Parent then link:Disconnect(); wired[sound] = nil end
    end
    local roots = { B.character(), LP:FindFirstChildOfClass("Backpack") }
    if on and O.muteAll then
      for _, player in ipairs(S.Players:GetPlayers()) do
        if player ~= LP and player.Character then roots[#roots + 1] = player.Character end
      end
    end
    for _, root in pairs(roots) do
      for _, item in ipairs(root:GetDescendants()) do tend(item) end
    end
    -- the game's own hit sound, when one from here is played in its place
    local gui = LP:FindFirstChildOfClass("PlayerGui")
    local theirs = gui and gui:FindFirstChild("HitSound", true)
    if theirs and theirs:IsA("Sound") then
      if O.muteHit and O.hitSound ~= "off" then
        if fx.theirHit == nil then fx.theirHit = theirs.Volume end
        if theirs.Volume ~= 0 then theirs.Volume = 0 end
      elseif fx.theirHit ~= nil then
        theirs.Volume = fx.theirHit
        fx.theirHit = nil
      end
    end
  end
  fx.sweep = sweep
  Motion.every(sweep, 3, "dahood.hush")
  -- (and the moment it is switched, not a third of a second later)
  for _, id in ipairs({ "dahood.on", "dahood.cash", "dahood.muteGuns", "dahood.muteAll", "dahood.muteHit", "dahood.hitSound" }) do
    Config.on(id, function() task.defer(function() if B.alive then B.try("dahood.hush", sweep) end end) end)
  end
  -- (a copy the game makes for one shot is hushed the frame it appears)
  B.connect(workspace.DescendantAdded, function(item)
    if item:IsA("Sound") and GUN_SOUNDS[item.Name] then tend(item) end
  end, "dahood.hush.added")
  B.onUnload:connect(function()
    unhush()
    for _, link in pairs(wired) do link:Disconnect() end
    local gui = LP:FindFirstChildOfClass("PlayerGui")
    local theirs = gui and gui:FindFirstChild("HitSound", true)
    if theirs and fx.theirHit ~= nil then theirs.Volume = fx.theirHit end
  end)

  -- ---------------------------------------------------------------- the target card
  -- Who is being shot at (or was last hit): face, name, health and armor as bars, what they hold.
  local cardFrame = UI.frame(api.gui, { Name = "Target", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -118), Size = UDim2.fromOffset(250, 62),
    BackgroundColor3 = Color3.fromRGB(12, 12, 16), BackgroundTransparency = 0.28, Visible = false })
  UI.corner(cardFrame, 10)
  local rim = Instance.new("UIStroke")
  rim.Color = Color3.new(1, 1, 1)
  rim.Transparency = 0.86
  rim.Parent = cardFrame
  local face = UI.new("ImageLabel", { Name = "Face", Size = UDim2.fromOffset(42, 42), Position = UDim2.fromOffset(10, 10), BackgroundColor3 = Color3.new(1, 1, 1),
    BackgroundTransparency = 0.9, Parent = cardFrame })
  UI.corner(face, true)
  local nameLabel = UI.new("TextLabel", { Name = "Name", BackgroundTransparency = 1, Position = UDim2.fromOffset(62, 7), Size = UDim2.new(1, -150, 0, 16), FontFace = B.F.text600,
    TextSize = 13, TextColor3 = Color3.new(1, 1, 1), TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = "", Parent = cardFrame })
  local stateLabel = UI.new("TextLabel", { Name = "State", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 8), Size = UDim2.fromOffset(84, 14),
    FontFace = B.F.mono500, TextSize = 10, TextColor3 = Color3.fromRGB(255, 209, 102), TextXAlignment = Enum.TextXAlignment.Right, Text = "", Parent = cardFrame })
  local function meter(y, color)
    local back = UI.frame(cardFrame, { Position = UDim2.fromOffset(62, y), Size = UDim2.new(1, -72, 0, 6), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 0.88 })
    UI.corner(back, true)
    local fill = UI.frame(back, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = color, BackgroundTransparency = 0 })
    UI.corner(fill, true)
    return fill
  end
  local healthFill = meter(27, Color3.fromRGB(110, 231, 135))
  local armorFill = meter(37, Color3.fromRGB(88, 166, 255))
  local holdLabel = UI.new("TextLabel", { Name = "Holds", BackgroundTransparency = 1, Position = UDim2.fromOffset(62, 45), Size = UDim2.new(1, -72, 0, 13), FontFace = B.F.mono500,
    TextSize = 10, TextColor3 = Color3.new(1, 1, 1), TextTransparency = 0.25, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = "", Parent = cardFrame })
  local shownFor, shownHealth, shownArmor
  -- (nothing is written for a knocked one: its empty health bar says it. The owner asked for the word gone.)
  local WORDS = { up = "", down = "", shield = "SHIELD", dead = "DEAD", loading = "LOADING", none = "NO BODY", gone = "LEFT" }
  Motion.every(function(dt)
    local now = os.clock()
    local player = DH.on and (DH.target) or nil
    if not player and now - card.at < 4 then player = card.player end
    if not (O.card and player and player.Parent) then
      if cardFrame.Visible then cardFrame.Visible = false end
      shownFor = nil
      return
    end
    if not cardFrame.Visible then cardFrame.Visible = true end
    if shownFor ~= player then
      shownFor, shownHealth, shownArmor = player, nil, nil
      face.Image = "rbxthumb://type=AvatarHeadShot&id=" .. player.UserId .. "&w=150&h=150"
      nameLabel.Text = player.DisplayName
    end
    local state = DH.stateOf(player)
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local health = (humanoid and state ~= "dead") and math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1) or 0
    local armor = character and math.clamp(api.armorOf(character) / 130, 0, 1) or 0
    shownHealth = shownHealth and (shownHealth + (health - shownHealth) * math.min(1, dt * 12)) or health
    shownArmor = shownArmor and (shownArmor + (armor - shownArmor) * math.min(1, dt * 12)) or armor
    healthFill.Size = UDim2.fromScale(shownHealth, 1)
    armorFill.Size = UDim2.fromScale(shownArmor, 1)
    stateLabel.Text = WORDS[state] or ""
    local tool = character and character:FindFirstChildOfClass("Tool")
    local ammo, max = tool and tool:FindFirstChild("Ammo"), tool and tool:FindFirstChild("MaxAmmo")
    local words = tool and (tool.Name .. (ammo and (" " .. tostring(ammo.Value) .. "/" .. tostring(max and max.Value or "?")) or "")) or "nothing in hand"
    holdLabel.Text = string.format("%d hp +%d   %s", humanoid and math.floor(humanoid.Health + 0.5) or 0, character and math.floor(api.armorOf(character) + 0.5) or 0, words)
  end, 30, "dahood.card")
end

local function display(page)
  local DHfx = B.DaHood.fx
  local sound = page:section({ title = "Hit sounds", icon = "volume-2", desc = "Only you hear them. Your own files go in BasedHub/hitsounds." })
  sound:dropdown({ id = "dahood.hitSound", label = "Body hit", options = DHfx.HIT_SOUNDS, default = "tick" })
  sound:dropdown({ id = "dahood.headSound", label = "Head hit", desc = "None: the body sound.", options = DHfx.HIT_SOUNDS, default = "glass" })
  sound:dropdown({ id = "dahood.knockSound", label = "Knock", options = DHfx.KNOCK_SOUNDS, default = "kill_chime" })
  sound:slider({ id = "dahood.hitVolume", label = "Volume", min = 0, max = 100, step = 5, default = 60, suffix = "%" })
  sound:toggle({ id = "dahood.hitPitch", label = "Pitch up", desc = "Each hit in a run sounds a little higher.", default = true })
  sound:toggle({ id = "dahood.muteHit", label = "Mute hit", desc = "Hushes the game's own hit sound.", default = true })
  for _, id in ipairs({ "dahood.hitSound", "dahood.headSound", "dahood.knockSound", "dahood.shotSound" }) do
    -- picking one plays it
    Config.on(id, function(name) if Window.anyOpen() and DHfx.play then DHfx.play(name) end end)
  end

  local guns = page:section({ title = "Gun sounds", icon = "music", desc = "What a shot sounds like, to you." })
  guns:dropdown({ id = "dahood.shotSound", label = "Shot sound", desc = "Played as each shot is fired.", options = DHfx.HIT_SOUNDS, default = "off" })
  guns:slider({ id = "dahood.shotVolume", label = "Volume", min = 0, max = 100, step = 5, default = 50, suffix = "%" })
  guns:segmented({ id = "dahood.muteGuns", label = "Mute guns", desc = "Auto: while the ragebot or cash round runs.",
    options = { { "off", "Off" }, { "auto", "Auto" }, { "always", "Always" } }, default = "auto", width = 190 })
  guns:toggle({ id = "dahood.muteAll", label = "Mute all", default = false })

  local marks = page:section({ title = "Hitmarkers", icon = "target", desc = "Only you see them." })
  marks:toggle({ id = "dahood.marker", label = "Hitmarkers", default = true, children = function(sub)
    sub:dropdown({ id = "dahood.markerStyle", label = "Shape", options = DHfx.STYLES, default = "cross" })
    sub:toggle({ id = "dahood.markerWorld", label = "On the body", desc = "Off: in the middle of the screen.", default = true })
    sub:slider({ id = "dahood.markerSize", label = "Size", min = 8, max = 40, step = 1, default = 16, suffix = " px" })
    sub:slider({ id = "dahood.markerTime", label = "Stays for", min = 0.1, max = 1.5, step = 0.05, default = 0.4, suffix = " s" })
    sub:color({ id = "dahood.markerColor", label = "Body hit", default = Color3.fromRGB(255, 255, 255) })
    sub:color({ id = "dahood.markerHead", label = "Head hit", default = Color3.fromRGB(255, 209, 102) })
    sub:color({ id = "dahood.markerKnock", label = "Knock", default = Color3.fromRGB(255, 84, 84) })
  end })
  marks:toggle({ id = "dahood.damage", label = "Damage numbers", desc = "What each hit took, rising off the body.", default = true })
  marks:button({ id = "dahood.markerTry", label = "Test it", text = "Show", bindable = false, run = function()
    if DHfx.onHit then
      DHfx.onHit(false, nil)
      task.delay(0.35, function() if B.alive then DHfx.onHit(true, nil) end end)
    end
  end })
  marks:toggle({ id = "dahood.card", label = "Target card", desc = "Health, armor and gun of who you are hitting.", default = true })
  marks:toggle({ id = "dahood.hitGhost", label = "Hit ghost", desc = "A see-through copy of them where each hit landed.", default = false, children = function(sub)
    sub:color({ id = "dahood.hitGhostColor", label = "Colour", default = Color3.fromRGB(255, 80, 120) })
    sub:slider({ id = "dahood.hitGhostLife", label = "Stays for", min = 0.2, max = 4, step = 0.1, default = 1.2, suffix = " s" })
  end })
  marks:toggle({ id = "dahood.ring", label = "Target ring", desc = "A ring at the feet of whom you are on.", default = false, children = function(sub)
    sub:color({ id = "dahood.ringColor", label = "Colour", default = Color3.fromRGB(255, 70, 110) })
  end })
end

DH.parts[#DH.parts + 1] = { id = "fx", start = start, display = display }
end
do -- dahood_guard.lua
-- ============================================================================
--  Da Hood     the guard: auto block, and two things for when you are down
--
--  Measured on the live server (2026-10-12, version 3267, two accounts three
--  studs apart, one punching and one watching its own health):
--    * Fists go straight through armor. A light punch took 12.6 to 16.2 health
--      with 130 armor on (the armor was not touched); a punch held 1.7 s took
--      77.2. One heavy punch and two light ones is a knock.
--    * "Block", true: BodyEffects.Block is there 0.08 to 0.12 s later. Blocked,
--      a light punch took 2.5 to 3.2 and a heavy one 28. BodyEffects.Defense
--      (100) falls 5 to 8 a light punch and 24 a heavy one, and comes back about
--      a quarter of a point a second. A block 0.26 s old and one 1.97 s old took
--      the same: there is no parry in this game, only the block.
--    * The puncher's BodyEffects.Attacking goes true 0.05 to 0.06 s before a
--      light punch lands, and about 1.9 s before a heavy one. So a block raised
--      on seeing it stops the heavy punch and is too late for the light one
--      (three of three landed in full). To stop those the block has to be up
--      before the swing: whenever someone is close with no gun out.
--    * While it blocks the game's own client will not fire a gun, and walks at 5.
-- ============================================================================
local B = B or ...
local S, Config, Window = B.S, B.Config, B.Window
local DH = B.DaHood

local CLOSE = 9              -- studs: someone this near with fists out can land a punch before a block is up (a punch reaches 3.6)
local LOWER = 0.35           -- s the block stays up after the last sign of a punch
local AGAIN = 0.6            -- s before a block the server does not show is asked for again
local STOMP_EVERY = 0.6      -- a stomp that misses costs about 0.55 s before another counts
local STOMP_SIDE = 2         -- studs to the side, and
local STOMP_LOW, STOMP_HIGH = 1.5, 9.5   -- studs above the torso, that a stomp counted from (measured over a body lying still)

local guard = { up = false, blocks = 0, why = nil, resets = 0, stomps = 0 }
DH.guard = guard

local function start()
  local api = DH.api
  local LP = B.LP
  local UIS = S.UserInputService
  local O
  local map = {}
  for id, default in pairs({ guard = "off", guardRange = 12, guardGun = true, unknock = true, autoStomp = false, guardHide = true }) do
    Config.define("dahood." .. id, default)
    map[id] = "dahood." .. id
  end
  O = Config.mirror(map)
  guard.options = O

  local lastThreat, askedAt, lastStomp, resetAt = -math.huge, -math.huge, -math.huge, -math.huge
  local function friend(player)
    local roster = B.Roster
    local entry = roster and roster.byPlayer and roster.byPlayer[player]
    return entry ~= nil and roster.isFriend(entry)
  end
  -- who is about to hit, and how it shows: a swing under way, or fists out within reach
  local function threat(root)
    local nearest, kind, nearestAway
    for _, player in ipairs(S.Players:GetPlayers()) do
      if player ~= LP and not friend(player) and DH.stateOf(player) == "up" then
        local character = player.Character
        local theirs = character:FindFirstChild("HumanoidRootPart")
        local away = theirs and (theirs.Position - root.Position).Magnitude or math.huge
        if away <= O.guardRange then
          local found
          if api.flagOf(api.effectsOf(character), "Attacking") then
            found = "swing"
          elseif (O.guard == "close" or O.guard == "god") and away <= (O.guard == "god" and O.guardRange or math.min(O.guardRange, CLOSE)) then
            -- God: anyone near with no gun out, whichever way they face (a punch can come round in a frame)
            local tool = character:FindFirstChildOfClass("Tool")
            local unarmed = not (tool and tool:FindFirstChild("Ammo"))
            local toward = (root.Position - theirs.Position)
            local facing = toward.Magnitude < 0.5 or toward.Unit:Dot(theirs.CFrame.LookVector) > 0.25
            if unarmed and (facing or O.guard == "god") then found = "close" end
          end
          if found and (not nearestAway or away < nearestAway or (found == "swing" and kind ~= "swing")) then
            nearest, kind, nearestAway = player, found, away
          end
        end
      end
    end
    return nearest, kind
  end
  guard.threat = threat
  local function set(on, why)
    local remote = api.mainEvent()
    if not remote then return end
    if on == guard.up then
      -- up already: asked for again only when the server does not show it (the game's own key let it go)
      if not on or os.clock() - askedAt < AGAIN then return end
      local effects = api.effectsOf(B.character())
      if effects and effects:FindFirstChild("Block") then return end
    end
    if on and not guard.up then
      guard.blocks += 1
      guard.why = why
    end
    guard.up = on
    askedAt = os.clock()
    remote:FireServer("Block", on)
  end
  -- a gun in the hand and the trigger held: the block comes down, the game will not fire through it
  local function firing(me)
    if not O.guardGun then return false end
    local tool = me:FindFirstChildOfClass("Tool")
    if not (tool and tool:FindFirstChild("Ammo")) then return false end
    return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) and not Window.anyOpen()
  end

  local function step()
    local now = os.clock()
    local me, root, humanoid = B.character(), B.root(), B.humanoid()
    local effects = api.effectsOf(me)
    local able = me and root and humanoid and effects and humanoid.Health > 0 and not api.flagOf(effects, "Dead")
    local knocked = able and api.flagOf(effects, "K.O")
    -- the block: only for a body that is standing where others can reach it
    if O.guard ~= "off" and able and not knocked and not api.moving() then
      local who, kind = threat(root)
      if who and not firing(me) then
        lastThreat = now
        set(true, (kind == "swing" and "a swing from " or "fists out: ") .. who.Name)
      elseif guard.up and (now - lastThreat > LOWER or firing(me)) then
        set(false)
      end
    elseif guard.up then
      set(false)
    end
    -- Knocked: gone before the stomp, if that is asked for. The game's own reset is asked for once
    -- (measured: it does nothing to a knocked body inside 0.3 s). What works is the body's health
    -- put to nothing by its own client, and that is written every frame until it holds. Measured
    -- on 2026-10-13: written once, the instant the flag showed, the server put the health back
    -- and the body lay there for the 1.5 s until the next try (which held: dead 0.05 s after it);
    -- the day before, one written 0.3 s after the knock held at once.
    if O.unknock and knocked then
      if now - resetAt > 3 then
        resetAt = now
        guard.resets += 1
        local remote = api.mainEvent()
        if remote then remote:FireServer("ResetNew") end
      end
      humanoid.Health = 0
    end
    -- standing on a knocked body: stomp it
    if O.autoStomp and able and not knocked and not api.moving() and now - lastStomp >= STOMP_EVERY then
      for _, player in ipairs(S.Players:GetPlayers()) do
        if player ~= LP and not friend(player) and DH.stateOf(player) == "down" then
          local torso = api.torsoOf(player.Character)
          local off = torso and (root.Position - torso.Position)
          if off and off.Y >= STOMP_LOW and off.Y <= STOMP_HIGH and Vector3.new(off.X, 0, off.Z).Magnitude <= STOMP_SIDE then
            local remote = api.mainEvent()
            if remote then
              lastStomp = now
              guard.stomps += 1
              remote:FireServer("Stomp")
            end
            break
          end
        end
      end
    end
  end
  B.connect(S.RunService.Heartbeat, step, "dahood.guard")
  -- The game plays ReplicatedStorage.ClientAnimations.Block on this body when the block goes up
  -- (Framework, Blocking(true)). With Hide pose on, that one track is stopped as it starts: the
  -- server still has BodyEffects.Block, so blows are blocked, and nobody sees the stance.
  -- (looked for on a thread of its own: a game without it would hold every tab back while it waited)
  local blockId
  task.spawn(function()
    pcall(function() blockId = S.ReplicatedStorage:WaitForChild("ClientAnimations", 5):WaitForChild("Block", 5).AnimationId end)
    B.identity()
  end)
  local function watchAnimator(character)
    local humanoid = character and character:WaitForChild("Humanoid", 10)
    local animator = humanoid and humanoid:WaitForChild("Animator", 10)
    if not animator then return end
    B.connect(animator.AnimationPlayed, function(track)
      if O.guardHide and O.guard ~= "off" and track.Animation and track.Animation.AnimationId == blockId then track:Stop(0) end
    end, "dahood.guard.pose")
  end
  if LP.Character then task.spawn(watchAnimator, LP.Character) end
  B.connect(LP.CharacterAdded, function(character) task.spawn(watchAnimator, character) end, "dahood.guard.char")
  Config.on("dahood.guard", function(mode) if mode == "off" and guard.up then set(false) end end)
  B.onUnload:connect(function()
    if guard.up then
      local remote = api.mainEvent()
      if remote then pcall(function() remote:FireServer("Block", false) end) end
      guard.up = false
    end
  end)
end

local function player(page)
  local Motion = B.Motion
  local defence = page:section({ title = "Survival", icon = "shield", desc = "For your own body, while the ragebot is off." })
  defence:segmented({ id = "dahood.guard", label = "Auto block", desc = "God: blocks anyone near before a hit lands.",
    options = { { "off", "Off" }, { "swings", "Swings" }, { "close", "Close" }, { "god", "God" } }, default = "off", width = 250 })
  defence:toggle({ id = "dahood.guardHide", label = "Hide block pose", desc = "Still blocks; nobody sees the stance.", default = true })
  defence:slider({ id = "dahood.guardRange", label = "Within", desc = "How near someone has to be.", min = 5, max = 30, step = 1, default = 12, suffix = " st" })
  defence:toggle({ id = "dahood.guardGun", label = "Drop block to shoot", desc = "Drops the block while you fire a gun.", default = true })
  local HOW = "Swings: on a wind-up. Close: fists out and facing you. God: anyone near without a gun. A block takes four fifths off."
  local line = defence:note({ icon = "info", text = HOW })
  defence:toggle({ id = "dahood.unknock", label = "Anti stomp", desc = "Respawns before anyone can stomp you, and you keep your guns.", default = true })
  defence:toggle({ id = "dahood.autoStomp", label = "Auto stomp", desc = "Stomps any knocked player you stand on.", default = false })
  Motion.every(function()
    if not (line.frame.Parent and Window.anyOpen()) then return end
    local g = B.DaHood.guard
    if g.blocks == 0 then line.set(HOW)
    else line.set(string.format("%s    Blocked %d time%s%s.", g.up and "Blocking." or "Down.", g.blocks, g.blocks == 1 and "" or "s", g.why and (", the last for " .. g.why) or "")) end
  end, 2, "dahood.guard.line")
end

DH.parts[#DH.parts + 1] = { id = "guard", start = start, player = player }
end
do -- dahood_hunt.lua
-- ============================================================================
--  Da Hood     the hunt panel: hold the ragebot's key, pick who to hunt
--
--  A tap of the ragebot's key flips it, as always. Held (0.3 s, Config.holdPanels),
--  a small panel slides out beside the key list: everyone in the server, nearest
--  first, with their health; click one to mark or unmark them, right click to
--  spare them, type to find one. Let go of the key and it goes, unless the mouse
--  is on it or its search is in use (then it goes when the mouse leaves). Drawn
--  in the look in use (Window.activeKit).
-- ============================================================================
local B = B or ...
local S, Config, Window, UI, Motion = B.S, B.Config, B.Window, B.UI, B.Motion
local DH = B.DaHood
local Players = S.Players
local UIS = S.UserInputService
local TS = S.TweenService

local hunt = { open = false }
DH.hunt = hunt
local OPEN = TweenInfo.new(0.26, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local SHUT = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local W, ROW = 300, 46

local function frame(parent, props)
  local f = Instance.new("Frame")
  f.BorderSizePixel, f.BackgroundTransparency = 0, 1
  for key, value in pairs(props or {}) do f[key] = value end
  f.Parent = parent
  return f
end
local function hitbox(parent, props)
  local b = Instance.new("TextButton")
  b.Text, b.AutoButtonColor, b.BackgroundTransparency, b.BorderSizePixel, b.Size, b.ZIndex = "", false, 1, 0, UDim2.fromScale(1, 1), 8
  for key, value in pairs(props or {}) do b[key] = value end
  b.Parent = parent
  return b
end
local function round(f, r)
  local c = Instance.new("UICorner")
  c.CornerRadius = r == true and UDim.new(1, 0) or UDim.new(0, r)
  c.Parent = f
end
local function glyph(parent, name, size, kit, role, props)
  local image = Instance.new("ImageLabel")
  image.BackgroundTransparency, image.BorderSizePixel = 1, 0
  image.Size = UDim2.fromOffset(size, size)
  UI.setIcon(image, name)
  kit.paint(image, "ImageColor3", role or "text")
  for key, value in pairs(props or {}) do image[key] = value end
  image.Parent = parent
  return image
end

local function spared(player)
  local entry = B.Roster and B.Roster.byPlayer[player]
  return entry ~= nil and B.Roster.isFriend(entry)
end
local function others()
  local out = {}
  for _, player in ipairs(Players:GetPlayers()) do
    if player ~= B.LP then out[#out + 1] = player end
  end
  return out
end
local function bodyOf(player)
  local character = player.Character
  local root = character and (character:FindFirstChild("UpperTorso") or character:FindFirstChild("HumanoidRootPart"))
  local humanoid = character and character:FindFirstChildOfClass("Humanoid")
  return root, humanoid
end

-- the panel: built once a look, kept (shown and hidden), rows redrawn when the list changes
local panel
local function build()
  local kit = Window.activeKit()
  local square = kit.look == "unnamed"
  local holder = Instance.new("CanvasGroup")
  holder.Name = "Hunt"
  holder.BackgroundTransparency, holder.BorderSizePixel = 1, 0
  holder.Size = UDim2.fromOffset(W, 0)
  holder.AutomaticSize = Enum.AutomaticSize.Y
  holder.GroupTransparency = 1
  holder.Visible = false
  holder.ZIndex = 40
  holder.Parent = Window.hud
  local sizer = Instance.new("UIScale"); sizer.Parent = holder
  local card = frame(holder, { Name = "Card", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
  if kit.look == "novoline" and B.Novoline and B.Novoline.glass then
    B.Novoline.glass(card, 20, false)
  elseif kit.look == "arbix" or kit.look == "RYZEN" then
    card.BackgroundColor3, card.BackgroundTransparency = Color3.fromRGB(14, 14, 18), 0.06
    round(card, 16)
    UI.stroke(card, "ink", "strokeA")
  else
    kit.fill(card, "back")
    kit.outline(card)
  end
  local stack = frame(card, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
  local padding = Instance.new("UIPadding")
  padding.PaddingTop, padding.PaddingBottom, padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 12), UDim.new(0, 12), UDim.new(0, 12), UDim.new(0, 12)
  padding.Parent = stack
  local layout = Instance.new("UIListLayout"); layout.Padding = UDim.new(0, 8); layout.SortOrder = Enum.SortOrder.LayoutOrder; layout.Parent = stack
  -- the head: what it is, and how many are marked
  local head = frame(stack, { Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 1 })
  glyph(head, "crosshair", 18, kit, "accent", { Position = UDim2.fromOffset(0, 2) })
  kit.text(head, "Hunt", { Position = UDim2.fromOffset(26, 0), Size = UDim2.new(1, -90, 0, 18) }, true, kit.size + 2)
  local hint = kit.text(head, "Click: mark  ·  right click: spare", { Position = UDim2.fromOffset(26, 18), Size = UDim2.new(1, -90, 0, 14) }, false, kit.size - 3)
  kit.paint(hint, "TextColor3", "dim")
  local count = kit.text(head, "", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 2), Size = UDim2.fromOffset(70, 16), TextXAlignment = Enum.TextXAlignment.Right },
    true, kit.size - 1)
  kit.paint(count, "TextColor3", "accent")
  -- the search
  local field = frame(stack, { Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 2 })
  kit.fill(field, "field")
  if square then kit.outline(field) else round(field, 10) end
  glyph(field, "search", 14, kit, "faint", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0) })
  local search = kit.entry(field, kit.size)
  search.Position, search.Size = UDim2.fromOffset(30, 0), UDim2.new(1, -40, 1, 0)
  search.PlaceholderText, search.Text = "Find someone", ""
  -- the players
  local area = frame(stack, { Size = UDim2.new(1, 0, 0, ROW * 6), LayoutOrder = 3, ClipsDescendants = true })
  local scroller = Instance.new("ScrollingFrame")
  scroller.BackgroundTransparency, scroller.BorderSizePixel = 1, 0
  scroller.Size, scroller.CanvasSize, scroller.AutomaticCanvasSize = UDim2.fromScale(1, 1), UDim2.new(), Enum.AutomaticSize.Y
  scroller.ScrollBarThickness, scroller.ScrollingDirection = 3, Enum.ScrollingDirection.Y
  kit.paint(scroller, "ScrollBarImageColor3", "accent")
  scroller.Parent = area
  local rowsLayout = Instance.new("UIListLayout"); rowsLayout.Padding = UDim.new(0, 3); rowsLayout.SortOrder = Enum.SortOrder.LayoutOrder; rowsLayout.Parent = scroller
  -- the foot: everyone, the nearest, clear
  local foot = frame(stack, { Size = UDim2.new(1, 0, 0, 28), LayoutOrder = 4 })
  local footLayout = Instance.new("UIListLayout")
  footLayout.FillDirection, footLayout.Padding, footLayout.SortOrder = Enum.FillDirection.Horizontal, UDim.new(0, 6), Enum.SortOrder.LayoutOrder
  footLayout.Parent = foot
  local buttons = {}
  local function footButton(label, order, run)
    local b = frame(foot, { Size = UDim2.new(1 / 3, -4, 1, 0), LayoutOrder = order })
    kit.fill(b, "field")
    if square then kit.outline(b) else round(b, true) end
    local text = kit.text(b, label, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center }, true, kit.size - 2)
    local hit = hitbox(b)
    hit.MouseEnter:Connect(function() kit.fill(b, "hover") end)
    hit.MouseLeave:Connect(function() if b:GetAttribute("On") then kit.fill(b, "accent") else kit.fill(b, "field") end end)
    hit.Activated:Connect(B.safe("dahood.hunt.foot", function() UI.sfx("click", 0.5); run() end))
    buttons[label] = { frame = b, text = text }
    return b
  end
  footButton("Everyone", 1, function() Config.set("dahood.everyone", not Config.get("dahood.everyone")) end)
  footButton("Nearest", 2, function() if DH.markNearest then DH.markNearest() end end)
  footButton("Clear", 3, function() if DH.clearMarks then DH.clearMarks() end end)
  local function paintFoot()
    local every = buttons.Everyone
    local on = Config.get("dahood.everyone") == true
    every.frame:SetAttribute("On", on)
    kit.fill(every.frame, on and "accent" or "field")
    kit.paint(every.text, "TextColor3", on and "onAccent" or "text")
  end
  paintFoot()
  Config.on("dahood.everyone", function() if holder.Parent then paintFoot() end end)
  -- (frees the mouse while it is open: first person, shift lock)
  local modal = Instance.new("TextButton")
  modal.Text, modal.BackgroundTransparency, modal.Size, modal.Modal, modal.Visible = "", 1, UDim2.fromOffset(0, 0), true, false
  modal.Parent = holder
  local rows = {}
  local function paintRow(row)
    local player = row.player
    local marked = DH.isMarked and DH.isMarked(player)
    local spare = spared(player)
    if marked then kit.fill(row.frame, "field") else kit.clear(row.frame) end
    row.ring.Enabled = marked
    kit.paint(row.name, "TextColor3", marked and "accent" or (spare and "dim" or "text"))
    row.tag.Text = marked and "HUNTED" or (spare and "SPARED" or "")
    kit.paint(row.tag, "TextColor3", marked and "accent" or "faint")
  end
  local function redraw()
    for _, child in ipairs(scroller:GetChildren()) do if child:IsA("GuiObject") then child:Destroy() end end
    table.clear(rows)
    local wanted = string.lower(search.Text or "")
    local me = B.root()
    local list = {}
    for _, player in ipairs(others()) do
      if wanted == "" or string.find(string.lower(player.Name), wanted, 1, true) or string.find(string.lower(player.DisplayName), wanted, 1, true) then
        local root = bodyOf(player)
        list[#list + 1] = { player = player, away = (root and me) and (root.Position - me.Position).Magnitude or math.huge }
      end
    end
    table.sort(list, function(a, b)
      local ma, mb = DH.isMarked and DH.isMarked(a.player), DH.isMarked and DH.isMarked(b.player)
      if ma ~= mb then return ma end
      return a.away < b.away
    end)
    -- (as tall as the people in it, up to six)
    area.Size = UDim2.new(1, 0, 0, math.clamp(#list, 1, 6) * (ROW + 3))
    if #list == 0 then
      local empty = kit.text(scroller, wanted == "" and "Nobody else is here." or "Nobody by that name.", { Size = UDim2.new(1, 0, 0, 30), TextXAlignment = Enum.TextXAlignment.Center },
        false, kit.size - 1)
      kit.paint(empty, "TextColor3", "dim")
    end
    for index, item in ipairs(list) do
      local player = item.player
      local line = frame(scroller, { Name = player.Name, Size = UDim2.new(1, -4, 0, ROW), LayoutOrder = index })
      if not square then round(line, 10) end
      local face = Instance.new("ImageLabel")
      face.BorderSizePixel, face.Size, face.Position = 0, UDim2.fromOffset(34, 34), UDim2.fromOffset(6, 6)
      face.Image = "rbxthumb://type=AvatarHeadShot&id=" .. tostring(player.UserId) .. "&w=48&h=48"
      kit.fill(face, "field")
      if square then kit.outline(face) else round(face, true) end
      face.Parent = line
      local ring = Instance.new("UIStroke")
      ring.Thickness, ring.ApplyStrokeMode = 2, Enum.ApplyStrokeMode.Border
      kit.paint(ring, "Color", "accent")
      ring.Parent = face
      local name = kit.text(line, player.DisplayName, { Position = UDim2.fromOffset(48, 6), Size = UDim2.new(1, -120, 0, 17), TextTruncate = Enum.TextTruncate.AtEnd }, true, kit.size)
      local sub = kit.text(line, "@" .. player.Name, { Position = UDim2.fromOffset(48, 23), Size = UDim2.new(1, -120, 0, 14), TextTruncate = Enum.TextTruncate.AtEnd }, false, kit.size - 3)
      kit.paint(sub, "TextColor3", "dim")
      local away = kit.text(line, "", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 6), Size = UDim2.fromOffset(60, 14), TextXAlignment = Enum.TextXAlignment.Right },
        false, kit.size - 2)
      kit.paint(away, "TextColor3", "dim")
      local tag = kit.text(line, "", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 24), Size = UDim2.fromOffset(60, 12), TextXAlignment = Enum.TextXAlignment.Right },
        true, kit.size - 4)
      local bar = frame(line, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 48, 1, -4), Size = UDim2.new(1, -120, 0, 2) })
      kit.fill(bar, "field")
      local fill = frame(bar, { Size = UDim2.fromScale(1, 1) })
      kit.fill(fill, "good")
      local row = { player = player, frame = line, ring = ring, name = name, tag = tag, away = away, fill = fill }
      rows[#rows + 1] = row
      paintRow(row)
      local hit = hitbox(line)
      hit.MouseEnter:Connect(function() kit.fill(line, "hover") end)
      hit.MouseLeave:Connect(function() paintRow(row) end)
      hit.Activated:Connect(B.safe("dahood.hunt.mark", function()
        if not DH.mark then return end
        UI.sfx("click", 0.5)
        if spared(player) then B.Roster.setFriend(B.Roster.byPlayer[player], false) end
        DH.mark(player, not DH.isMarked(player))
        paintRow(row)
      end))
      hit.MouseButton2Click:Connect(B.safe("dahood.hunt.spare", function()
        local entry = B.Roster and B.Roster.byPlayer[player]
        if not entry then return end
        UI.sfx("click", 0.4)
        local on = not spared(player)
        B.Roster.setFriend(entry, on)
        if on and DH.isMarked(player) then DH.mark(player, false) end
        if DH.onTargets then DH.onTargets:fire() end
        paintRow(row)
      end))
    end
    local marked = 0
    for _, player in ipairs(others()) do if DH.isMarked and DH.isMarked(player) then marked += 1 end end
    count.Text = marked > 0 and (marked .. " hunted") or ""
  end
  search:GetPropertyChangedSignal("Text"):Connect(function() if holder.Visible then redraw() end end)
  -- distance and health, a few times a second while it shows
  Motion.every(function()
    if not holder.Visible then return end
    local me = B.root()
    for _, row in ipairs(rows) do
      local root, humanoid = bodyOf(row.player)
      if root and me then row.away.Text = math.floor((root.Position - me.Position).Magnitude) .. " st" else row.away.Text = "" end
      local health = humanoid and math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1) or 0
      row.fill.Size = UDim2.fromScale(health, 1)
    end
  end, 6, "dahood.hunt.live")
  panel = { holder = holder, sizer = sizer, search = search, redraw = redraw, look = kit.look, modal = modal }
  return panel
end

-- where it goes: beside the key list (to its left), or the bottom right corner without one
local function place()
  local holder = panel.holder
  local list = B.Keys and B.Keys.panel
  holder.AnchorPoint = Vector2.new(1, 1)
  if list and list.Visible and list.AbsoluteSize.X > 0 then
    local layer = Window.hud.AbsolutePosition
    local at = list.AbsolutePosition - layer
    holder.Position = UDim2.fromOffset(at.X - 12, at.Y + list.AbsoluteSize.Y)
  else
    holder.Position = UDim2.new(1, -16, 1, -16)
  end
end
function hunt.show(on)
  if on == hunt.open then return end
  hunt.open = on
  if on then
    if not panel or panel.look ~= Window.activeKit().look or not panel.holder.Parent then
      if panel then panel.holder:Destroy() end
      build()
    end
    local holder = panel.holder
    panel.sizer.Scale = math.clamp((Window.scale or 1), 0.8, 1.2)
    panel.redraw()
    place()
    holder.Visible = true
    panel.modal.Visible = true
    holder.GroupTransparency = 1
    local rest = holder.Position
    holder.Position = rest + UDim2.fromOffset(16, 0)
    panel.sizer.Scale = panel.sizer.Scale * 0.95
    TS:Create(holder, OPEN, { GroupTransparency = 0, Position = rest }):Play()
    TS:Create(panel.sizer, OPEN, { Scale = math.clamp((Window.scale or 1), 0.8, 1.2) }):Play()
    UI.sfx("open", 0.35)
  elseif panel then
    local holder = panel.holder
    panel.modal.Visible = false
    if panel.search:IsFocused() then panel.search:ReleaseFocus() end
    TS:Create(holder, SHUT, { GroupTransparency = 1, Position = holder.Position + UDim2.fromOffset(12, 0) }):Play()
    task.delay(0.17, function() if not hunt.open and holder.Parent then holder.Visible = false end end)
  end
end
-- let go of the key: shut, unless it is being used (then shut when the mouse leaves it)
local function release()
  if not panel or not hunt.open then return end
  local function inUse()
    if panel.search:IsFocused() then return true end
    local point = UI.mouse()
    local at, size = panel.holder.AbsolutePosition, panel.holder.AbsoluteSize
    return point.X >= at.X and point.X <= at.X + size.X and point.Y >= at.Y and point.Y <= at.Y + size.Y
  end
  if not inUse() then hunt.show(false); return end
  task.spawn(function()
    local away = 0
    while hunt.open do
      task.wait(0.1)
      if inUse() then away = 0 else away += 0.1 end
      if away >= 0.35 then hunt.show(false) end
    end
  end)
end

local function start()
  Config.holdPanels["dahood.on"] = { open = function() hunt.show(true) end, close = release }
  B.connect(UIS.InputBegan, function(input)
    if not hunt.open or not panel then return end
    if input.KeyCode == Enum.KeyCode.Escape then hunt.show(false); return end
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.MouseButton2 then
      local point = UI.point(input)
      local at, size = panel.holder.AbsolutePosition, panel.holder.AbsoluteSize
      local inside = point.X >= at.X and point.X <= at.X + size.X and point.Y >= at.Y and point.Y <= at.Y + size.Y
      local key = Config.bindOf("dahood.on")
      if not inside and not (key and Config.keyDown(key.key)) then hunt.show(false) end
    end
  end, "dahood.hunt.outside")
  if DH.onTargets then DH.onTargets:connect(function() if hunt.open and panel then panel.redraw() end end) end
  B.connect(Players.PlayerAdded, function() if hunt.open and panel then panel.redraw() end end, "dahood.hunt.added")
  B.connect(Players.PlayerRemoving, function() if hunt.open and panel then task.defer(panel.redraw) end end, "dahood.hunt.left")
  B.onUnload:connect(function() Config.holdPanels["dahood.on"] = nil end)
end

DH.parts[#DH.parts + 1] = { id = "hunt", start = start }
end
do -- dahood_intel.lua
-- ============================================================================
--  Da Hood     other players' shots, heard: every shot the server takes from
--              anyone reaches the other clients, and the hub listens
--
--  Measured 2026-10-24 with two accounts (version 3275): for each shot the
--  server takes, the other clients are sent MainEvent "ClientBullet" with the
--  shooter's character, the gun's handle, where the shot came from, where it
--  was aimed, the part it hit (nil for a miss) and the normal. A miss aimed 9
--  studs beside a body that was not hit reached that body's client too. The
--  one hit is also sent "ShotFrom" (where from); only the one who fired is sent
--  "HitMarker"; a shot the server refused is sent to nobody. A shot's origin is
--  within 17 studs of where the server had the shooter (measured 2026-10-10),
--  so each one says where they were.
--
--  Here: DH.onBullet(player, origin, aim, hitPart) for the other parts (Who's
--  "Shot at me" hunts whoever fires at you, misses too), their shots drawn
--  (Display), and the flashbang's white screen, sound and pose undone.
-- ============================================================================
local B = B or ...
local S, Config, Window = B.S, B.Config, B.Window
local DH = B.DaHood

local INTEL = {
  KEEP = 120,             -- shots kept (the newest)
  FLASH_SOUND = "8754837104",   -- the flashbang's sound (the game's Framework, "FLASHBANG")
}
local intel = { shots = {}, heard = 0, flashes = 0, K = INTEL }
DH.intel = intel
DH.onBullet = B.Signal.new()

local function start()
  local api = DH.api
  local LP = B.LP
  local Players = S.Players
  local O
  local map = {}
  for id, default in pairs({ theirTracers = false, theirTracerColor = Color3.fromRGB(255, 196, 64), theirTracerLife = 0.6, noFlash = false, antiSit = false }) do
    Config.define("dahood." .. id, default)
    map[id] = "dahood." .. id
  end
  O = Config.mirror(map)
  intel.options = O

  local function playerOf(model)
    if typeof(model) ~= "Instance" then return nil end
    local player = Players:GetPlayerFromCharacter(model)
    if not player then
      local named = Players:FindFirstChild(model.Name)
      if named and named:IsA("Player") then player = named end
    end
    return player
  end
  -- a line from where it came from to where it went, in their colour, fading out
  local function draw(from, to)
    local folder = api.folder
    if not (folder and folder.Parent) then return end
    local length = (to - from).Magnitude
    if length < 0.05 or length > 5000 then return end
    local beam = Instance.new("Part")
    beam.Name = "TheirTracer"
    beam.Anchored, beam.CanCollide, beam.CanQuery, beam.CanTouch, beam.CastShadow = true, false, false, false, false
    beam.Material = Enum.Material.Neon
    beam.Color = O.theirTracerColor
    beam.Size = Vector3.new(0.07, 0.07, length)
    beam.CFrame = CFrame.lookAt((from + to) * 0.5, to)
    beam.Parent = folder
    B.Motion.tween(math.max(O.theirTracerLife, 0.05), B.Motion.ease.linear, function(p)
      if beam.Parent then beam.Transparency = 0.2 + 0.8 * p end
    end, function() beam:Destroy() end)
  end

  local remote = api.mainEvent()
  if remote then
    B.connect(remote.OnClientEvent, function(kind, shooter, _, origin, aim, hit)
      -- (while codes are being sent, the game's answers are kept to be shown)
      if kind == "Notified" and intel.redeeming and intel.answers and type(shooter) == "string" then
        intel.answers[#intel.answers + 1] = string.sub(shooter, 1, 90)
        return
      end
      if kind ~= "ClientBullet" then return end
      if typeof(origin) ~= "Vector3" or typeof(aim) ~= "Vector3" then return end
      local player = playerOf(shooter)
      if player == LP then return end
      intel.heard += 1
      local shot = { at = os.clock(), player = player, origin = origin, aim = aim, hit = typeof(hit) == "Instance" and hit or nil }
      local shots = intel.shots
      shots[#shots + 1] = shot
      if #shots > INTEL.KEEP then table.remove(shots, 1) end
      if O.theirTracers then draw(origin, aim) end
      if player then DH.onBullet:fire(player, origin, aim, shot.hit) end
    end, "dahood.intel.bullets")
  end

  -- the flashbang: the game puts a white frame over the screen ("whiteScreen"), plays a pose and a
  -- ringing sound. Each is undone the moment it shows.
  local function undoFlash(thing)
    if not O.noFlash then return end
    if thing:IsA("Frame") and thing.Name == "whiteScreen" then
      intel.flashes += 1
      task.defer(function() if thing.Parent then thing:Destroy() end end)
    elseif thing:IsA("Sound") and string.find(tostring(thing.SoundId), INTEL.FLASH_SOUND, 1, true) then
      thing.Volume = 0
      task.defer(function() pcall(function() thing:Stop() end) end)
    end
  end
  local gui = LP:FindFirstChildOfClass("PlayerGui")
  if gui then B.connect(gui.DescendantAdded, undoFlash, "dahood.intel.flash") end
  local function watchPose(character)
    local humanoid = character and character:WaitForChild("Humanoid", 10)
    local animator = humanoid and humanoid:WaitForChild("Animator", 10)
    if not animator then return end
    B.connect(animator.AnimationPlayed, function(track)
      if not O.noFlash then return end
      local animation = track.Animation
      -- (the game's own: its Framework script's FBAnimation)
      if animation and animation.Name == "FBAnimation" then track:Stop(0) end
    end, "dahood.intel.flashpose")
  end
  B.connect(LP.CharacterAdded, watchPose, "dahood.intel.char")
  task.spawn(watchPose, LP.Character)

  -- anti sit: a seat (or anything that sits you down) lets go at once
  local seatedFor
  local function seats(on)
    local humanoid = B.humanoid()
    if not humanoid then return end
    pcall(function() humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, not on) end)
    if on and humanoid.Sit then humanoid.Sit = false end
  end
  Config.on("dahood.antiSit", function(on) seats(on) end)
  B.connect(S.RunService.Heartbeat, function()
    if not O.antiSit then seatedFor = nil; return end
    local humanoid = B.humanoid()
    if not humanoid then return end
    if humanoid ~= seatedFor then seatedFor = humanoid; seats(true) end
    if humanoid.Sit or humanoid.SeatPart then
      humanoid.Sit = false
      local weld = humanoid.SeatPart and humanoid.SeatPart:FindFirstChild("SeatWeld")
      if weld then pcall(function() weld:Destroy() end) end
      humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
    end
  end, "dahood.intel.antisit")
  B.onUnload:connect(function() if O.antiSit then seats(false) end end)
end

local function display(page)
  local box = page:section({ title = "Their shots", icon = "radar", desc = "Every shot the server takes reaches you: who, from where, at what." })
  box:toggle({ id = "dahood.theirTracers", label = "Their tracers", desc = "Draws other players' shots, misses too.", default = false, children = function(sub)
    sub:color({ id = "dahood.theirTracerColor", label = "Colour", default = Color3.fromRGB(255, 196, 64) })
    sub:slider({ id = "dahood.theirTracerLife", label = "Stay for", min = 0.1, max = 5, step = 0.05, default = 0.6, suffix = " s" })
  end })
  local line = box:note({ icon = "info", text = "" })
  B.Motion.every(function()
    if not (line.frame.Parent and Window.anyOpen()) then return end
    line.set(string.format("Shots heard this session: %d.", DH.intel.heard))
  end, 2, "dahood.intel.line")
end

-- Codes: the game's own code box sends MainEvent "EnterPromoCode" with the text (its skins window);
-- each is sent the same way, CODE_GAP s apart. (Measured 2026-10-24: a wrong code gets no message
-- back at all, so what is shown is the cash before and after, and any notice the game sends.)
local CODE_GAP = 6
local function redeem(text)
  local codes = {}
  for code in string.gmatch(tostring(text or ""), "[^%s,;]+") do codes[#codes + 1] = code end
  if #codes == 0 then return false, "Type or paste codes first." end
  if intel.redeeming then return false, "Already sending codes." end
  local remote = DH.api and DH.api.mainEvent()
  if not remote then return false, "The game's remote is not there." end
  intel.redeeming = true
  intel.answers = {}
  intel.cashBefore = DH.cash and DH.cash() or nil
  task.spawn(function()
    for index, code in ipairs(codes) do
      if not B.alive then break end
      intel.sending = string.format("%s (%d of %d)", code, index, #codes)
      pcall(function() remote:FireServer("EnterPromoCode", code) end)
      if index < #codes then task.wait(CODE_GAP) else task.wait(1.5) end
    end
    intel.sending, intel.redeeming = nil, false
    intel.cashAfter = DH.cash and DH.cash() or nil
  end)
  return true, #codes
end
intel.redeem = redeem

local function player(page)
  local box = page:section({ title = "Protection", icon = "shield-check", desc = "Things done to you, undone on your screen." })
  box:toggle({ id = "dahood.noFlash", label = "No flashbang", desc = "No white screen, no ringing, no pose.", default = false })
  box:toggle({ id = "dahood.antiSit", label = "Anti sit", desc = "Seats never hold you. Off to drive.", default = false })

  local codes = page:section({ title = "Codes", icon = "gem", desc = "Paste codes: each is sent for you, 6 s apart." })
  local entry = codes:input({ label = "Codes", placeholder = "CODE1 CODE2 ...", width = 170 })
  codes:button({ label = "Redeem them", text = "Send", bindable = false, run = function()
    local ok, what = redeem(entry.box.Text)
    if ok then Window.toast({ title = "Sending " .. what .. " code" .. (what == 1 and "" or "s"), text = CODE_GAP .. " s apart.", icon = "gem", time = 3 })
    else Window.toast({ title = "Not sent", text = what, icon = "triangle-alert", tone = "warn" }) end
  end })
  local line = codes:note({ icon = "info", text = "" })
  B.Motion.every(function()
    if not (line.frame.Parent and Window.anyOpen()) then return end
    local answers = intel.answers or {}
    local text = intel.sending and ("Sending " .. intel.sending .. ".") or "Nothing being sent."
    if not intel.sending and intel.cashBefore and intel.cashAfter then
      local gained = intel.cashAfter - intel.cashBefore
      text ..= gained > 0 and string.format("\nLast batch: +$%s.", B.util.comma(gained)) or "\nLast batch: no cash came of it."
    end
    if #answers > 0 then text ..= "\n" .. table.concat(answers, "\n", math.max(1, #answers - 3)) end
    line.set(text)
  end, 1, "dahood.intel.codes")
end

DH.parts[#DH.parts + 1] = { id = "intel", start = start, display = display, player = player }
end
do -- dahood_rec.lua
-- ============================================================================
--  Da Hood     the recorder: a flight log of the ragebot, to find what goes
--              wrong when it acts up
--
--  While it records it keeps, on the clock: each status the ragebot shows, the
--  kind of place it holds the body in, shots sent and shots the server took (by
--  gun), hits, knocks and kills, this body hurt or killed (and by whom: the
--  game's own BodyEffects.LastDamager), marks, jobs, the hub's faults, hitches
--  (a frame over 0.1 s), and stalls: the ragebot on, someone it hunts up and on
--  the map, and nothing sent for 3 s. Ten times a second a sample: where the
--  body is (or that it is off the map), the target, its state, health and
--  armour, and the frame rate.
--
--  Saved as BasedHub/records/<date>-<time>.json with a summary on top, again
--  every 30 s while it records (a crash or a kick loses at most that), and the
--  newest 30 are kept. Nothing leaves this PC.
-- ============================================================================
local B = B or ...
local S, Config, Window = B.S, B.Config, B.Window
local DH = B.DaHood

local REC = {
  DIR = "records",        -- under BasedHub/
  SAMPLE = 0.1,           -- s between samples
  STALL = 3,              -- s with nothing sent while a hunted player is up on the map
  HITCH = 0.1,            -- s: a frame longer than this is a hitch
  SAVE_EVERY = 30,        -- s between saves while recording
  KEEP = 30,              -- files kept
  MAX_EVENTS = 25000,
  MAX_SAMPLES = 36000,    -- an hour of samples
  OFF_MAP = 3000,         -- studs from the map's middle: further is the void
}
local rec = { on = false, data = nil, file = nil, saved = nil, why = nil }
DH.rec = rec
rec.K = REC

local function r1(x) return math.floor(x * 10 + 0.5) / 10 end
local function r3(x) return math.floor(x * 1000 + 0.5) / 1000 end
local function nameOf(thing)
  if typeof(thing) ~= "Instance" then return thing ~= nil and tostring(thing) or nil end
  if thing:IsA("Player") then return thing.Name end
  local player = S.Players:GetPlayerFromCharacter(thing)
  return player and player.Name or thing.Name
end
-- a value as JSON can hold it
local function plain(value)
  local kind = typeof(value)
  if kind == "Color3" then return "#" .. B.util.toHex(value) end
  if kind == "Vector3" then return { r1(value.X), r1(value.Y), r1(value.Z) } end
  if kind == "EnumItem" then return tostring(value) end
  if kind == "table" then
    local out = {}
    for k, v in pairs(value) do out[tostring(k)] = plain(v) end
    return out
  end
  if kind == "number" or kind == "string" or kind == "boolean" then return value end
  return tostring(value)
end

local function start()
  local LP = B.LP
  local O
  local map = {}
  for id, default in pairs({ recMode = "off" }) do
    Config.define("dahood." .. id, default)
    map[id] = "dahood." .. id
  end
  O = Config.mirror(map)
  rec.options = O

  local data, t0, links, conns = nil, 0, {}, {}
  local last = {}          -- what was last seen of each watched thing
  local lastSave, lastSample = 0, 0
  local function now() return os.clock() - t0 end
  local function add(kind, fields)
    if not data then return end
    local events = data.events
    if #events >= REC.MAX_EVENTS then data.dropped += 1; return end
    fields = fields or {}
    fields.t, fields.k = r3(now()), kind
    events[#events + 1] = fields
    local count = data.counts[kind]
    data.counts[kind] = (count or 0) + 1
  end
  rec.add = add

  -- the whole picture at the end: counts, times, the stalls and what the status said in them
  local function summarise()
    if not data then return nil end
    local s = { seconds = r1(now()), events = #data.events, samples = #data.samples, dropped = data.dropped }
    for kind, count in pairs(data.counts) do s[kind] = count end
    s.sent, s.taken = data.sent, data.taken
    s.takenShare = data.sent > 0 and r3(data.taken / data.sent) or nil
    -- time under each status, and in stalls
    local byStatus, stallTime, stallWhy, hurt, by = {}, 0, {}, 0, {}
    local events = data.events
    for index, event in ipairs(events) do
      if event.k == "status" then
        local nextAt = s.seconds
        for later = index + 1, #events do
          if events[later].k == "status" then nextAt = events[later].t; break end
        end
        local key = tostring(event.text)
        byStatus[key] = (byStatus[key] or 0) + (nextAt - event.t)
      elseif event.k == "stallEnd" then
        stallTime += event.long or 0
        local key = tostring(event.status)
        stallWhy[key] = (stallWhy[key] or 0) + 1
      elseif event.k == "hurt" then
        hurt += (event.hp or 0) + (event.armor or 0)
        if event.by then by[event.by] = (by[event.by] or 0) + 1 end
      end
    end
    local rows = {}
    for text, seconds in pairs(byStatus) do rows[#rows + 1] = { text, seconds } end
    table.sort(rows, function(a, b) return a[2] > b[2] end)
    s.status = {}
    for i = 1, math.min(10, #rows) do s.status[i] = string.format("%5.1f s  %s", rows[i][2], rows[i][1]) end
    s.stallSeconds, s.stallStatus = r1(stallTime), stallWhy
    s.hurtTotal, s.hurtBy = math.floor(hurt), by
    -- kills: first shot taken after the one before -> knocked -> dead
    local kills, from, knockAt = {}, nil, nil
    for _, event in ipairs(events) do
      if event.k == "taken" and not from then from = event.t end
      if event.k == "knock" and not knockAt then knockAt = event.t end
      if event.k == "kill" then
        kills[#kills + 1] = string.format("%s  first take->knock %s  knock->dead %s", tostring(event.who),
          (from and knockAt) and string.format("%.2f", knockAt - from) or "?", knockAt and string.format("%.2f", event.t - knockAt) or "?")
        from, knockAt = nil, nil
      end
    end
    s.kills = kills
    local off, samples = 0, data.samples
    for _, sample in ipairs(samples) do if sample.off then off += 1 end end
    s.offMapShare = #samples > 0 and r3(off / #samples) or nil
    s.faultScopes = {}
    for _, event in ipairs(events) do
      if event.k == "fault" then s.faultScopes[event.scope] = (s.faultScopes[event.scope] or 0) + 1 end
    end
    return s
  end
  rec.summary = summarise

  local function prune()
    local files = {}
    for _, path in ipairs(B.fs.list(B.fs.path(REC.DIR))) do
      if string.match(path, "%.json$") then files[#files + 1] = path end
    end
    table.sort(files)
    for i = 1, #files - REC.KEEP do B.fs.remove(files[i]) end
  end
  local function save()
    if not data then return nil end
    data.summary = summarise()
    data.meta.savedAt = os.date("!%Y-%m-%dT%H:%M:%SZ")
    local ok = B.fs.writeJson(rec.file, data)
    lastSave = now()
    if ok then rec.saved = rec.file end
    return ok and rec.file or nil
  end
  rec.save = save

  local function watchCharacter(character)
    if not character then return end
    local humanoid = character:WaitForChild("Humanoid", 10)
    if not humanoid then return end
    conns[#conns + 1] = humanoid.Died:Connect(function()
      local effects = character:FindFirstChild("BodyEffects")
      local damager = effects and effects:FindFirstChild("LastDamager")
      add("died", { by = damager and nameOf(damager.Value) or nil, status = DH.status })
    end)
  end

  local function stop(why)
    if not data then return end
    add("stop", { why = why })
    for _, link in ipairs(links) do pcall(link.disconnect) end
    for _, conn in ipairs(conns) do pcall(function() conn:Disconnect() end) end
    table.clear(links)
    table.clear(conns)
    save()
    prune()
    rec.on, rec.why = false, why
    rec.last = data
    data = nil
    rec.data = nil
  end
  rec.stop = stop

  local function begin(why)
    if data then return rec.file end
    t0 = os.clock()
    table.clear(last)
    local options = {}
    for key, value in pairs(DH.options or {}) do options[key] = plain(value) end
    data = {
      meta = { build = B.BUILD, game = game.PlaceId, version = game.PlaceVersion, server = string.sub(game.JobId, 1, 8),
        player = LP.Name, started = os.date("!%Y-%m-%dT%H:%M:%SZ"), why = why, executor = B.executor },
      options = options, events = {}, samples = {}, counts = {}, sent = 0, taken = 0, dropped = 0,
    }
    rec.data, rec.on = data, true
    rec.file = B.fs.path(REC.DIR .. "/" .. os.date("%Y%m%d-%H%M%S") .. ".json")
    lastSave, lastSample = 0, 0
    last.shots, last.taken, last.on = DH.shots or 0, DH.taken or 0, DH.on
    add("start", { why = why, marked = (function()
      local names = {}
      for _, player in ipairs(S.Players:GetPlayers()) do if DH.isMarked and DH.isMarked(player) then names[#names + 1] = player.Name end end
      return names
    end)() })
    links[#links + 1] = DH.onStatus:connect(function(text) add("status", { text = text }) end)
    links[#links + 1] = DH.onShot:connect(function(gun, shots)
      data.taken += shots or 1
      add("taken", { gun = gun, n = shots })
    end)
    links[#links + 1] = DH.onHit:connect(function(head, whom) add("hit", { head = head and true or nil, who = nameOf(whom) }) end)
    links[#links + 1] = DH.onKnocked:connect(function(whom) add("knock", { who = nameOf(whom) }) end)
    links[#links + 1] = DH.onKill:connect(function(whom) add("kill", { who = nameOf(whom) }) end)
    links[#links + 1] = DH.onTargets:connect(function()
      local names = {}
      for _, player in ipairs(S.Players:GetPlayers()) do if DH.isMarked(player) then names[#names + 1] = player.Name end end
      add("marks", { list = names })
    end)
    links[#links + 1] = DH.onJob:connect(function(job, over)
      if job then add("job", { kind = job.kind, who = nameOf(job.player) })
      elseif over then add("jobEnd", { kind = over.kind, who = nameOf(over.player), why = over.why }) end
    end)
    links[#links + 1] = B.onFault:connect(function(entry) add("fault", { scope = entry.scope, msg = string.sub(entry.message, 1, 300) }) end)
    conns[#conns + 1] = LP.CharacterAdded:Connect(function(character)
      add("spawn", {})
      task.spawn(watchCharacter, character)
    end)
    task.spawn(watchCharacter, LP.Character)
    local stall = nil
    conns[#conns + 1] = S.RunService.Heartbeat:Connect(function(dt)
      if not data then return end
      local t = now()
      if dt > REC.HITCH then add("hitch", { ms = math.floor(dt * 1000) }) end
      -- sent, and the switch
      local shots = DH.shots or 0
      if shots ~= last.shots then
        data.sent += shots - last.shots
        add("sent", { n = shots - last.shots, mode = DH.pinned and DH.pinned.mode or nil })
        last.sentAt = t
        last.shots = shots
      end
      if DH.on ~= last.on then
        add("run", { on = DH.on and true or false })
        last.on = DH.on
        last.sentAt = t
      end
      local mode = DH.pinned and DH.pinned.mode or nil
      if mode ~= last.mode then add("mode", { mode = mode }); last.mode = mode end
      local target = DH.target
      if target ~= last.target then add("target", { who = nameOf(target) }); last.target = target end
      if (DH.hiding and true or false) ~= (last.hiding or false) then add("hide", { on = DH.hiding and true or false }); last.hiding = DH.hiding and true or false end
      -- this body hurt: health or armour down
      local character = LP.Character
      local humanoid = character and character:FindFirstChildOfClass("Humanoid")
      local effects = character and character:FindFirstChild("BodyEffects")
      local hp = humanoid and humanoid.Health or nil
      local armorValue = effects and effects:FindFirstChild("Armor")
      local armor = armorValue and tonumber(armorValue.Value) or 0
      if hp and last.hp and character == last.character and (hp < last.hp - 0.5 or armor < (last.armor or 0) - 0.5) then
        local damager = effects and effects:FindFirstChild("LastDamager")
        add("hurt", { hp = r1(math.max(last.hp - hp, 0)), armor = r1(math.max((last.armor or 0) - armor, 0)), left = r1(hp), by = damager and nameOf(damager.Value) or nil, status = DH.status })
      end
      last.hp, last.armor, last.character = hp, armor, character
      -- a stall: on, someone hunted is up on the map, and nothing has gone out for a while
      if DH.on and not DH.hiding then
        local wanted = nil
        for _, player in ipairs(S.Players:GetPlayers()) do
          if player ~= LP and (DH.isMarked(player) or (DH.wanted and DH.wanted(player, os.clock()))) and DH.stateOf(player) == "up" then
            local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
            if root and root.Position.Magnitude < REC.OFF_MAP then wanted = player; break end
          end
        end
        -- (counted from when that one came up: the wait through a respawn and a shield is no stall)
        if wanted and not last.upAt then last.upAt = t elseif not wanted then last.upAt = nil end
        local idle = t - math.max(last.sentAt or 0, last.upAt or t)
        if wanted and idle > REC.STALL then
          if not stall then
            stall = { at = t - idle, who = wanted.Name, status = DH.status }
            add("stall", { who = wanted.Name, status = DH.status, mode = mode })
          end
        elseif stall then
          add("stallEnd", { long = r1(t - stall.at), who = stall.who, status = stall.status })
          stall = nil
        end
      elseif stall then
        add("stallEnd", { long = r1(t - stall.at), who = stall.who, status = stall.status })
        stall = nil
      end
      -- a sample
      if t - lastSample >= REC.SAMPLE and #data.samples < REC.MAX_SAMPLES then
        lastSample = t
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local sample = { t = r3(t), fps = math.floor(1 / math.max(dt, 1e-3)) }
        if root then
          local at = root.Position
          if at.Magnitude > REC.OFF_MAP then sample.off = true else sample.at = { r1(at.X), r1(at.Y), r1(at.Z) } end
        end
        sample.hp, sample.ar = hp and r1(hp) or nil, r1(armor)
        sample.st = DH.status
        if target and typeof(target) == "Instance" and target:IsA("Player") then
          local tc = target.Character
          local troot = tc and tc:FindFirstChild("HumanoidRootPart")
          local thum = tc and tc:FindFirstChildOfClass("Humanoid")
          local teff = tc and tc:FindFirstChild("BodyEffects")
          local tar = teff and teff:FindFirstChild("Armor")
          sample.tg = { n = target.Name, s = DH.stateOf(target), hp = thum and r1(thum.Health) or nil, ar = tar and r1(tonumber(tar.Value) or 0) or nil }
          if troot then
            local at = troot.Position
            if at.Magnitude > REC.OFF_MAP then sample.tg.off = true else sample.tg.at = { r1(at.X), r1(at.Y), r1(at.Z) } end
            if root and not sample.off and not sample.tg.off then sample.tg.d = r1((at - root.Position).Magnitude) end
          end
        end
        data.samples[#data.samples + 1] = sample
      end
      if t - lastSave >= REC.SAVE_EVERY then task.spawn(save) end
    end)
    save()
    return rec.file
  end
  rec.start = begin

  -- the setting: off, while the ragebot runs (saved when it stops), or always
  local function follow()
    local mode = O.recMode
    if mode == "always" then
      if not data then begin("always") end
    elseif mode == "run" then
      if DH.on and not data then begin("ragebot on")
      elseif not DH.on and data and data.meta.why == "ragebot on" then
        -- (a little after, so the last moments are in it)
        if not last.offAt then last.offAt = os.clock() end
        if os.clock() - last.offAt > 2 then last.offAt = nil; stop("ragebot off") end
      else
        last.offAt = nil
      end
    elseif data and data.meta.why ~= "by hand" then
      stop("recorder off")
    end
  end
  B.Motion.every(follow, 4, "dahood.rec.follow")          -- (4 a second)
  B.onUnload:connect(function() if data then stop("unload") end end)
end

local function ragebot(page)
  local box = page:section({ title = "Recorder", icon = "circle-dot", desc = "A log of what the ragebot does, saved to a file, to find bugs." })
  box:dropdown({ id = "dahood.recMode", label = "Record", desc = "Saves to BasedHub/records. Nothing is sent anywhere.",
    options = { { "off", "Off" }, { "run", "While the ragebot runs" }, { "always", "Always" } }, default = "off" })
  box:button({ id = "dahood.recSave", label = "Save now", text = "Save", bindable = false, run = function()
    local file = rec.save and rec.save()
    Window.toast({ title = file and "Saved the recording" or "Nothing is recording", text = file and string.match(file, "[^/]+$") or nil, icon = "save", time = 2 })
  end })
  local line = box:note({ icon = "info", text = "" })
  B.Motion.every(function()
    if not (line.frame.Parent and Window.anyOpen()) then return end
    local data = rec.data
    if data then
      local s = data.counts
      line.set(string.format("Recording %s: %d sent, %d taken, %d kills, %d deaths, %d stalls.", string.match(rec.file or "", "[^/]+$") or "",
        data.sent, data.taken, s.kill or 0, s.died or 0, s.stall or 0))
    else
      line.set(rec.saved and ("Last file: " .. (string.match(rec.saved, "[^/]+$") or rec.saved)) or "Not recording.")
    end
  end, 1, "dahood.rec.line")
end

DH.parts[#DH.parts + 1] = { id = "rec", start = start, ragebot = ragebot }
end
do -- dahood_skins.lua
-- ============================================================================
--  Da Hood     skins: any gun skin the game has, on your own guns, on your screen
--
--  Read from the game (version 3275): ReplicatedStorage.SkinModules returns
--  every skin by gun ("[AUG]" -> "Shadow" -> { TextureID, CFrame, Rarity }).
--  TextureID is a texture for the gun's own mesh, or a mesh of its own placed
--  at the gun's mesh times CFrame (the game's own skinModel does the same for
--  its shop). The handle's "SkinName" is what the game's shot effects read
--  (muzzle particles from ReplicatedStorage.SkinAssets). ~1,265 skins, five
--  rarities, the Halloween 26 set among them.
--
--  Only this client sees it: the gun is the server's, and nothing here is sent.
-- ============================================================================
local B = B or ...
local S, Config, Window, UI, Motion, T, Theme = B.S, B.Config, B.Window, B.UI, B.Motion, B.T, B.Theme
local DH = B.DaHood

local RARITY = { Exclusive = 1, Legendary = 2, Epic = 3, Rare = 4, Common = 5 }
local TINT = { Exclusive = Color3.fromRGB(255, 92, 120), Legendary = Color3.fromRGB(255, 196, 64), Epic = Color3.fromRGB(196, 110, 255),
  Rare = Color3.fromRGB(80, 160, 255), Common = Color3.fromRGB(170, 170, 180) }
local NOT_GUNS = { ["[Knife]"] = true, ["[House]"] = true, ["[Wallet]"] = true, ["[Bat]"] = true, ["[Stomps]"] = true, ["[Vehicle]"] = true, ["[Mask]"] = true }

local skins = { data = nil, guns = {}, applied = {}, changed = B.Signal.new() }
DH.skins = skins

-- (waits for the game's list only when asked to, on a thread of its own: from a page being drawn it
-- is looked for, never waited on)
local function load(wait)
  if skins.data then return skins.data end
  local ok, data = pcall(function()
    local module = wait and S.ReplicatedStorage:WaitForChild("SkinModules", 10) or S.ReplicatedStorage:FindFirstChild("SkinModules")
    return module and require(module)
  end)
  B.identity()
  if not ok or type(data) ~= "table" then return nil end
  skins.data = data
  table.clear(skins.guns)
  for gun, list in pairs(data) do
    if type(gun) == "string" and string.sub(gun, 1, 1) == "[" and not NOT_GUNS[gun] and type(list) == "table" and next(list) ~= nil then
      skins.guns[#skins.guns + 1] = gun
    end
  end
  table.sort(skins.guns)
  return data
end
-- a gun's skins, best first: { name, label, rarity }
function skins.list(gun)
  local data = load()
  local out = {}
  for name, entry in pairs(data and data[gun] or {}) do
    if type(entry) == "table" and entry.TextureID ~= nil then
      out[#out + 1] = { name = name, label = type(entry.DisplayName) == "string" and (entry.DisplayName .. "  ·  " .. name) or name, rarity = entry.Rarity or "Common" }
    end
  end
  table.sort(out, function(a, b)
    local ra, rb = RARITY[a.rarity] or 9, RARITY[b.rarity] or 9
    if ra ~= rb then return ra < rb end
    return a.name < b.name
  end)
  return out
end

-- dress a gun's mesh in a skin (the shop's own way); returns what to undo.
-- Measured 2026-10-22: the shop puts the AUG's Shadow 0.05 studs from the gun; held with a
-- WeldConstraint it sat 6.6 studs off the equipped gun (a constraint keeps the gap it first sees,
-- and a gun in the bag is not where the hand puts it). A Weld carries the offset itself: right
-- wherever and whenever the gun is.
local function dress(base, entry, parent)
  local undo = { base = base, texture = base:IsA("MeshPart") and base.TextureID or nil, alpha = base.Transparency }
  local offset = typeof(entry.CFrame) == "CFrame" and entry.CFrame or CFrame.new()
  if type(entry.TextureID) == "string" then
    if base:IsA("MeshPart") then
      base.TextureID = entry.TextureID
    else
      local mesh = base:FindFirstChildOfClass("SpecialMesh")
      if mesh then undo.mesh, undo.meshTexture = mesh, mesh.TextureId; mesh.TextureId = entry.TextureID end
    end
    undo.want = entry.TextureID
  elseif typeof(entry.TextureID) == "Instance" then
    local copy = entry.TextureID:Clone()
    local all = copy:GetDescendants()
    table.insert(all, copy)
    local root = copy:IsA("BasePart") and copy or (copy:IsA("Model") and (copy.PrimaryPart or copy:FindFirstChildWhichIsA("BasePart", true))) or nil
    if not root then copy:Destroy(); return undo end
    -- every other part keeps its place against the root; the skin's own joints go (they are rebuilt)
    local rel, visible = {}, false
    for _, part in ipairs(all) do
      if part:IsA("BasePart") then
        if part ~= root then rel[part] = root.CFrame:ToObjectSpace(part.CFrame) end
        part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.Massless = false, false, false, false, true
        if part.Transparency < 1 then visible = true end
      elseif part:IsA("LuaSourceContainer") or part:IsA("JointInstance") or part:IsA("WeldConstraint") then
        part:Destroy()
      end
    end
    -- (a skin the game ships all see-through, the RPG's Paper: it was picked to be seen)
    if not visible then root.Transparency = 0 end
    root.CFrame = base.CFrame * offset
    local weld = Instance.new("Weld")
    weld.Part0, weld.Part1, weld.C0 = base, root, offset
    weld.Parent = root
    for part, at in pairs(rel) do
      part.CFrame = root.CFrame * at
      local hold = Instance.new("Weld")
      hold.Part0, hold.Part1, hold.C0 = root, part, at
      hold.Parent = part
    end
    copy.Name = "BasedSkin"
    copy.Parent = parent
    base.Transparency = 1
    undo.clone = copy
  end
  return undo
end
local function undress(undo)
  if not undo then return end
  if undo.clone then undo.clone:Destroy() end
  if undo.mesh and undo.mesh.Parent then undo.mesh.TextureId = undo.meshTexture end
  if undo.base and undo.base.Parent then
    if undo.texture and undo.base:IsA("MeshPart") then undo.base.TextureID = undo.texture end
    undo.base.Transparency = undo.alpha
  end
end
skins.dress, skins.undress = dress, undress

local function start()
  local LP = B.LP
  Config.define("dahood.skinsOn", true)
  Config.define("dahood.skins", {})
  Config.define("dahood.skinGun", "[Double-Barrel SG]")
  local function chosen(gun) local map = Config.get("dahood.skins"); return type(map) == "table" and map[gun] or nil end
  skins.chosen = chosen
  local function revert(tool)
    local state = skins.applied[tool]
    if not state then return end
    skins.applied[tool] = nil
    for _, link in ipairs(state.links or {}) do link:Disconnect() end
    undress(state.undo)
    local handle = tool:FindFirstChild("Handle")
    if handle and state.attr ~= false then pcall(function() handle:SetAttribute("SkinName", state.attr) end) end
  end
  local function apply(tool)
    if not (tool and tool:IsA("Tool")) or NOT_GUNS[tool.Name] then return end
    local data = load()
    local want = Config.get("dahood.skinsOn") and chosen(tool.Name) or nil
    local state = skins.applied[tool]
    if (state and state.skin) == want then return end
    revert(tool)
    local entry = want and data and data[tool.Name] and data[tool.Name][want]
    local base = tool:FindFirstChild("Default")
    if not (entry and base and base:IsA("BasePart")) then return end
    local handle = tool:FindFirstChild("Handle")
    local was = handle and handle:GetAttribute("SkinName")
    local state = { skin = want, undo = dress(base, entry, tool), attr = handle and was or false, links = {} }
    skins.applied[tool] = state
    -- (the game's shot effects read this: the skin's muzzle flash, on this screen)
    if handle then handle:SetAttribute("SkinName", want) end
    -- whatever the game writes back over the skin (a gun handed out again, an equip) is put back
    local function hold()
      if skins.applied[tool] ~= state or not base.Parent then return end
      local undo = state.undo
      if undo.want and base:IsA("MeshPart") and base.TextureID ~= undo.want then base.TextureID = undo.want end
      if undo.clone and base.Transparency ~= 1 then base.Transparency = 1 end
      if undo.clone and not undo.clone.Parent then
        local fresh = dress(base, entry, tool)
        fresh.alpha, fresh.texture = undo.alpha, undo.texture
        state.undo = fresh
      end
      if handle and handle.Parent and handle:GetAttribute("SkinName") ~= want then handle:SetAttribute("SkinName", want) end
    end
    if base:IsA("MeshPart") then state.links[#state.links + 1] = base:GetPropertyChangedSignal("TextureID"):Connect(hold) end
    state.links[#state.links + 1] = base:GetPropertyChangedSignal("Transparency"):Connect(hold)
    state.links[#state.links + 1] = tool.Equipped:Connect(function() task.delay(0.15, hold) end)
  end
  skins.apply = apply
  local function sweep()
    for tool in pairs(skins.applied) do
      if not tool.Parent then skins.applied[tool] = nil end
    end
    local me = B.character()
    for _, holder in ipairs({ me, LP:FindFirstChildOfClass("Backpack") }) do
      for _, tool in ipairs(holder and holder:GetChildren() or {}) do
        if tool:IsA("Tool") then B.try("dahood.skin", apply, tool) end
      end
    end
  end
  skins.sweep = sweep
  -- every gun that turns up in the hand or the bag, now and in every life to come
  local function watch(holder)
    if not holder then return end
    B.connect(holder.ChildAdded, function(child) if child:IsA("Tool") then task.defer(function() B.try("dahood.skin", apply, child) end) end end, "dahood.skins.watch")
  end
  watch(LP:FindFirstChildOfClass("Backpack"))
  watch(LP.Character)
  B.connect(LP.CharacterAdded, function(character)
    watch(character)
    task.defer(function() watch(LP:FindFirstChildOfClass("Backpack")); sweep() end)
  end, "dahood.skins.char")
  Config.on("dahood.skins", function() sweep(); skins.changed:fire() end)
  Config.on("dahood.skinsOn", function() sweep(); skins.changed:fire() end)
  B.onUnload:connect(function()
    for tool in pairs(table.clone(skins.applied)) do pcall(revert, tool) end
  end)
  task.defer(sweep)
end

-- ---------------------------------------------------------------- the tab
local function choose(gun, name)
  local map = table.clone(Config.get("dahood.skins") or {})
  map[gun] = name
  Config.set("dahood.skins", map)
end
-- small pieces drawn in the look the tab is in (Window.kit): BASED, Unnamed or Novoline
local function frame(parent, props)
  local f = Instance.new("Frame")
  f.BorderSizePixel, f.BackgroundTransparency = 0, 1
  for key, value in pairs(props or {}) do f[key] = value end
  f.Parent = parent
  return f
end
local function hitbox(parent, props)
  local b = Instance.new("TextButton")
  b.Text, b.AutoButtonColor, b.BackgroundTransparency, b.BorderSizePixel, b.Size, b.ZIndex = "", false, 1, 0, UDim2.fromScale(1, 1), 8
  for key, value in pairs(props or {}) do b[key] = value end
  b.Parent = parent
  return b
end
-- the live picture: the gun turning on a stand, in the skin picked (or the one under the pointer)
local function preview(holder)
  local kit = Window.kit(holder)
  local square = kit.look == "unnamed"
  local stage = frame(holder, { Name = "Stage", Size = UDim2.new(1, 0, 1, -6), ClipsDescendants = true })
  kit.fill(stage, "field")
  if square then kit.outline(stage) else kit.corner(stage, kit.small) end
  local view = Instance.new("ViewportFrame")
  view.Name, view.Size, view.BackgroundTransparency = "Gun", UDim2.fromScale(1, 1), 1
  view.Ambient, view.LightColor, view.LightDirection = Color3.fromRGB(170, 170, 180), Color3.new(1, 1, 1), Vector3.new(-0.5, -1, -0.7)
  view.Parent = stage
  local camera = Instance.new("Camera")
  camera.FieldOfView = 26
  camera.Parent = view
  view.CurrentCamera = camera
  local title = kit.text(stage, "", { Position = UDim2.fromOffset(12, 10), Size = UDim2.new(1, -24, 0, 18), ZIndex = 3 }, true, kit.size + 2)
  local sub = kit.text(stage, "", { Position = UDim2.fromOffset(12, 30), Size = UDim2.new(1, -24, 0, 14), ZIndex = 3 }, false, kit.size - 1)
  kit.paint(sub, "TextColor3", "dim")
  local hint = kit.text(stage, "drag to turn", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.fromOffset(160, 14),
    TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 3 }, false, kit.size - 3)
  kit.paint(hint, "TextColor3", "faint")
  local model, radius = nil, 2
  local shown = nil
  local function build()
    local skins = DH.skins
    local gun = Config.get("dahood.skinGun")
    local name = skins.hover or skins.chosen and skins.chosen(gun) or nil
    local key = tostring(gun) .. "/" .. tostring(name)
    if key == shown then return end
    shown = key
    if model then model:Destroy(); model = nil end
    local data = skins.data
    local folder = S.ReplicatedStorage:FindFirstChild("SkinModules")
    local source = folder and folder:FindFirstChild("GunModels") and folder.GunModels:FindFirstChild(gun)
    if not source then title.Text = tostring(gun); sub.Text = "No model for this gun."; return end
    local copy = source:Clone()
    local holderModel = Instance.new("Model")
    copy.Parent = holderModel
    local base = copy:IsA("Model") and (copy.PrimaryPart or copy:FindFirstChildWhichIsA("BasePart", true)) or copy
    for _, part in ipairs(holderModel:GetDescendants()) do
      if part:IsA("LuaSourceContainer") then part:Destroy() end
    end
    local entry = name and data and data[gun] and data[gun][name]
    if entry and base then skins.dress(base, entry, holderModel) end
    -- (in a ViewportFrame nothing moves by itself: every part is put where its weld says, then held)
    for _, part in ipairs(holderModel:GetDescendants()) do
      if part:IsA("Weld") and part.Part0 and part.Part1 then part.Part1.CFrame = part.Part0.CFrame * part.C0 * part.C1:Inverse() end
    end
    for _, part in ipairs(holderModel:GetDescendants()) do
      if part:IsA("BasePart") then part.Anchored = true end
    end
    holderModel.Parent = view
    local cf, size = holderModel:GetBoundingBox()
    radius = math.max(size.Magnitude * 0.5, 0.5)
    holderModel:PivotTo(holderModel:GetPivot() * (cf:Inverse() * holderModel:GetPivot()):Inverse())
    model = holderModel
    title.Text = name and (entry and type(entry.DisplayName) == "string" and entry.DisplayName or name) or "Default"
    sub.Text = gun .. (entry and ("  ·  " .. tostring(entry.Rarity or "")) or "")
    if entry and TINT[entry.Rarity] then
      if kit.look == "arbix" or kit.look == "RYZEN" then Theme.unbind(title, "TextColor3") end
      title.TextColor3 = TINT[entry.Rarity]
    else
      kit.paint(title, "TextColor3", "text")
    end
  end
  local yaw, spin, idle, dragging, lastX = 0.6, 0, 0, false, nil
  local grab = hitbox(stage, { ZIndex = 5 })
  UI.drag(grab, function(point) dragging = true; lastX = point.X; hint.Visible = false end, function(point)
    local dx = point.X - lastX
    lastX = point.X
    yaw -= dx * 0.012
    spin = -dx * 0.012 / math.max(Motion.dt or 1 / 60, 1 / 240)
  end, function() dragging = false; idle = 0 end)
  local job
  job = Motion.every(function(dt)
    if not stage.Parent then job.cancel(); return end
    if not Window.showing("dahood.skins") then return end
    build()
    if not dragging then
      spin *= math.exp(-dt * 3)
      idle += dt
      yaw += spin * dt + (idle > 1.2 and 0.5 * dt or 0)
    end
    if model then
      local centre = model:GetPivot().Position
      camera.CFrame = CFrame.lookAt(centre + Vector3.new(math.sin(yaw), 0.32, math.cos(yaw)).Unit * (radius * 4.4 + 0.5), centre)
    end
  end, nil, "dahood.skins.preview")
end
-- the list of one gun's skins: search, rarity colours, a mark on the one worn, hover to preview
local function picker(holder)
  local kit = Window.kit(holder)
  local square = kit.look == "unnamed"
  local field = frame(holder, { Name = "Search", Size = UDim2.new(1, -96, 0, 30) })
  kit.fill(field, "field")
  if square then kit.outline(field) else kit.corner(field, kit.small) end
  local box = kit.entry(field, kit.size)
  box.Position, box.Size = UDim2.fromOffset(10, 0), UDim2.new(1, -20, 1, 0)
  box.PlaceholderText, box.Text = "Search skins", ""
  local clear = frame(holder, { Name = "Default", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(88, 30) })
  kit.fill(clear, "field")
  if square then kit.outline(clear) else kit.corner(clear, 15) end
  kit.text(clear, "Default", { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center }, true, kit.size - 1)
  hitbox(clear).Activated:Connect(B.safe("dahood.skins.default", function() UI.sfx("click", 0.6); choose(Config.get("dahood.skinGun"), nil) end))
  local area = frame(holder, { Name = "List", Size = UDim2.new(1, 0, 1, -38), Position = UDim2.fromOffset(0, 38), ClipsDescendants = true })
  local scroller = Instance.new("ScrollingFrame")
  scroller.BackgroundTransparency, scroller.BorderSizePixel = 1, 0
  scroller.Size, scroller.CanvasSize, scroller.AutomaticCanvasSize = UDim2.fromScale(1, 1), UDim2.new(), Enum.AutomaticSize.Y
  scroller.ScrollBarThickness, scroller.ScrollingDirection = 3, Enum.ScrollingDirection.Y
  kit.paint(scroller, "ScrollBarImageColor3", "accent")
  scroller.Parent = area
  local layout = Instance.new("UIListLayout"); layout.Padding = UDim.new(0, 2); layout.SortOrder = Enum.SortOrder.LayoutOrder; layout.Parent = scroller
  local function rebuild()
    for _, child in ipairs(scroller:GetChildren()) do if child:IsA("GuiObject") then child:Destroy() end end
    local gun = Config.get("dahood.skinGun")
    local query = string.lower(box.Text or "")
    local worn = DH.skins.chosen and DH.skins.chosen(gun)
    for index, skin in ipairs(DH.skins.list(gun)) do
      if query == "" or string.find(string.lower(skin.label), query, 1, true) or string.find(string.lower(skin.rarity), query, 1, true) then
        local row = frame(scroller, { Name = skin.name, Size = UDim2.new(1, -6, 0, square and 22 or 30), LayoutOrder = index })
        if not square then kit.corner(row, 8) end
        if skin.name == worn then kit.fill(row, "field") end
        frame(row, { Size = UDim2.fromOffset(3, square and 14 or 18), Position = UDim2.new(0, 6, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), BackgroundTransparency = 0,
          BackgroundColor3 = TINT[skin.rarity] or TINT.Common })
        kit.text(row, skin.label, { Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -100, 1, 0), TextTruncate = Enum.TextTruncate.AtEnd }, false, kit.size)
        local tag = kit.text(row, skin.name == worn and "WORN" or string.upper(skin.rarity), { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 0),
          Size = UDim2.new(0, 80, 1, 0), TextXAlignment = Enum.TextXAlignment.Right }, true, kit.size - 3)
        kit.paint(tag, "TextColor3", skin.name == worn and "accent" or "faint")
        local button = hitbox(row)
        button.MouseEnter:Connect(function()
          DH.skins.hover = skin.name
          kit.fill(row, "hover")
        end)
        button.MouseLeave:Connect(function()
          if DH.skins.hover == skin.name then DH.skins.hover = nil end
          if skin.name == worn then kit.fill(row, "field") else kit.clear(row) end
        end)
        button.Activated:Connect(B.safe("dahood.skins.pick", function() UI.sfx("click", 0.6); choose(gun, skin.name ~= worn and skin.name or nil) end))
      end
    end
  end
  box:GetPropertyChangedSignal("Text"):Connect(function() if scroller.Parent then rebuild() end end)
  DH.skins.changed:connect(function() if scroller.Parent then rebuild() end end)
  Config.on("dahood.skinGun", function() if scroller.Parent then rebuild() end end)
  rebuild()
end

local function page(hub)
  hub:page({ id = "skins", title = "Skins", icon = "swatch-book", build = function(tab)
    local guns = {}
    for _, gun in ipairs(DH.skins.guns) do guns[#guns + 1] = { gun, gun } end
    if #guns == 0 then guns[1] = { "[Double-Barrel SG]", "[Double-Barrel SG]" } end
    local list = tab:section({ title = "Skin changer", icon = "swatch-book", column = 1, weight = 7, desc = "Every skin in the game. Only you see it." })
    list:toggle({ id = "dahood.skinsOn", label = "Skins on", desc = "Puts the skins you pick on your guns.", default = true })
    list:dropdown({ id = "dahood.skinGun", label = "Gun", options = guns, default = "[Double-Barrel SG]" })
    list:custom({ height = 420, name = "Skins", build = picker })
    local look = tab:section({ title = "Preview", icon = "rotate-3d", column = 2, weight = 5 })
    look:custom({ height = 340, name = "Preview", build = preview })
    look:button({ label = "Clear every gun", text = "Clear", style = "danger", bindable = false, run = function() Config.set("dahood.skins", {}) end })
  end })
end

-- (the game's list of skins is waited for on a thread of its own: a game without it would hold every tab back)
DH.parts[#DH.parts + 1] = { id = "skins", start = function() task.spawn(function() load(true); B.try("dahood.skins.start", start) end) end, page = page }
end
do -- dahood_social.lua
-- ============================================================================
--  Da Hood     chat that can be read, and emotes kept by their ids
--
--  Read on the live game (2026-10-12, version 3267): chat here is Roblox's
--  TextChatService with its window switched off (ChatWindowConfiguration.Enabled
--  is false; the bar to type in is left on). So nothing anyone says is listed
--  anywhere. Two ways to read it, both this client's own: the window switched
--  back on, and a log of every message this client is sent, on screen and in
--  the tab. A whisper between two other players is never sent to a third
--  client: no script can show those.
--
--  An emote is an animation played on the player's own character, which the
--  game sends on to everyone like any other. One bought in the catalogue is an
--  asset that holds the animation; its id is turned into the animation's.
-- ============================================================================
local B = B or ...
local S, util, Motion, UI, Config, Window, Controls = B.S, B.util, B.Motion, B.UI, B.Config, B.Window, B.Controls
local DH = B.DaHood

local KEPT = 120             -- messages kept for the tab
local SHOWN = 8              -- lines of the log on screen at once
local SLOTS = 8              -- emotes that have a button (and so can have a key)

local social = { messages = {}, heard = 0, emotes = {}, playing = nil, SLOTS = SLOTS }
DH.social = social

local function start()
  local api = DH.api
  local LP = B.LP
  local O
  local map = {}
  for id, default in pairs({ chatWindow = false, chatLog = false, chatStay = 12, emoteLoop = true, emoteStop = true, emoteSpeed = 100 }) do
    Config.define("dahood." .. id, default)
    map[id] = "dahood." .. id
  end
  Config.define("dahood.emotes", {})
  O = Config.mirror(map)
  social.options = O
  -- (an emote's key is lit in the key list for as long as that emote plays)
  for index = 1, SLOTS do
    Config.actionState("dahood.emote" .. index, function() return social.playing ~= nil and social.playing.slot == index end)
  end

  -- ---------------------------------------------------------------- chat
  local onMessage = B.Signal.new()
  social.onMessage = onMessage
  local logFrame = UI.frame(api.gui, { Name = "ChatLog", AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 14, 1, -150), Size = UDim2.fromOffset(460, 0),
    AutomaticSize = Enum.AutomaticSize.Y, Visible = false })
  UI.list(logFrame, "y", 2)
  local order = 0
  local function line(who, text, tint)
    if not O.chatLog then return end
    order += 1
    local row = UI.frame(logFrame, { Name = "Said", Size = UDim2.fromOffset(0, 18), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = order,
      BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.5 })
    local label = UI.new("TextLabel", { Name = "Text", BackgroundTransparency = 1, Position = UDim2.fromOffset(7, 0), Size = UDim2.fromOffset(0, 18), AutomaticSize = Enum.AutomaticSize.X,
      FontFace = B.F.text500, TextSize = 12, RichText = false, Text = who .. ":  " .. text .. "   ", TextColor3 = tint or Color3.new(1, 1, 1),
      TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
    local rows = {}
    for _, child in ipairs(logFrame:GetChildren()) do
      if child:IsA("Frame") then rows[#rows + 1] = child end
    end
    table.sort(rows, function(a, b) return a.LayoutOrder < b.LayoutOrder end)
    for index = 1, #rows - SHOWN do rows[index]:Destroy() end
    task.delay(math.max(O.chatStay, 2), function()
      if not (B.alive and row.Parent) then return end
      Motion.tween(0.5, Motion.ease.linear, function(p)
        if row.Parent then row.BackgroundTransparency = 0.5 + 0.5 * p; label.TextTransparency = p end
      end, function() if row.Parent then row:Destroy() end end)
    end)
  end
  local function heard(who, text, userId)
    if type(text) ~= "string" or text == "" then return end
    social.heard += 1
    local messages = social.messages
    messages[#messages + 1] = { who = who, text = text, at = os.clock(), userId = userId }
    if #messages > KEPT then table.remove(messages, 1) end
    line(who, text, userId == LP.UserId and Color3.fromRGB(170, 200, 255) or nil)
    onMessage:fire()
  end
  social.heardFrom = heard
  local chat = S.TextChatService
  local ok = pcall(function()
    B.connect(chat.MessageReceived, function(message)
      -- (the same message is told twice when it is one's own: once as it is sent, once as the server has it)
      if message.Status ~= Enum.TextChatMessageStatus.Success and message.Status ~= Enum.TextChatMessageStatus.Unknown then return end
      local source = message.TextSource
      local who = "System"
      local userId
      if source then
        userId = source.UserId
        local player = S.Players:GetPlayerByUserId(userId)
        who = player and player.DisplayName or source.Name
      end
      heard(who, message.Text, userId)
    end, "dahood.chat")
  end)
  social.listening = ok
  -- the window itself: the game switches it off, and this switches it back on for as long as it is asked for
  local windowWas
  local function windowConfig() return chat:FindFirstChildOfClass("ChatWindowConfiguration") end
  local function tendWindow()
    local config = windowConfig()
    if not config then return end
    if O.chatWindow then
      if windowWas == nil then windowWas = config.Enabled end
      if not config.Enabled then config.Enabled = true end
    elseif windowWas ~= nil then
      config.Enabled = windowWas
      windowWas = nil
    end
  end
  Motion.every(tendWindow, 1, "dahood.chatwindow")
  Config.on("dahood.chatWindow", function() task.defer(tendWindow) end)
  Config.on("dahood.chatLog", function(on) logFrame.Visible = on == true end, true)
  B.onUnload:connect(function()
    local config = windowConfig()
    if config and windowWas ~= nil then config.Enabled = windowWas end
  end)

  -- ---------------------------------------------------------------- emotes
  local resolved = {}
  -- the id of the animation an id stands for: its own, or the one inside a catalogue emote
  local function animationOf(id)
    id = tostring(id)
    if resolved[id] then return resolved[id] end
    local found
    if type(game.GetObjects) == "function" then
      local got, objects = pcall(function() return game:GetObjects("rbxassetid://" .. id) end)
      if got and type(objects) == "table" then
        for _, object in ipairs(objects) do
          local animation = object:IsA("Animation") and object or object:FindFirstChildWhichIsA("Animation", true)
          if animation and animation.AnimationId ~= "" then found = animation.AnimationId; break end
        end
      end
    end
    resolved[id] = found or ("rbxassetid://" .. id)
    return resolved[id]
  end
  local function stop()
    local playing = social.playing
    social.playing = nil
    if playing then
      pcall(function() playing.track:Stop(0.2) end)
      pcall(function() playing.track:Destroy() end)
    end
  end
  social.stop = stop
  -- play one by its place in the list, or by its id
  function social.play(which)
    local saved = Config.get("dahood.emotes")
    -- (a small whole number is a place in the list; anything else is an id. An empty place is
    -- nothing to play: found by the spec, it was taken for the id 5 and asked of the game.)
    local emote
    if type(which) == "number" and which >= 1 and which <= 64 and which % 1 == 0 then
      emote = saved[which]
    else
      emote = { id = which, name = tostring(which) }
    end
    if not emote then return false, "Nothing is saved there." end
    local id = string.match(tostring(emote.id), "%d+")
    if not id then return false, "That is not an id." end
    local humanoid = B.humanoid()
    local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
    if not animator or humanoid.Health <= 0 then return false, "You have no body just now." end
    -- the same one again stops it
    if social.playing and social.playing.id == id then stop(); return true end
    stop()
    local animation = Instance.new("Animation")
    animation.AnimationId = animationOf(id)
    local made, track = pcall(function() return animator:LoadAnimation(animation) end)
    if not made or not track then return false, "The game would not load that animation." end
    track.Priority = Enum.AnimationPriority.Action
    track.Looped = O.emoteLoop
    track:Play(0.15, 1, math.clamp(O.emoteSpeed / 100, 0.1, 4))
    social.playing = { id = id, track = track, name = emote.name, at = os.clock(), slot = type(which) == "number" and which or nil }
    return true
  end
  -- walking off ends it, if that is asked for; so does a new body
  B.connect(S.RunService.Heartbeat, function()
    local playing = social.playing
    if not playing then return end
    local humanoid = B.humanoid()
    if not humanoid or humanoid.Health <= 0 then stop(); return end
    if O.emoteStop and os.clock() - playing.at > 0.25 and humanoid.MoveDirection.Magnitude > 0.1 then stop(); return end
    if not O.emoteLoop and not playing.track.IsPlaying and os.clock() - playing.at > 0.4 then stop() end
  end, "dahood.emote")
  function social.save(name, id)
    id = string.match(tostring(id or ""), "%d+")
    if not id then return false, "Type the number of an emote or an animation." end
    name = string.gsub(tostring(name or ""), "^%s+", "")
    name = string.gsub(name, "%s+$", "")
    if name == "" then name = "Emote " .. id end
    local saved = table.clone(Config.get("dahood.emotes"))
    for _, emote in ipairs(saved) do
      if tostring(emote.id) == id then emote.name = name; Config.set("dahood.emotes", saved); return true end
    end
    saved[#saved + 1] = { name = string.sub(name, 1, 24), id = id }
    Config.set("dahood.emotes", saved)
    return true
  end
  function social.remove(index)
    local saved = table.clone(Config.get("dahood.emotes"))
    if not saved[index] then return end
    table.remove(saved, index)
    Config.set("dahood.emotes", saved)
  end
  B.onUnload:connect(stop)
end

local function page(hub)
  hub:page({ id = "social", title = "Social", icon = "message-circle", build = function(page)
    local social = B.DaHood.social
    local chat = page:section({ title = "Chat", icon = "message-circle", desc = "The game hides the chat window. These bring it back." })
    chat:toggle({ id = "dahood.chatWindow", label = "Chat window", desc = "Roblox's own window, switched back on.", default = false })
    chat:toggle({ id = "dahood.chatLog", label = "Chat log", desc = "Every message you are sent, bottom left.", default = false, children = function(sub)
      sub:slider({ id = "dahood.chatStay", label = "A line stays for", min = 3, max = 60, step = 1, default = 12, suffix = " s" })
    end })
    local last = chat:note({ icon = "info", text = "Whispers between other players never reach you: nothing can show those." })
    Motion.every(function()
      if not (last.frame.Parent and Window.anyOpen()) then return end
      local messages = social.messages
      if #messages == 0 then return end
      local lines = {}
      for index = math.max(1, #messages - 5), #messages do lines[#lines + 1] = messages[index].who .. ": " .. string.sub(messages[index].text, 1, 70) end
      last.set(table.concat(lines, "\n"))
    end, 2, "dahood.chat.last")

    local moves = page:section({ title = "Emotes", icon = "music", desc = "Save an emote or animation by its id, then play it." })
    local nameBox = moves:input({ label = "Name", placeholder = "Griddy", width = 170 })
    local idBox = moves:input({ label = "Emote or animation id", placeholder = "3360689775", width = 170 })
    moves:button({ label = "Save it", text = "Save", bindable = false, run = function()
      local ok, why = social.save(nameBox.box.Text, idBox.box.Text)
      if ok then
        nameBox.box.Text, idBox.box.Text = "", ""
        Window.toast({ title = "Emote saved", icon = "circle-check", tone = "ok", time = 2 })
      else
        Window.toast({ title = "Not saved", text = why, icon = "triangle-alert", tone = "warn" })
      end
    end })
    moves:toggle({ id = "dahood.emoteLoop", label = "Loop emote", desc = "Off: once through.", default = true })
    moves:toggle({ id = "dahood.emoteStop", label = "Stop on walk", default = true })
    moves:slider({ id = "dahood.emoteSpeed", label = "Speed", min = 10, max = 300, step = 5, default = 100, suffix = "%" })
    moves:button({ id = "dahood.emoteStopNow", label = "Stop emote", text = "Stop", run = function() social.stop() end })

    -- one button for each of the first few saved: a button can have a key
    local slots = page:section({ title = "Your emotes", icon = "star", desc = "Right-click one to give it a key." })
    local buttons = {}
    for index = 1, social.SLOTS do
      buttons[index] = slots:button({ id = "dahood.emote" .. index, label = "Empty", text = "Play", run = function()
        local ok, why = social.play(index)
        if not ok then Window.toast({ title = "Not played", text = why, icon = "triangle-alert", tone = "warn" }) end
      end })
    end
    slots:custom({ name = "Saved", build = function(frame)
      local list = UI.frame(frame, { Name = "List", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
      UI.list(list, "y", 0)
      local function rebuild()
        for _, child in ipairs(list:GetChildren()) do
          if child:IsA("Frame") then child:Destroy() end
        end
        local saved = Config.get("dahood.emotes")
        for index, button in ipairs(buttons) do
          local emote = saved[index]
          local label = button.row and button.row.label
          if label then label.Text = emote and (index .. "  ·  " .. emote.name) or (index .. "  ·  empty") end
          -- (and what the list of keys calls it)
          local bindable = Controls.bindables["dahood.emote" .. index]
          if bindable then bindable.label = emote and ("Emote: " .. emote.name) or ("Emote " .. index) end
        end
        for index, emote in ipairs(saved) do
          local row = UI.frame(list, { Name = "Emote", Size = UDim2.new(1, 0, 0, 34), LayoutOrder = index })
          UI.text(row, emote.name, "label", "ink", { Position = UDim2.new(0, 14, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), TextSize = 13 })
          UI.text(row, tostring(emote.id), "mono", "faint", { Position = UDim2.new(1, -164, 0.5, 0), AnchorPoint = Vector2.new(1, 0.5), TextSize = 11 })
          local play = Controls.pillButton(row, "Play", nil, function() social.play(index) end)
          play.AnchorPoint, play.Position = Vector2.new(1, 0.5), UDim2.new(1, -96, 0.5, 0)
          local remove = Controls.pillButton(row, "Remove", nil, function() social.remove(index) end)
          remove.Name = "Remove"
          remove.AnchorPoint, remove.Position = Vector2.new(1, 0.5), UDim2.new(1, -14, 0.5, 0)
        end
      end
      Config.on("dahood.emotes", function() if list.Parent then rebuild() end end)
      rebuild()
    end })
  end })
end

DH.parts[#DH.parts + 1] = { id = "social", start = start, page = page }
end
do -- dahood_supply.lua
-- ============================================================================
--  Da Hood     supplies: armour, fire armour, a mask, food, ammo and reloads,
--              bought and used by themselves
--
--  A buy is a quick errand: the body is put over the pad, held there until the
--  server has it there, the pad is clicked, and the body goes back where it
--  stood. Only while nothing else here has the body (the ragebot buys its own,
--  the void and the cash round are left alone).
--
--  Measured on the live server (2026-10-21, version 3275, two accounts):
--    * A pad bought at clicks 0.13 s apart every time (10 of 10), 0.12 s apart
--      8 of 10, 0.10 s apart every other one: the server takes one about every
--      0.125 s. The old gap was 0.25 s: ammo now comes in at twice the rate.
--    * A mask bought is a "[Mask]" tool and BodyEffects.Mask holds which one.
--      In the hand and used, it is worn 0.25 s later (In-gameMask on the
--      body) and stays on when the tool goes back to the bag.
--    * A taco in the hand and used heals 11.8 a bite; a bite counts about
--      every 1.45 s (one 0.75 s after the last did nothing). The taco is kept.
--    * Armour: [Medium Armor] $1,126, [High-Medium Armor] $3,377 (130),
--      [Fire Armor] $4,501. Masks $28 to $68. Food $2 to $14.
-- ============================================================================
local B = B or ...
local S, Config, Window = B.S, B.Config, B.Window
local DH = B.DaHood

local CLICK_GAP = 0.135      -- s between clicks on one pad (the server takes one each 0.125 s)
local SETTLE = 0.05          -- s on top of the lag before the first click counts (arrived: 0.17 s and after bought)
local ANSWER = 0.7           -- s to wait for a purchase to show before clicking again
local BITE = 1.48            -- s between bites of food
local MASKS = { "Surgeon", "Ninja", "Hockey", "Skull", "Paintball", "Pumpkin", "Riot", "Breathing" }
local FOODS = { "Taco", "Pizza", "Hamburger", "Chicken", "Donut", "Lettuce", "Popcorn", "HotDog", "Meat", "IceCream", "Popsicle" }

local supply = { runs = 0, bought = 0, last = nil, busy = false }
DH.supply = supply

local function start()
  local api = DH.api
  local LP = B.LP
  local O
  local map = {}
  for id, default in pairs({ autoArmor2 = false, armorKind = "high", armorAt = 100, fireArmor = false, autoMask = false, maskKind = "Surgeon",
    autoHeal = false, healBelow = 70, healFood = "Taco", autoAmmo2 = false, ammoBoxes = 4, autoReload = false }) do
    Config.define("dahood." .. id, default)
    map[id] = "dahood." .. id
  end
  O = Config.mirror(map)
  supply.options = O

  local failedAt = {}            -- item -> when it last could not be bought (waited out before trying again)
  local function effects() return api.effectsOf(B.character()) end
  local function value(name)
    local e = effects()
    local v = e and e:FindFirstChild(name)
    return v and v.Value
  end
  -- the body is ours to take to the shop: standing, loaded, and nothing else here moving it
  local function free()
    if supply.busy or api.moving() or DH.job then return false end
    local me, root, humanoid = B.character(), B.root(), B.humanoid()
    if not (me and root and humanoid) or humanoid.Health <= 0 or not me:FindFirstChild("FULLY_LOADED_CHAR") then return false end
    if api.flagOf(effects(), "K.O") or api.flagOf(effects(), "Dead") or root.Anchored then return false end
    local flight = B.Flight
    if flight and (flight.state == "flying" or flight.state == "landing" or flight.state == "charging") then return false end
    return true
  end
  supply.free = free
  local function padFor(item)
    if failedAt[item] and os.clock() - failedAt[item] < 8 then return nil end
    local root = B.root()
    local pad = DH.findPad(item, root and root.Position)
    if not pad then return nil end
    local price = tonumber(string.match(pad.Name, "%$(%d+)")) or math.huge
    if price > api.cash() then return nil end
    return pad
  end
  -- One errand: each { pad, done = fn, count = n } bought in turn, then back where the body stood.
  -- `count` clicks a pad that many times, one each CLICK_GAP (ammo); else it is clicked until done.
  local function errand(list, why)
    if #list == 0 or not free() then return false end
    if not api.arm() then return false end
    supply.busy, DH.errand = true, true
    supply.runs += 1
    supply.last = why
    api.setStatus("buying: " .. why)
    local ok = true
    for _, job in ipairs(list) do
      local head, detector = job.pad:FindFirstChild("Head"), job.pad:FindFirstChildOfClass("ClickDetector")
      if head and detector and B.alive then
        api.pin("spot", head.Position + Vector3.new(0, 4, 0))
        local arrived = os.clock()
        while B.alive and os.clock() - arrived < api.lag() + SETTLE do task.wait() end
        if job.count then
          for _ = 1, job.count do
            fireclickdetector(detector)
            supply.bought += 1
            local clicked = os.clock()
            while os.clock() - clicked < CLICK_GAP do task.wait() end
          end
          local waited = os.clock()
          while os.clock() - waited < ANSWER and not job.done() do task.wait() end
        else
          local got = false
          for _ = 1, 4 do
            fireclickdetector(detector)
            local clicked = os.clock()
            while os.clock() - clicked < ANSWER do
              if job.done() then got = true; break end
              task.wait()
            end
            if got then break end
          end
          if got then supply.bought += 1 else ok = false; failedAt[job.item] = os.clock() end
        end
      end
    end
    supply.busy, DH.errand = false, false
    api.release()
    return ok
  end
  supply.errand = errand

  -- ---------------------------------------------------------------- armour
  local function armourJob()
    local item = O.armorKind == "medium" and "[Medium Armor]" or "[High-Medium Armor]"
    local pad = padFor(item)
    if not pad then return nil end
    local before = api.armorOf(B.character())
    return { pad = pad, item = item, done = function() return api.armorOf(B.character()) > before end }
  end
  local function fireJob()
    local pad = padFor("[Fire Armor]")
    if not pad then return nil end
    local before = tonumber(value("FireArmor")) or 0
    return { pad = pad, item = "[Fire Armor]", done = function() return (tonumber(value("FireArmor")) or 0) > before end }
  end
  -- ---------------------------------------------------------------- the mask
  local function maskItem() return "[" .. tostring(O.maskKind) .. " Mask]" end
  local function maskTool()
    local me = B.character()
    return (me and me:FindFirstChild("[Mask]")) or LP.Backpack:FindFirstChild("[Mask]")
  end
  local function wearing() local me = B.character(); return me ~= nil and me:FindFirstChild("In-gameMask") ~= nil end
  -- The tool turns the mask on and off (measured: with one on, a use took it off and the next put
  -- the newly bought kind on). So a new kind is worn by two uses, an old one kept by none.
  local worn = { character = nil, kind = nil }
  local function use(tool, me)
    pcall(function() tool:Activate() end)
    task.wait(0.05)
    pcall(function() tool:Deactivate() end)
    local began, was = os.clock(), wearing()
    while os.clock() - began < 0.8 and wearing() == was do task.wait() end
    local _ = me
  end
  local function wear()
    local tool = maskTool()
    local me = B.character()
    if not (tool and me) or supply.wearing then return false end
    supply.wearing = true
    tool.Parent = me
    task.wait(0.12)
    if wearing() then use(tool, me) end              -- the old kind off first
    if not wearing() then use(tool, me) end
    if tool.Parent == me then tool.Parent = LP.Backpack end
    if wearing() then worn.character, worn.kind = me, value("Mask") end
    supply.wearing = false
    return wearing()
  end
  local function wornRight()
    return wearing() and worn.character == B.character() and worn.kind == maskItem()
  end
  local function maskJob()
    local item = maskItem()
    if value("Mask") == item and maskTool() then return nil end
    local pad = padFor(item)
    if not pad then return nil end
    return { pad = pad, item = item, done = function() return value("Mask") == item and maskTool() ~= nil end }
  end
  -- ---------------------------------------------------------------- food
  local function foodItem() return "[" .. tostring(O.healFood) .. "]" end
  local function foodTool()
    local me = B.character()
    local name = foodItem()
    return (me and me:FindFirstChild(name)) or LP.Backpack:FindFirstChild(name)
  end
  local function foodJob()
    if foodTool() then return nil end
    local item = foodItem()
    local pad = padFor(item)
    if not pad then return nil end
    return { pad = pad, item = item, done = function() return foodTool() ~= nil end }
  end
  local lastBite, eating = -math.huge, false
  local function bite()
    local tool = foodTool()
    local me = B.character()
    if not (tool and me) then return false end
    if tool.Parent ~= me then tool.Parent = me; eating = true; lastBite = os.clock() - BITE + 0.15; return true end
    if os.clock() - lastBite < BITE then return true end
    lastBite = os.clock()
    pcall(function() tool:Activate() end)
    task.delay(0.05, function() pcall(function() tool:Deactivate() end) end)
    return true
  end
  local function stopEating()
    if not eating then return end
    eating = false
    local tool = foodTool()
    if tool and tool.Parent == B.character() then tool.Parent = LP.Backpack end
  end
  -- ---------------------------------------------------------------- ammo
  local function ammoJobs()
    local jobs = {}
    local me = B.character()
    if not me then return jobs end
    for _, tool in ipairs(me:GetChildren()) do
      local gun = tool:IsA("Tool") and api.GUN[tool.Name]
      if gun and tool:FindFirstChild("MaxAmmo") and api.reserve(tool.Name) == 0 and api.numberOf(tool, "Ammo", 0) == 0 then
        local item = string.gsub(tool.Name, "%]$", " Ammo]")
        local pad = padFor(item)
        if pad then
          local name, before = tool.Name, api.reserve(tool.Name)
          jobs[#jobs + 1] = { pad = pad, item = item, count = math.clamp(O.ammoBoxes, 1, 20), done = function() return api.reserve(name) > before end }
        end
      end
    end
    return jobs
  end
  local reloadAt = -math.huge
  local function reload()
    local me = B.character()
    local remote = api.mainEvent()
    if not (me and remote) or api.flagOf(effects(), "Reload") or os.clock() - reloadAt < 1 then return end
    for _, tool in ipairs(me:GetChildren()) do
      if tool:IsA("Tool") and api.GUN[tool.Name] and api.numberOf(tool, "Ammo", 0) == 0 and api.reserve(tool.Name) > 0 then
        reloadAt = os.clock()
        remote:FireServer("Reload", tool)
        return
      end
    end
  end

  -- ---------------------------------------------------------------- the loop
  local spawnedFor = nil
  local function step()
    local me, humanoid = B.character(), B.humanoid()
    if not (me and humanoid) or humanoid.Health <= 0 then stopEating(); return end
    if O.autoReload and not api.moving() then reload() end
    if O.autoHeal and not api.moving() and humanoid.Health < O.healBelow and not api.flagOf(effects(), "K.O") then
      if not bite() then
        local job = foodJob()
        if job and free() then task.spawn(errand, { job }, "food") end
      end
    else
      stopEating()
    end
    if not free() then return end
    local list, why = {}, {}
    if O.autoArmor2 and api.armorOf(me) < O.armorAt then
      local job = armourJob()
      if job then list[#list + 1] = job; why[#why + 1] = "armour" end
    end
    if O.fireArmor and (tonumber(value("FireArmor")) or 0) <= 0 then
      local job = fireJob()
      if job then list[#list + 1] = job; why[#why + 1] = "fire armour" end
    end
    if O.autoMask and value("Mask") ~= maskItem() then
      local job = maskJob()
      if job then list[#list + 1] = job; why[#why + 1] = "mask" end
    end
    if O.autoAmmo2 then
      for _, job in ipairs(ammoJobs()) do list[#list + 1] = job end
      if #list > #why then why[#why + 1] = "ammo" end
    end
    if #list > 0 then
      task.spawn(function()
        errand(list, table.concat(why, ", "))
        if O.autoMask and maskTool() and not wornRight() then wear() end
      end)
    elseif O.autoMask and maskTool() and value("Mask") == maskItem() and not wornRight() and not supply.wearing then
      -- (a body worn by hand, or a new life: wearing what it should, or put on)
      if wearing() and worn.character ~= me then worn.character, worn.kind = me, value("Mask") end
      if not wornRight() then task.spawn(wear) end
    end
    local _ = spawnedFor
  end
  B.Motion.every(step, 10, "dahood.supply")
  Config.on("dahood.autoMask", function(on) if on then spawnedFor = nil end end)
  Config.on("dahood.maskKind", function() spawnedFor = nil end)
end

local function loadout(page)
  local Motion = B.Motion
  local box = page:section({ title = "Supplies", icon = "package", desc = "Bought and used by themselves, while the ragebot is off." })
  box:toggle({ id = "dahood.autoArmor2", label = "Auto armour", desc = "Buys armour the moment you lose some.", default = false, children = function(sub)
    sub:segmented({ id = "dahood.armorKind", label = "Armour", options = { { "high", "High" }, { "medium", "Medium" } }, default = "high", width = 160 })
    sub:slider({ id = "dahood.armorAt", label = "Below", desc = "Buys when armour is under this.", min = 1, max = 130, step = 1, default = 100 })
  end })
  box:toggle({ id = "dahood.fireArmor", label = "Auto fire armour", desc = "Keeps fire armour on.", default = false })
  local masks = {}
  for _, kind in ipairs(MASKS) do masks[#masks + 1] = { kind, kind } end
  box:toggle({ id = "dahood.autoMask", label = "Auto mask", desc = "Buys one and wears it, every life.", default = false, children = function(sub)
    sub:dropdown({ id = "dahood.maskKind", label = "Mask", options = masks, default = "Surgeon" })
  end })
  local foods = {}
  for _, kind in ipairs(FOODS) do foods[#foods + 1] = { kind, kind } end
  box:toggle({ id = "dahood.autoHeal", label = "Auto heal", desc = "Eats until you are back up.", default = false, children = function(sub)
    sub:slider({ id = "dahood.healBelow", label = "Below", min = 10, max = 99, step = 1, default = 70, suffix = " hp" })
    sub:dropdown({ id = "dahood.healFood", label = "Food", options = foods, default = "Taco" })
  end })
  box:toggle({ id = "dahood.autoAmmo2", label = "Auto ammo", desc = "Buys ammo for the gun in your hand when it runs dry.", default = false, children = function(sub)
    sub:slider({ id = "dahood.ammoBoxes", label = "Boxes", min = 1, max = 20, step = 1, default = 4 })
  end })
  box:toggle({ id = "dahood.autoReload", label = "Auto reload", desc = "Reloads an empty gun.", default = false })
  local line = box:note({ icon = "info", text = "" })
  Motion.every(function()
    if not (line.frame.Parent and Window.anyOpen()) then return end
    local s = DH.supply
    line.set(s.runs == 0 and "Nothing bought yet." or string.format("%d runs to the shop, %d bought. Last: %s.", s.runs, s.bought, s.last or "-"))
  end, 2, "dahood.supply.line")
end

DH.parts[#DH.parts + 1] = { id = "supply", start = start, loadout = loadout }
end
do -- dahood_who.lua
-- ============================================================================
--  Da Hood     who the ragebot hunts, besides the marked
--
--  Everyone (but the players you spare), anyone who comes near where you
--  stood, and whoever hurts you. The game names that one itself. Measured on
--  2026-10-14 with two accounts: a shot from one at the other set the victim's
--  BodyEffects.LastDamager to the shooter's character 26 ms after the victim's
--  health dropped (the victim's own client sees it). Every player's
--  LastGunShotAt (the server's own time of their last shot) and LastFiredGun
--  attributes reach every client 0.04 s after the shot, and BodyEffects.MousePos
--  is where each player's mouse points. Health comes back by itself, about one
--  a second.
--
--  Fight back by itself: hurt with the ragebot off, it switches the ragebot on,
--  kills whoever did it, and switches it off again (the body goes back where it
--  stood). It only ever switches off what it switched on.
--
--  Whoever aims at you (2026-10-14 evening): a gun out and the mouse held on this
--  body is taken as a hit, before there is one: hunted, and fought back.
--
--  Whoever shoots at you (2026-10-24): every shot the server takes reaches the
--  other clients, misses too (dahood_intel.lua). One that passes within 8 studs
--  of this body, or of where it stood while the ragebot has it away, is taken
--  as a hit: hunted, and fought back.
-- ============================================================================
local B = B or ...
local S, Config, Window, Motion = B.S, B.Config, B.Window, B.Motion
local DH = B.DaHood

local LOOK_FOR = 0.4         -- s after a loss of health in which the game's word on who did it is waited for
local GIVE_UP = 90           -- s a fight it started by itself is kept up without a kill before it stops
local FLOOR = 1.5            -- health at or under which a body is taken to be knocked (the game drops it to 1)
local AIM_NEAR = 6           -- studs from this body that someone's mouse point has to be (as the ESP's AIMING AT YOU)
local AIM_HOLD = 0.3         -- s it has to stay there: a mouse swept across the body is not aiming at it
local SHOT_NEAR = 8          -- studs from this body that a shot's line has to pass to count as one at it

local who = { grudges = {}, hurtBy = 0, fought = 0, aimedBy = 0, shotBy = 0, auto = nil }
DH.who = who

local function start()
  local api = DH.api
  local LP = B.LP
  local Players = S.Players
  local map = {}
  for id, default in pairs({ everyone = false, zone = 0, revenge = false, revengeFor = 120, bodyguard = false, bodyguardKills = 1, aimed = false, shotAt = false }) do
    Config.define("dahood." .. id, default)
    map[id] = "dahood." .. id
  end
  local O = Config.mirror(map)
  who.options = O

  local function friend(player)
    local roster = B.Roster
    local entry = roster and roster.byPlayer[player]
    return entry ~= nil and roster.isFriend(entry)
  end
  local function grudge(player, now)
    local untilAt = who.grudges[player.UserId]
    return untilAt ~= nil and now < untilAt
  end
  -- within the zone round where the body stood when the ragebot was switched on
  local function near(player)
    if O.zone <= 0 then return false end
    local home = api.home()
    local character = player.Character
    local torso = character and api.torsoOf(character)
    return home ~= nil and torso ~= nil and (torso.Position - home.Position).Magnitude <= O.zone
  end
  table.insert(DH.spares, friend)
  table.insert(DH.wants, function(player, now) return O.everyone or grudge(player, now) or near(player) end)
  -- (whoever has hurt this body lately goes before anyone else that can be shot as quickly)
  table.insert(DH.weighs, function(player, _, now) return grudge(player, now) and 1.5 or 0 end)
  DH.huntingAlso = DH.huntingAlso or {}
  table.insert(DH.huntingAlso, function() return O.everyone or O.zone > 0 or next(who.grudges) ~= nil end)

  -- ---------------------------------------------------------------- fighting back
  local auto                      -- the fight this started by itself: { at, players = { [userId] = kills it wants } , kills = {} }
  local function stopAuto(why)
    if not auto then return end
    auto = nil
    who.auto = nil
    if DH.on then Config.set("dahood.on", false, true) end
    if why then Window.toast({ title = "Fight over", text = why, icon = "swords", time = 3 }) end
  end
  local function fightBack(player, now)
    if auto then
      auto.players[player.UserId] = auto.players[player.UserId] or 0
      return
    end
    if not O.bodyguard or DH.on or DH.hiding or DH.farming then return end
    -- (knocked or dead: there is no body to fight with yet; it starts once there is. A knocked body's
    -- health is at the floor before the flag that says so comes: 0.04 to 0.10 s, measured)
    local me, humanoid = B.character(), B.humanoid()
    local effects = api.effectsOf(me)
    if not (me and humanoid and humanoid.Health > FLOOR and effects and me:FindFirstChild("FULLY_LOADED_CHAR")) or api.flagOf(effects, "K.O") or api.flagOf(effects, "Dead") then
      who.waiting = player
      return
    end
    auto = { at = now, players = { [player.UserId] = 0 } }
    Config.set("dahood.on", true, true)
    if not DH.on then
      -- (no body to hunt with yet: it is tried again once there is one)
      auto, who.waiting = nil, player
      return
    end
    who.auto = auto
    who.fought += 1
    Window.toast({ title = "Fighting back", text = player.DisplayName .. " hurt you.", icon = "swords", tone = "warn", time = 3 })
  end
  local function hurtBy(player, now)
    if not player or player == LP or friend(player) then return end
    local fresh = not grudge(player, now)
    who.grudges[player.UserId] = now + O.revengeFor
    who.last, who.lastAt = player, now
    if fresh then
      who.hurtBy += 1
      DH.onTargets:fire()
    end
    fightBack(player, now)
  end
  local function attackerOf(model)
    if typeof(model) ~= "Instance" then return nil end
    local player = Players:GetPlayerFromCharacter(model)
    -- (a body its player has since left behind: by its name)
    if not player then
      local named = Players:FindFirstChild(model.Name)
      if named and named:IsA("Player") then player = named end
    end
    if player == LP then return nil end
    return player
  end
  local lastLife, lossAt
  local aiming = setmetatable({}, { __mode = "k" })   -- per player: since when its mouse has been on this body
  B.connect(S.RunService.Heartbeat, function()
    local now = os.clock()
    -- someone holding a gun with the mouse on this body: (not while the body is away: in the void
    -- nobody aims at it, and where it strikes, it is already there to kill)
    if O.aimed and not api.moving() then
      local root = B.root()
      for _, player in ipairs(Players:GetPlayers()) do
        local character = player ~= LP and root and player.Character
        local effects = character and api.effectsOf(character)
        local mouse = effects and effects:FindFirstChild("MousePos")
        local tool = character and character:FindFirstChildOfClass("Tool")
        -- (up: a knocked or dead body keeps its gun and its mouse point where they were)
        if mouse and tool and tool:FindFirstChild("Ammo") and typeof(mouse.Value) == "Vector3" and (mouse.Value - root.Position).Magnitude <= AIM_NEAR
          and not friend(player) and DH.stateOf(player) == "up" then
          aiming[player] = aiming[player] or now
          if now - aiming[player] >= AIM_HOLD then
            aiming[player] = now
            if not grudge(player, now) then who.aimedBy += 1 end
            hurtBy(player, now)
          end
        else
          aiming[player] = nil
        end
      end
    end
    for id, untilAt in pairs(who.grudges) do
      if now >= untilAt then who.grudges[id] = nil end
    end
    -- the fight it started: over once every one of them has died as often as asked, or has gone
    if auto then
      local done = true
      for userId, kills in pairs(auto.players) do
        local player = Players:GetPlayerByUserId(userId)
        if player and kills < O.bodyguardKills then done = false end
      end
      if done then stopAuto("Everyone who hurt you is dead.")
      elseif now - (auto.lastKill or auto.at) > GIVE_UP then stopAuto("Nobody to hit for a minute and a half.") end
    end
    if who.waiting then
      local me, humanoid = B.character(), B.humanoid()
      local effects = api.effectsOf(me)
      if me and humanoid and humanoid.Health > FLOOR and me:FindFirstChild("FULLY_LOADED_CHAR") and not api.flagOf(effects, "K.O") and not api.flagOf(effects, "Dead") then
        local player = who.waiting
        who.waiting = nil
        if player.Parent then fightBack(player, now) end
      end
    end
    -- (health is followed all the time, so a hit the moment either is switched on is not missed)
    local me = B.character()
    local humanoid = me and me:FindFirstChildOfClass("Humanoid")
    local effects = api.effectsOf(me)
    if not (humanoid and effects) then lastLife, lossAt = nil, nil; return end
    local life = math.max(humanoid.Health, 0) + api.armorOf(me)
    if lastLife and life < lastLife - 0.5 then lossAt = now end
    lastLife = life
    if not (O.revenge or O.bodyguard) then lossAt = nil; return end
    if lossAt then
      local named = effects:FindFirstChild("LastDamager")
      local attacker = named and attackerOf(named.Value)
      if attacker then
        hurtBy(attacker, now)
        lossAt = nil
      elseif now - lossAt > LOOK_FOR then
        lossAt = nil
      end
    end
  end, "dahood.who")
  -- a shot at this body, heard from the server (misses too): the line from where it came from to
  -- where it was aimed passes near the body, or near where it stood while the ragebot has it away
  local function nearLine(point, from, to)
    local line = to - from
    local length = line.Magnitude
    if length < 1e-3 then return (point - from).Magnitude end
    local along = math.clamp((point - from):Dot(line) / length, 0, length)
    return (point - (from + line * (along / length))).Magnitude
  end
  if DH.onBullet then
    DH.onBullet:connect(function(player, origin, aim, hit)
      if not O.shotAt or friend(player) then return end
      local me = B.character()
      local atMe = hit ~= nil and me ~= nil and hit:IsDescendantOf(me)
      if not atMe then
        local root = B.root()
        local home = api.moving() and api.home() or nil
        atMe = (root ~= nil and nearLine(root.Position, origin, aim) <= SHOT_NEAR)
          or (home ~= nil and nearLine(home.Position, origin, aim) <= SHOT_NEAR)
      end
      if not atMe then return end
      local now = os.clock()
      if not grudge(player, now) then who.shotBy += 1 end
      hurtBy(player, now)
    end)
  end
  -- its kills of those it is fighting (with Stomp off, its knocks: there will be no kill to count)
  DH.onKill:connect(function(player)
    if auto and player and auto.players[player.UserId] and api.O.stomp then
      auto.players[player.UserId] += 1
      auto.lastKill = os.clock()
    end
  end)
  DH.onKnocked:connect(function(player)
    if auto and player and auto.players[player.UserId] and not api.O.stomp then
      auto.players[player.UserId] += 1
      auto.lastKill = os.clock()
    end
  end)
  -- switched off by hand: whatever it was doing by itself is over, and stays over
  Config.on("dahood.on", function(on) if not on and auto then auto, who.auto = nil, nil end end)
  Config.on("dahood.bodyguard", function(on) if not on then stopAuto(nil) end end)
  B.connect(Players.PlayerRemoving, function(player) who.grudges[player.UserId] = nil end, "dahood.who.left")
end

local function ragebot(page)
  local hunt = page:section({ title = "Targets", icon = "users", desc = "The marked always. These add more; Spare keeps a player out." })
  hunt:toggle({ id = "dahood.everyone", label = "Everyone", desc = "Every player but the ones you spare.", default = false })
  hunt:slider({ id = "dahood.zone", label = "Zone", desc = "Within this of where you stood. 0: off.", min = 0, max = 5000, step = 10, default = 0, curve = 2, suffix = " st" })
  hunt:toggle({ id = "dahood.revenge", label = "Revenge", desc = "The game says who it was.", default = false, children = function(sub)
    sub:slider({ id = "dahood.revengeFor", label = "Revenge time", desc = "From their last hit.", min = 30, max = 3600, step = 10, default = 120, curve = 2, suffix = " s" })
  end })
  hunt:toggle({ id = "dahood.aimed", label = "Aimed at me", desc = "Gun out, mouse on you: taken as a hit, before there is one.", default = false })
  hunt:toggle({ id = "dahood.shotAt", label = "Shot at me", desc = "Anyone who fires at you, misses too.", default = false })
  hunt:toggle({ id = "dahood.bodyguard", label = "Fight back", desc = "Hit while the ragebot is off: it starts, kills them, and stops.", default = false, children = function(sub)
    sub:slider({ id = "dahood.bodyguardKills", label = "Grudge kills", desc = "Knocks, with Stomp off.", min = 1, max = 10, step = 1, default = 1 })
  end })
  local line = hunt:note({ icon = "activity", text = "" })
  B.Motion.every(function()
    if not (line.frame.Parent and Window.anyOpen()) then return end
    local w = B.DaHood.who
    local now, held = os.clock(), {}
    for userId, untilAt in pairs(w.grudges) do
      local player = S.Players:GetPlayerByUserId(userId)
      if player and untilAt > now then held[#held + 1] = player.DisplayName .. string.format(" (%ds)", math.ceil(untilAt - now)) end
    end
    if #held == 0 and w.hurtBy == 0 then line.set("Nobody has hurt you yet.")
    else line.set((#held > 0 and ("Hunting for hurting you: " .. table.concat(held, ", ") .. ".") or "Nobody is held to account now.")
      .. string.format("    Fought back %d time%s.", w.fought, w.fought == 1 and "" or "s")) end
  end, 2, "dahood.who.line")
  local _ = Motion
end

DH.parts[#DH.parts + 1] = { id = "who", start = start, ragebot = ragebot }
end

