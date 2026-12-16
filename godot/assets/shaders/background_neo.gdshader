// Game background, WEDGES & TIME-MACHINE EDITION
// "HARMONIOUS PROPORTIONS (GOLDEN RATIO), 50-DECADE, 20-BG & 23-ARCHITECTURAL FG SHADER"
// Put it on a full-screen ColorRect (or MusicBackground.tscn behind everything).
shader_type canvas_item;

// ============================== PREVIEW ==============================
group_uniforms preview;
/** Fake music, only for tuning in the editor. Leave OFF in the game: it is added on top of the real signal. */
uniform bool simulate_music = false;
uniform float simulate_level : hint_range(0.0, 1.0) = 0.7;
uniform float simulate_speed : hint_range(0.1, 4.0) = 1.0;

// ======================= DECADE TIME-MACHINE =========================
group_uniforms decade_time_machine;
/** Master preset selector: 0 = Manual (uses bg_style, fg_style, parallax_style, kaleidoscope below).
    1..50 = The 50 complete audiovisual scenarios (5 per decade from 1920s to 2020s), each with its own
    architectural layout, Golden Ratio scale/angle proportions, and era color harmony. */
uniform int decade_preset : hint_enum(
	"0 - Custom (Use Manual Dropdowns):0",
	"1 - [20s-30s] Great Gatsby Art Deco Proscenium:1",
	"2 - [20s-30s] Cotton Club Big Band Brass Towers:2",
	"3 - [20s-30s] Delta Blues 78 RPM Shellac Decks:3",
	"4 - [20s-30s] Weimar Bauhaus Kandinsky Stage:4",
	"5 - [20s-30s] Metropolis Meshing Clockwork:5",
	"6 - [40s] Bakelite Tube Radio & VU Console:6",
	"7 - [40s] Sonar Polar Radar & Oscilloscope:7",
	"8 - [40s] Ballroom Swing Spotlight Curtains:8",
	"9 - [40s] V-Disc Sunburst Cutouts & Stars:9",
	"10 - [40s] Boogie-Woogie Sweeping Piano Keys:10",
	"11 - [50s] Wurlitzer 1015 Neon Bubble Arch:11",
	"12 - [50s] Rockabilly Diner & Cadillac Tailfins:12",
	"13 - [50s] Googie Space-Age Atomic Lava:13",
	"14 - [50s] Sun Records Luthier Guitars & Gold 45s:14",
	"15 - [50s] Ed Sullivan CRT Monoscope & Dials:15",
	"16 - [60s] Fillmore West 1967 Mandala Kaleido:16",
	"17 - [60s] Swinging London Op-Art (Bridget Riley):17",
	"18 - [60s] Carnaby Lava Lamp Liquid Blobs:18",
	"19 - [60s] Yellow Submarine Supergraphic Rainbow:19",
	"20 - [60s] British Invasion Vox AC30 & Fretboards:20",
	"21 - [70s] Studio 54 Disco Dancefloor & Ribbons:21",
	"22 - [70s] Dark Side Prog-Rock Glass Prisms:22",
	"23 - [70s] London 77 Punk Torn Zine & Tartan:23",
	"24 - [70s] Funk & Soul Train Braided Groove Tubes:24",
	"25 - [70s] Krautrock Moog Modular & Patch Cables:25",
	"26 - [80s] Memphis Milano (Sottsass MTV Stage):26",
	"27 - [80s] Outrun Synthwave Sliced Sun & Horizon:27",
	"28 - [80s] Ghettoblaster Boombox Woofer Towers:28",
	"29 - [80s] 8-Bit Arcade Isometric Cube Tunnel:29",
	"30 - [80s] Italo Disco Venetian Blinds & Lasers:30",
	"31 - [90s] UK Rave 1992 Acid Spiral & Kapow:31",
	"32 - [90s] Seattle Grunge Tartan & 35mm Film X-Tape:32",
	"33 - [90s] MTV Liquid Cartoon Monster Jaws:33",
	"34 - [90s] Boom-Bap Akai MPC16 & Technics Decks:34",
	"35 - [90s] Eurodance Cyber Hex & Speed-Lines:35",
	"36 - [00s] Winamp MilkDrop Cyber Oscilloscope:36",
	"37 - [00s] French Touch LED Matrix & Laser Pyramid:37",
	"38 - [00s] iPod Click-Wheel Decks & Ribbon Waves:38",
	"39 - [00s] Bloghaus Ed Banger Equalizer Pillars:39",
	"40 - [00s] Nu-Metal Stained Glass & Clockwork Gears:40",
	"41 - [10s] Vaporwave Cascading OS Popup Windows:41",
	"42 - [10s] Mainstage EDM Low-Poly Crystals & Lasers:42",
	"43 - [10s] Trap 808 Seismic Shockwave & Shards:43",
	"44 - [10s] Indie Coachella Sacred Astrolabe Arch:44",
	"45 - [10s] Lo-Fi Study Cozy Vinyl & Curved Stripes:45",
	"46 - [20s] Acid Neo-Brutalist DNA & Starbursts:46",
	"47 - [20s] Hyperpop Fractured Hex Kaleidoscope:47",
	"48 - [20s] Nu-Disco Strobe Phyllotaxis & Ribbons:48",
	"49 - [20s] Drift Phonk Carbon & Redline Tachometers:49",
	"50 - [20s] Quantum 4D Mecha Hex Visor & Helix:50"
) = 0;
/** Automatically cycles through the 50 decade presets over time when enabled. */
uniform bool decade_auto_cycle = false;
/** Seconds spent on each preset when decade_auto_cycle is enabled. */
uniform float decade_cycle_interval : hint_range(3.0, 60.0) = 14.0;
/** Blends curated era-authentic harmonious palettes when a decade_preset (1..50) is active.
    0.0 = strictly keep current theme palette; 0.75 = rich era palette harmony. (Ignored when decade_preset == 0). */
uniform float decade_color_flavor : hint_range(0.0, 1.0) = 0.75;

// ========================== JUICING & CRAZY FX =======================
group_uniforms juicing_effects;
/** Angular oscillation of the individual wedge/frame diagonals (in radians). */
uniform float wedge_wobble_amount : hint_range(0.0, 0.45) = 0.14;
/** Speed of the individual wedge/frame oscillation. */
uniform float wedge_wobble_speed : hint_range(0.0, 5.0) = 1.6;
/** Extra wobble injected by the music. */
uniform float wedge_music_wobble : hint_range(0.0, 0.5) = 0.15;

/** Time in seconds between each periodic camera event (180° flip, kaleido snap, vortex, etc.). */
uniform float flip_interval : hint_range(4.0, 30.0) = 12.0;
/** Duration of the periodic snap animation in seconds. */
uniform float flip_duration : hint_range(0.2, 2.0) = 0.65;
/** Springiness of the 180 flip (overshoot at the end of the spin). */
uniform float flip_overshoot : hint_range(0.0, 3.0) = 1.4;

/** Screen zoom-in punch on bass hits. */
uniform float bass_zoom_punch : hint_range(0.0, 0.25) = 0.05;
/** Slight screen tilt on sub-bass hits. */
uniform float bass_tilt_punch : hint_range(0.0, 0.15) = 0.025;
/** Graphic novel / brutalist hard drop shadow offset under each wedge. 0 = off. */
uniform float shadow_offset : hint_range(0.0, 0.05) = 0.014;
/** Opacity of the drop shadow. */
uniform float shadow_opacity : hint_range(0.0, 1.0) = 0.45;
/** Outlines glow with the treble peaks and during the 180° flip. */
uniform float outline_flash_amount : hint_range(0.0, 1.0) = 0.45;
uniform vec4 outline_flash_color : source_color = vec4(0.95, 0.82, 0.35, 1.0);
/** Subtle comic-book halftone dot pattern inside the wedges. */
uniform float halftone_intensity : hint_range(0.0, 0.3) = 0.06;
uniform float halftone_scale : hint_range(20.0, 150.0) = 65.0;

// =========================== CAMERA EVENTS ===========================
group_uniforms camera_events;
/** Periodic camera event style triggered every flip_interval seconds. */
uniform int camera_event_mode : hint_enum(
	"0 - Classic 180 Flip:0",
	"1 - 90-Degree Kaleido Snap:1",
	"2 - Drop Impact Zoom & Color Swap:2",
	"3 - VHS Tape Wobble & Slice Glitch:3",
	"4 - Elastic Vortex Swirl Twist:4",
	"5 - Turntable Backspin Scratch:5",
	"6 - Disabled (Steady Camera):6",
	"7 - Dolly Zoom (Vertigo):7",
	"8 - Earthquake Handheld Rumble:8",
	"9 - Whip Pan:9",
	"10 - Roaming Magnifier Lens:10",
	"11 - Shattered Mirror Tiles:11",
	"12 - 3D Perspective Tumble:12",
	"13 - 8-Bit Pixel Crunch:13",
	"14 - Pendulum Swing:14",
	"15 - Jelly Wobble:15",
	"16 - Black Hole Gravity Lens:16"
) = 0;
/** Strength of the camera events 7..16 (0 = off, 1 = designed look, 2 = wild). */
uniform float camera_event_strength : hint_range(0.0, 2.0) = 1.0;
/** Twist intensity for Vortex Swirl mode or beat-driven swirl. */
uniform float camera_vortex_strength : hint_range(0.0, 2.5) = 0.75;
/** Number of horizontal slices during VHS/Glitch camera events. */
uniform float camera_glitch_slices : hint_range(4.0, 48.0) = 18.0;
/** Continuous subtle radial lens distortion on heavy sub-bass (808 warp). */
uniform float sub_lens_warp : hint_range(0.0, 0.4) = 0.0;

// ===================== KALEIDOSCOPE & SYMMETRY =======================
group_uniforms kaleidoscope_and_symmetry;
/** Master switch for kaleidoscopic mirror folding (when decade_preset == 0). */
uniform bool kaleidoscope_enabled = false;
/** Which layers undergo kaleidoscopic mirror folding. */
uniform int kaleidoscope_target : hint_enum("Background Only:0", "Foreground Frame Only:1", "Both BG & FG:2") = 0;
/** Number of mirror axes (2 = 4-way quad mirror, 6 = hexagonal mandala, 8 = Fillmore octagon, 12 = rosette). */
uniform int kaleidoscope_segments : hint_range(1, 16, 1) = 6;
/** Continuous rotation speed of the kaleidoscope mirrors. */
uniform float kaleidoscope_spin_speed : hint_range(-2.0, 2.0) = 0.15;
/** How much bass/sub twists the kaleidoscope rays into a spiral. */
uniform float kaleidoscope_bass_twist : hint_range(0.0, 2.0) = 0.30;
/** Radial breathing/pulsing of the kaleidoscope towards the center on beats. */
uniform float kaleidoscope_radial_pulse : hint_range(0.0, 0.6) = 0.12;
/** Hyperpop fracture: shifts alternating mirror sectors radially. */
uniform float kaleidoscope_fracture : hint_range(0.0, 0.4) = 0.0;

// ========================== MUSIC RESPONSE ===========================
group_uniforms music_response;
/** Global strength of the reaction. 0 = wedges only breathe. */
uniform float reactivity : hint_range(0.0, 2.0) = 1.0;
/** Ignores levels below this, so quiet passages and noise do not move anything. */
uniform float noise_gate : hint_range(0.0, 0.8) = 0.0;
/** < 1 makes small levels count more (twitchier), > 1 keeps only strong hits. */
uniform float response_curve : hint_range(0.3, 3.0) = 1.0;
/** Per-range gain. Treble carries little energy, so it often needs a boost. */
uniform float gain_sub : hint_range(0.0, 3.0) = 1.0;
uniform float gain_bass : hint_range(0.0, 3.0) = 1.0;
uniform float gain_lowmid : hint_range(0.0, 3.0) = 1.0;
uniform float gain_mid : hint_range(0.0, 3.0) = 1.0;
uniform float gain_highmid : hint_range(0.0, 3.0) = 1.0;
uniform float gain_treble_peaks : hint_range(0.0, 3.0) = 1.0;

// ============================== MOTION ===============================
group_uniforms motion;
/** Speed of the idle breathing. 0 = frozen when there is no music. */
uniform float idle_speed : hint_range(0.0, 2.0) = 1.0;
/** How much the big wedges breathe on their own. */
uniform float idle_breath : hint_range(0.0, 3.0) = 1.0;
/** How far the two side wedges slide along the edges (fraction of the screen height). */
uniform float edge_slide_range : hint_range(0.0, 0.4) = 0.10;
uniform float edge_slide_speed : hint_range(0.0, 3.0) = 1.0;
/** Resting height of the side wedges (0 = top, 1 = bottom). */
uniform float edge_left_y : hint_range(0.0, 1.0) = 0.40;
uniform float edge_right_y : hint_range(0.0, 1.0) = 0.62;

// =================== FOREGROUND FRAME (EX-WEDGES) ====================
group_uniforms wedge_layout;
/** Select Foreground Stage Architecture (0 = Classic Mondrian Wedges, 1..23 = Distinct Architectural Stage Frames). */
uniform int fg_style : hint_enum(
	"0 - Classic Mondrian Wedges:0",
	"1 - Sound System Woofer Towers (Left/Right Stacks):1",
	"2 - 60s Lava Lamps (Rising Wax Blobs):2",
	"3 - Saul Bass Elliptical Sunburst Cutout Stage:3",
	"4 - Criss-Cross 35mm Cinema Film & Tape X-Straps:4",
	"5 - Shattered Manga Glass & Torn Punk Collage:5",
	"6 - Twin DJ Turntable Battle-Decks & Tonearms:6",
	"7 - Braided Monster Audio Cables & TRS Jacks:7",
	"8 - 20s Art Deco Gatsby Proscenium & Ziggurats:8",
	"9 - Meshing 3-Gear Golden Ratio Clockwork Trains:9",
	"10 - 90s MTV Comic Splash Starburst Border:10",
	"11 - 16-Band Studio Equalizer Pillars & Peak Caps:11",
	"12 - Japanese Manga Kinetic Speed-Lines Crown:12",
	"13 - 70s Supergraphic Continuous S-Curve Ribbons:13",
	"14 - 80s Synthwave Sliced Sunset & Wireframe Peaks:14",
	"15 - Broadway Marquee Chasing Lightbulbs:15",
	"16 - 2020s Acid Starbursts & Phonk Redline Gauges:16",
	"17 - Dark Side Prog Glass Prisms & Rainbow Beams:17",
	"18 - 50s Wurlitzer Bubble-Tube Arch & Cadillac Fins:18",
	"19 - Velvet Stage Curtains & Valance:19",
	"20 - Luthier Guitar Fretboards & 6 Vibrating Strings:20",
	"21 - Concert Laser Fans:21",
	"22 - Cyber-Mecha Hexagonal HUD Visor & Shields:22",
	"23 - Equalizer Skyline (Night City):23"
) = 0;
/** Overall size of every wedge/frame element. Lower it on narrow screens. */
uniform float size_scale : hint_range(0.3, 1.5) = 1.0;
/** Size of each cluster. 0 hides it. */
uniform float size_bottom_right : hint_range(0.0, 2.0) = 1.0;
uniform float size_top_left : hint_range(0.0, 2.0) = 1.0;
uniform float size_top_right : hint_range(0.0, 2.0) = 1.0;
uniform float size_bottom_left : hint_range(0.0, 2.0) = 1.0;
uniform float size_side_edges : hint_range(0.0, 2.0) = 1.0;
/** How much each cluster reacts to the music. 0 = it only breathes. */
uniform float react_bottom_right : hint_range(0.0, 2.0) = 1.0;
uniform float react_top_left : hint_range(0.0, 2.0) = 1.0;
uniform float react_top_right : hint_range(0.0, 2.0) = 1.0;
uniform float react_bottom_left : hint_range(0.0, 2.0) = 1.0;
uniform float react_side_edges : hint_range(0.0, 2.0) = 1.0;
/** Torn paper / Grunge zine jaggedness along the wedge/frame edges (0 = razor sharp). */
uniform float fg_edge_roughness : hint_range(0.0, 1.0) = 0.0;
/** Frequency of the jagged edge teeth when fg_edge_roughness > 0. */
uniform float fg_edge_roughness_freq : hint_range(8.0, 90.0) = 32.0;
/** Corner rounding applied to wedges and geometric frames (0 = sharp brutalist, >0 = 70s/Lo-Fi rounded). */
uniform float fg_corner_roundness : hint_range(0.0, 0.12) = 0.0;
/** Strength of internal mechanical/ornamental details on alternative fg_styles (screws, grooves, lasers, gauges). */
uniform float fg_detail_intensity : hint_range(0.0, 2.0) = 1.0;
/** Sonic rings / laser waves emitted from corner frames towards the table center on peaks. */
uniform float fg_sonic_rings : hint_range(0.0, 1.5) = 0.4;

// ============================== OUTLINE ==============================
group_uniforms outline;
/** Thickness of the black lines between the colour fields (fraction of the short side). */
uniform float outline_width : hint_range(0.002, 0.03) = 0.009;
/** How much the bass thickens the outlines. */
uniform float outline_swell : hint_range(0.0, 2.0) = 0.5;
uniform vec4 outline_color : source_color = vec4(0.035, 0.028, 0.075, 1.0);

// ======================== BACKGROUND PATTERN =========================
group_uniforms background_pattern;
/** Select Background Style (0..23). */
uniform int bg_style : hint_enum(
	"0 - Topographic Waves (Golden Harmonic Isolines):0",
	"1 - Bauhaus & Swiss Modular Grid (Truchet/Mondrian):1",
	"2 - Abstract Music Icons (12-Glyph Museum Mosaic):2",
	"3 - Vinyl Microgrooves & Phyllotaxis Golden Spiral:3",
	"4 - Unknown Pleasures Pulsar Ridges:4",
	"5 - Audio PCB & Moog Modular Synth Panel:5",
	"6 - Studio LED Spectrum & Disco Dancefloor Tiles:6",
	"7 - Over/Under Braided Cassette Tape Ribbons:7",
	"8 - Scrolling Sheet Music (Staves & Hopping Notes):8",
	"9 - 3D Pyramid Studio Foam & Woven Vox Grill:9",
	"10 - CRT Vector Oscilloscope, Sonar & Monoscope:10",
	"11 - Synthesia Piano Roll & Lit Keyboard:11",
	"12 - Bridget Riley Op-Art Current Stripes:12",
	"13 - Leaded Voronoi Stained Glass & Low-Poly Mesh:13",
	"14 - Art Deco Chrysler Scallop Fans & Rose Mandala:14",
	"15 - 80s Memphis Sottsass & 90s Scottish Tartan:15",
	"16 - 3D Double-Helix DNA Soundwave & Swiss Barcode:16",
	"17 - Golden-Ratio Cassette Brick Wall & Mesh:17",
	"18 - Cyber Hex Honeycombs & Isometric 3D Cubes:18",
	"19 - 60s Tie-Dye Spiral:19",
	"20 - Hyperspace Speaker Tunnel:20",
	"21 - Ripple Interference Moire:21",
	"22 - Outrun Horizon (Sunset, Spectrum Peaks, Neon Grid):22",
	"23 - Hyperdrive Starfield Warp:23"
) = 2;
/** Overall opacity of the slow-drifting background pattern. */
uniform float bg_pattern_opacity : hint_range(0.0, 1.0) = 0.65;
/** Color of the background lines and shapes. */
uniform vec4 bg_pattern_color : source_color = vec4(0.12, 0.095, 0.23, 1.0);
/** Subtle fill opacity inside bands or geometric tiles. */
uniform float bg_band_tint : hint_range(0.0, 0.4) = 0.10;
/** Drift speed of the background (kept slow to contrast with the frantic wedges). */
uniform float bg_drift_speed : hint_range(0.0, 2.0) = 0.35;
/** Thickness of the background lines (relative to outline_width). */
uniform float bg_line_width : hint_range(0.1, 2.0) = 0.55;
/** Opacity of the secondary parallax layer. 0 = off. */
uniform float bg_crosses_opacity : hint_range(0.0, 1.0) = 0.45;
/** If true, the background drifts imperturbably without flipping 180° with the wedges. */
uniform bool bg_ignore_flip = true;

// --- Scale of the flowing styles ---
/** Scale of the flowing styles: 0 Topographic, 7 Braided Tape, 8 Sheet Music, 16 DNA, 19 Tie-Dye (spiral winding). */
uniform float bg_wave_scale : hint_range(1.0, 8.0) = 3.2;
/** Line / stripe / ring count: 0 Topographic, 3 Vinyl, 4 Pulsar rows, 12 Op-Art stripes, 19 Tie-Dye arms, 20 Tunnel rings, 21 Ripple isolines. */
uniform float bg_contour_density : hint_range(2.0, 16.0) = 6.5;

// --- Every other style ---
/** Tile count across the short side for the tiled styles (also: 4 ridge jaggedness, 20 spokes, 21 ripple frequency, 22 grid cells, 23 star density). */
uniform float bg_geo_scale : hint_range(2.0, 14.0) = 4.8;
/** Tilt of the pattern in radians (0.0 = straight, 0.785 = 45 deg). Every style; 4, 6, 17 and 22 tilt less. */
uniform float bg_geo_angle : hint_range(-1.57, 1.57) = 0.22;
/** Speed of each style's own animation (morphing, sweeping, pulsing), separate from the drift. */
uniform float bg_geo_morph_speed : hint_range(0.0, 2.0) = 0.3;

// --- Music response of the background ---
/** Number of musical glyph types (Music Icons, bg_style 2 only: 6 = Classic 6 icons, 12 = Full Museum). */
uniform int bg_icon_variety : hint_range(6, 12, 1) = 12;
/** How strongly each musical icon/tile deforms and dances to its dedicated frequency band. */
uniform float bg_music_reactivity : hint_range(0.0, 3.0) = 1.35;
/** Launchpad effect: what the pattern draws lights up in the accent colour of the band under it (bands run left to right). */
uniform float bg_launchpad_glow : hint_range(0.0, 1.5) = 0.45;
/** Probability of 2x2 merged Mega-Tiles (Music Icons, bg_style 2 only). */
uniform float bg_megatile_chance : hint_range(0.0, 0.45) = 0.14;
/** Alternating rows (or horizontal slices) step-dance sideways on bass kicks. Every style. */
uniform float bg_row_step_dance : hint_range(0.0, 1.0) = 0.22;
/** 3D inner relief drop-shadow inside tiles when their band peaks (Music Icons, bg_style 2 only). */
uniform float bg_tile_relief_shadow : hint_range(0.0, 0.08) = 0.022;
/** Radial bass shockwave ring expanding from the center and pushing the pattern outwards. Every style. */
uniform float bg_bass_shockwave : hint_range(0.0, 1.5) = 0.35;

// ====================== PARALLAX OVERLAY LAYER =======================
group_uniforms parallax_layer;
/** Select secondary parallax particle layer (replaces or expands the '+' crosses). */
uniform int parallax_style : hint_enum(
	"0 - Micro Crosses (+):0",
	"1 - Musical Note Pips (Notes & Clefs):1",
	"2 - Sonic Bubbles & Expanding Ripples:2",
	"3 - 50s/20s 4-Point Starbursts & Diamonds:3",
	"4 - 80s Memphis Squiggles & Confetti:4",
	"5 - Cyber Barcodes & Technical Ticks:5",
	"6 - Vintage Vinyl Dust & Film Grain Marks:6"
) = 0;
/** Scale multiplier for the secondary parallax shapes. */
uniform float parallax_scale : hint_range(0.4, 2.5) = 1.0;
/** Music bounce injected into the parallax layer shapes. */
uniform float parallax_music_bounce : hint_range(0.0, 2.0) = 0.5;

// =================== CENTER TABLETOP EMBLEM & STAGE ==================
group_uniforms center_emblem_and_stage;
/** Optional reactive centerpiece watermark drawn on the background table before the wedges. */
uniform int center_emblem_style : hint_enum(
	"0 - Off (Clean Table):0",
	"1 - Vinyl Record Label & 45-RPM Spider:1",
	"2 - Radial 16-Band Spectrum Ring:2",
	"3 - Sacred Astrolabe & Compass Rose:3",
	"4 - Pulsing Subwoofer Cone & Grill:4",
	"5 - Circular Oscilloscope Waveform:5"
) = 0;
/** Opacity of the central tabletop emblem. */
uniform float center_emblem_opacity : hint_range(0.0, 1.0) = 0.35;
/** Radius scale of the central emblem relative to the short screen side. */
uniform float center_emblem_scale : hint_range(0.15, 0.85) = 0.36;
/** Dual roaming stage spotlights sweeping across the background. 0 = off. */
uniform float stage_spotlights : hint_range(0.0, 1.0) = 0.0;
/** Smoky concert vignette darkening/tinting the screen perimeter. 0 = off. */
uniform float stage_vignette : hint_range(0.0, 1.0) = 0.0;
/** Neon border pulse around the screen edge on bass hits. 0 = off. */
uniform float stage_beat_rim_glow : hint_range(0.0, 1.5) = 0.0;

// =============================== COLOURS =============================
group_uniforms colors;
uniform vec4 background_color : source_color = vec4(0.063, 0.051, 0.133, 1.0);
/** Fades every wedge colour towards the background: 1 = exactly the colours below, 0 = invisible. */
uniform float color_strength : hint_range(0.0, 1.5) = 1.0;
uniform vec4 wedge_br_1 : source_color = vec4(0.343, 0.228, 0.552, 1.0);  // bottom-right, outermost (sub-bass)
uniform vec4 wedge_br_2 : source_color = vec4(0.221, 0.496, 0.369, 1.0);  // bottom-right, 2nd (bass)
uniform vec4 wedge_br_3 : source_color = vec4(0.167, 0.479, 0.547, 1.0);  // bottom-right, 3rd (mids)
uniform vec4 wedge_br_4 : source_color = vec4(0.644, 0.566, 0.135, 1.0);  // bottom-right, innermost (treble peaks)
uniform vec4 wedge_tl_1 : source_color = vec4(0.343, 0.228, 0.552, 1.0);  // top-left, outer (bass)
uniform vec4 wedge_tl_2 : source_color = vec4(0.167, 0.479, 0.547, 1.0);  // top-left, inner (low-mids)
uniform vec4 wedge_tr_1 : source_color = vec4(0.221, 0.496, 0.369, 1.0);  // top-right, outer (mids)
uniform vec4 wedge_tr_2 : source_color = vec4(0.170, 0.146, 0.299, 1.0);  // top-right, inner (high-mids)
uniform vec4 wedge_bl_1 : source_color = vec4(0.167, 0.479, 0.547, 1.0);  // bottom-left, outer (low-mids)
uniform vec4 wedge_bl_2 : source_color = vec4(0.221, 0.496, 0.369, 1.0);  // bottom-left, inner (high-mids)
uniform vec4 wedge_left : source_color = vec4(0.170, 0.146, 0.299, 1.0);  // left-edge wedge (high-mids)
uniform vec4 wedge_right : source_color = vec4(0.170, 0.146, 0.299, 1.0); // right-edge wedge (mids)

// =============================== GRADING =============================
group_uniforms grading;
uniform float saturation : hint_range(0.0, 2.0) = 1.0;
uniform float brightness : hint_range(0.0, 1.5) = 1.0;
uniform vec4 tint_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float tint_amount : hint_range(0.0, 1.0) = 0.0;
/** Fine dither/grain over the whole background, like the printed paper of the cards. */
uniform float grain : hint_range(0.0, 0.1) = 0.0;
/** Subtle scanline overlay modulated by bass (0 = off). */
uniform float scanline_intensity : hint_range(0.0, 0.5) = 0.0;
/** Number of scanlines across screen height. */
uniform float scanline_count : hint_range(60.0, 540.0) = 240.0;
/** Color posterization / screen-print quantization levels (0 = smooth, 4..24 = retro posterized). */
uniform float posterize_levels : hint_range(0.0, 32.0) = 0.0;

// ===================== FED BY MusicBackground.gd =====================
group_uniforms script_driven;
/** Do not edit: written every frame by MusicBackground.gd. */
uniform vec2 rect_size = vec2(1280.0, 720.0);
uniform float bands[16];
uniform float peaks[16];
group_uniforms;

// ================== GPU VERTEX -> FRAGMENT VARYINGS ==================
varying flat vec4 v_audio_a;      // (sub, bass, lowm, midb)
varying flat vec4 v_audio_b;      // (himid, high_pk, total_energy, flash_trigger)
varying flat vec4 v_cam_state;    // (flip_angle, flip_motion, cam_zoom, cam_tilt)
varying flat vec4 v_len_br;       // 4 wedge lengths for bottom-right
varying flat vec4 v_rot_br;       // 4 wedge rotations for bottom-right
varying flat vec4 v_len_corners;  // (tl1, tl2, tr1, tr2)
varying flat vec4 v_rot_corners;  // (tl1, tl2, tr1, tr2)
varying flat vec4 v_len_bl_side;  // (bl1, bl2, side_l, side_r)
varying flat vec4 v_rot_bl_side;  // (bl1, bl2, side_l, side_r)
// The active config (resolve_active_config) depends on uniforms and TIME only, so it is solved
// once per vertex instead of once per pixel.
varying flat ivec4 v_cfg_styles;  // (bg, fg, parallax, camera mode)
varying flat ivec4 v_cfg_misc;     // (kaleido segments, kaleido target, sub variant, preset id)
varying flat vec4 v_cfg_look;     // (edge roughness, corner roundness, bg scale mult, bg angle add)
varying flat vec2 v_cfg_fg;       // (fg scale mult, kaleido on)

// Golden Ratio & Harmonic Design Constants
const float PI_VAL = 3.14159265;
const float TAU_VAL = 6.28318530;
const float INV_SQRT2 = 0.70710678;
const float PHI = 1.61803399;
const float INV_PHI = 0.61803399;
const float INV_PHI2 = 0.38196601;
const float INV_PHI3 = 0.23606798;
const float GOLDEN_ANGLE = 2.39996323;

// ---------- Core SDF & Math Helpers ----------
float cov(float d, float aa) {
	return 1.0 - smoothstep(-aa, aa, d);
}

vec2 rot2d(vec2 v, float a) {
	float s = sin(a);
	float c = cos(a);
	return vec2(v.x * c - v.y * s, v.x * s + v.y * c);
}

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
	vec3 a = fract(p.xyx * vec3(123.34, 234.34, 345.65));
	a += dot(a, a + 34.45);
	return fract(vec2(a.x * a.y, a.y * a.z));
}

float sd_seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a, ba = b - a;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
	return length(pa - ba * h);
}

float sd_box(vec2 p, vec2 b) {
	vec2 d = abs(p) - b;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

float sd_round_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

float sd_equilateral_triangle(vec2 p, float r) {
	const float k = 1.7320508;
	p.x = abs(p.x) - r;
	p.y = p.y + r / k;
	if (p.x + k * p.y > 0.0) p = vec2(p.x - k * p.y, -k * p.x - p.y) * 0.5;
	p.x -= clamp(p.x, -2.0 * r, 0.0);
	return -length(p) * sign(p.y);
}

float sd_hexagon(vec2 p, float r) {
	const vec3 k = vec3(-0.866025404, 0.5, 0.577350269);
	p = abs(p);
	p -= 2.0 * min(dot(k.xy, p), 0.0) * k.xy;
	p -= vec2(clamp(p.x, -k.z * r, k.z * r), r);
	return length(p) * sign(p.y);
}

float sd_star(vec2 p, float r, int n, float m) {
	float an = PI_VAL / float(n);
	float en = PI_VAL / m;
	vec2 acs = vec2(cos(an), sin(an));
	vec2 ecs = vec2(cos(en), sin(en));
	float bn = mod(atan(p.x, p.y), 2.0 * an) - an;
	p = length(p) * vec2(cos(bn), abs(sin(bn)));
	p -= r * acs;
	p += ecs * clamp(-dot(p, ecs), 0.0, r * acs.y / ecs.y);
	return length(p) * sign(p.x);
}

float sd_uneven_capsule(vec2 p, float r1, float r2, float h) {
	p.x = abs(p.x);
	float b = (r1 - r2) / max(h, 0.001);
	float a = sqrt(max(1.0 - b * b, 0.001));
	float k = dot(p, vec2(-b, a));
	if (k < 0.0) return length(p) - r1;
	if (k > a * h) return length(p - vec2(0.0, h)) - r2;
	return dot(p, vec2(a, b)) - r1;
}

float smin(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / max(k, 0.0001), 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}

// Helper that paints a shape with brutalist drop shadow, outline, and halftone fill
vec3 paint_layer(vec3 col, float sd, float sd_sh, vec3 fill_col, vec3 line_col, vec3 sh_col, float aa, float ow, float sh_op, float ht_dots, float detail) {
	if (sh_op > 0.001) {
		col = mix(col, sh_col, cov(sd_sh - ow, aa) * sh_op);
	}
	col = mix(col, line_col, cov(sd - ow, aa));
	vec3 f = fill_col * (1.0 + ht_dots);
	f = mix(f, line_col, clamp(detail, 0.0, 1.0) * 0.58);
	col = mix(col, f, cov(sd, aa));
	return col;
}

// paint_layer for the architecture styles (fg 1..23): `emod` is added to both distances, so
// fg_edge_roughness tears and fg_corner_roundness swells/rounds every shape, as they do on the wedges.
vec3 paint_fg(float emod, vec3 col, float sd, float sd_sh, vec3 fill_col, vec3 line_col, vec3 sh_col, float aa, float ow, float sh_op, float ht_dots, float detail) {
	return paint_layer(col, sd + emod, sd_sh + emod, fill_col, line_col, sh_col, aa, ow, sh_op, ht_dots, detail);
}

// Value of the five per-cluster sliders (size_* or react_*) at this pixel: the four corners blend
// bilinearly across the screen and the side-edge value takes over around mid-height.
float fg_cluster_blend(vec2 p, vec2 ext, float tl, float tr, float bl, float br, float side) {
	float wx = smoothstep(0.25, 0.75, p.x / ext.x);
	float wy = smoothstep(0.25, 0.75, p.y / ext.y);
	float v = mix(mix(tl, tr, wx), mix(bl, br, wx), wy);
	float w_side = 1.0 - smoothstep(0.0, 0.30, abs(p.y / ext.y - 0.5));
	return mix(v, side, w_side);
}

// ---------- Audio Spectrum Helpers ----------
float band_at(int i) {
	float v = bands[i];
	if (simulate_music) {
		float ph = TIME * simulate_speed;
		float fi = float(i);
		float kick = pow(abs(sin(ph * PI_VAL)), 3.0);
		float sim = 0.5 + 0.5 * sin(ph * (1.1 + 0.19 * fi) + fi * 1.7);
		if (i < 4) {
			sim = mix(sim, 1.0, kick * 0.6);
		}
		v = max(v, simulate_level * sim);
	}
	return v;
}

float peak_at(int i) {
	float v = peaks[i];
	if (simulate_music) {
		v = max(v, min(1.0, band_at(i) * 1.15));
	}
	return v;
}

float avg_bands(int a, int b) {
	float s = 0.0;
	for (int i = a; i <= b; i++) {
		s += band_at(i);
	}
	return s / float(b - a + 1);
}

float avg_peaks(int a, int b) {
	float s = 0.0;
	for (int i = a; i <= b; i++) {
		s += peak_at(i);
	}
	return s / float(b - a + 1);
}

float shape_band(float v, float gain) {
	v = max(v - noise_gate, 0.0) / max(1.0 - noise_gate, 0.001);
	return pow(clamp(v, 0.0, 1.0), response_curve) * gain * reactivity;
}

vec3 tone(vec4 c, vec3 base) {
	return mix(base, c.rgb, color_strength);
}

vec2 get_flip_state(float time, float interval, float duration, float overshoot) {
	float cycle = floor(time / max(interval, 0.1));
	float local_t = mod(time, max(interval, 0.1));
	float u = clamp(local_t / max(duration, 0.01), 0.0, 1.0);

	float eased = 0.0;
	if (u < 1.0) {
		float u_inv = u - 1.0;
		eased = 1.0 + u_inv * u_inv * ((overshoot + 1.0) * u_inv + overshoot);
		eased = mix(u * u * 3.0, eased, smoothstep(0.0, 0.35, u));
	} else {
		eased = 1.0;
	}

	float total_angle = (cycle + eased) * PI_VAL;
	float in_motion = sin(u * PI_VAL);
	return vec2(total_angle, in_motion);
}

// ==================== DECADE PRESET DECODER & PROPORTIONS ============
// Each of the 50 presets configures a distinct combination of BG, FG architecture, Parallax,
// Kaleidoscope, Camera mode, AND Golden Ratio scale/angle multipliers + sub-variant!
void resolve_active_config(
	out int act_bg, out int act_fg, out int act_par,
	out bool act_kal_on, out int act_kal_seg, out int act_kal_tgt,
	out int act_cam_mode, out float act_rough, out float act_round,
	out float bg_sc_mult, out float bg_ang_add, out float fg_sc_mult, out int sub_var, out int act_preset_id
) {
	act_bg = bg_style;
	act_fg = fg_style;
	act_par = parallax_style;
	act_kal_on = kaleidoscope_enabled;
	act_kal_seg = kaleidoscope_segments;
	act_kal_tgt = kaleidoscope_target;
	act_cam_mode = camera_event_mode;
	act_rough = fg_edge_roughness;
	act_round = fg_corner_roundness;
	bg_sc_mult = 1.0;
	bg_ang_add = 0.0;
	fg_sc_mult = 1.0;
	sub_var = 0;

	int p = decade_preset;
	if (decade_auto_cycle) {
		p = 1 + int(mod(floor(TIME / max(decade_cycle_interval, 1.0)), 50.0));
	}
	act_preset_id = p;
	if (p <= 0) return;

	act_kal_on = false;
	act_kal_seg = 6;
	act_kal_tgt = 0;
	act_cam_mode = 0;
	act_rough = 0.0;
	act_round = 0.0;
	sub_var = (p - 1) % 5;

	// --- 1920s-1930s: Jazz Age, Charleston, Shellac & Art Deco ---
	if (p == 1) { act_bg = 14; act_fg = 8;  act_par = 3; bg_sc_mult = 0.85; bg_ang_add = -0.22; fg_sc_mult = 1.05; }
	else if (p == 2) { act_bg = 2;  act_fg = 1;  act_par = 1; bg_sc_mult = 0.78; bg_ang_add = 0.15;  fg_sc_mult = 1.0; }
	else if (p == 3) { act_bg = 3;  act_fg = 6;  act_par = 6; bg_sc_mult = 0.90; act_cam_mode = 5;   fg_sc_mult = 1.08; }
	else if (p == 4) { act_bg = 1;  act_fg = 0;  act_par = 0; bg_sc_mult = 0.68; bg_ang_add = 0.56;  fg_sc_mult = 1.12; }
	else if (p == 5) { act_bg = 5;  act_fg = 9;  act_par = 5; bg_sc_mult = 0.75; act_cam_mode = 1;   fg_sc_mult = 1.10; }
	// --- 1940s: Swing, Bakelite Radio, Sonar & Boogie-Woogie ---
	else if (p == 6) { act_bg = 9;  act_fg = 21; act_par = 6; bg_sc_mult = 1.15; bg_ang_add = -0.22; act_round = 0.04; }
	else if (p == 7) { act_bg = 10; act_fg = 21; act_par = 2; bg_sc_mult = 1.00; act_cam_mode = 4;   fg_sc_mult = 0.95; }
	else if (p == 8) { act_bg = 14; act_fg = 8;  act_par = 3; bg_sc_mult = 0.62; bg_ang_add = 0.78;  act_round = 0.04; }
	else if (p == 9) { act_bg = 1;  act_fg = 3;  act_par = 3; bg_sc_mult = 0.85; bg_ang_add = -0.50; fg_sc_mult = 1.05; }
	else if (p == 10) { act_bg = 11; act_fg = 19; act_par = 1; bg_sc_mult = 0.80; bg_ang_add = 0.25;  fg_sc_mult = 1.10; }
	// --- 1950s: Wurlitzer Jukebox, Diner, Googie & Rockabilly ---
	else if (p == 11) { act_bg = 3;  act_fg = 18; act_par = 2; bg_sc_mult = 0.75; act_round = 0.05;   fg_sc_mult = 1.08; }
	else if (p == 12) { act_bg = 12; act_fg = 18; act_par = 3; bg_sc_mult = 0.82; bg_ang_add = 0.35;  fg_sc_mult = 1.05; }
	else if (p == 13) { act_bg = 15; act_fg = 2;  act_par = 3; bg_sc_mult = 0.72; bg_ang_add = -0.40; fg_sc_mult = 1.05; }
	else if (p == 14) { act_bg = 8;  act_fg = 20; act_par = 1; bg_sc_mult = 0.88; bg_ang_add = 0.12;  fg_sc_mult = 1.06; }
	else if (p == 15) { act_bg = 10; act_fg = 15; act_par = 6; bg_sc_mult = 0.90; act_cam_mode = 3;   fg_sc_mult = 0.95; }
	// --- 1960s: Fillmore Psychedelia, Op-Art, Lava Lamp & British Invasion ---
	else if (p == 16) { act_bg = 19; act_fg = 2;  act_par = 2; act_kal_on = true; act_kal_seg = 8;    bg_sc_mult = 0.85; }
	else if (p == 17) { act_bg = 12; act_fg = 3;  act_par = 0; bg_sc_mult = 1.10; bg_ang_add = -0.22; fg_sc_mult = 1.0; }
	else if (p == 18) { act_bg = 19; act_fg = 2;  act_par = 2; bg_sc_mult = 0.65; act_round = 0.08;   fg_sc_mult = 1.15; }
	else if (p == 19) { act_bg = 8;  act_fg = 13; act_par = 1; bg_sc_mult = 0.78; act_round = 0.06;   fg_sc_mult = 1.10; }
	else if (p == 20) { act_bg = 9;  act_fg = 20; act_par = 1; bg_sc_mult = 1.35; bg_ang_add = -0.22; fg_sc_mult = 1.05; }
	// --- 1970s: Studio 54 Disco, Prog Prism, 77 Punk, Funk & Krautrock ---
	else if (p == 21) { act_bg = 6;  act_fg = 13; act_par = 3; bg_sc_mult = 0.72; bg_ang_add = -0.22; fg_sc_mult = 1.08; }
	else if (p == 22) { act_bg = 13; act_fg = 17; act_par = 3; bg_sc_mult = 0.76; bg_ang_add = 0.40;  fg_sc_mult = 1.12; }
	else if (p == 23) { act_bg = 15; act_fg = 5;  act_par = 6; bg_sc_mult = 0.92; act_rough = 0.75;   fg_sc_mult = 1.05; }
	else if (p == 24) { act_bg = 7;  act_fg = 13; act_par = 2; bg_sc_mult = 0.85; act_round = 0.07;   fg_sc_mult = 1.12; }
	else if (p == 25) { act_bg = 5;  act_fg = 7;  act_par = 5; bg_sc_mult = 0.82; bg_ang_add = -0.22; fg_sc_mult = 1.05; }
	// --- 1980s: Memphis Milano, Outrun Synthwave, Boombox & Arcade ---
	else if (p == 26) { act_bg = 15; act_fg = 0;  act_par = 4; bg_sc_mult = 0.80; bg_ang_add = 0.35;  fg_sc_mult = 1.0; }
	else if (p == 27) { act_bg = 4;  act_fg = 14; act_par = 3; bg_sc_mult = 0.95; bg_ang_add = -0.22; fg_sc_mult = 1.12; }
	else if (p == 28) { act_bg = 17; act_fg = 1;  act_par = 4; bg_sc_mult = 0.78; bg_ang_add = -0.22; fg_sc_mult = 1.10; }
	else if (p == 29) { act_bg = 18; act_fg = 22; act_par = 5; bg_sc_mult = 0.82; bg_ang_add = 0.30;  fg_sc_mult = 1.05; }
	else if (p == 30) { act_bg = 4;  act_fg = 17; act_par = 4; bg_sc_mult = 1.20; bg_ang_add = 0.55;  fg_sc_mult = 1.05; }
	// --- 1990s: UK Rave Acid, Grunge, MTV Cartoon, Boom-Bap & Eurodance ---
	else if (p == 31) { act_bg = 12; act_fg = 10; act_par = 2; act_kal_on = true; act_kal_seg = 6;    act_cam_mode = 4; }
	else if (p == 32) { act_bg = 15; act_fg = 4;  act_par = 6; bg_sc_mult = 0.88; act_rough = 0.65;   fg_sc_mult = 1.08; }
	else if (p == 33) { act_bg = 1;  act_fg = 10; act_par = 4; bg_sc_mult = 0.95; act_cam_mode = 2;   fg_sc_mult = 1.12; }
	else if (p == 34) { act_bg = 6;  act_fg = 6;  act_par = 1; bg_sc_mult = 0.68; bg_ang_add = -0.22; fg_sc_mult = 1.12; }
	else if (p == 35) { act_bg = 18; act_fg = 12; act_par = 5; act_kal_on = true; act_kal_seg = 6;    fg_sc_mult = 1.05; }
	// --- 2000s: Winamp MilkDrop, French Touch, iPod, Bloghaus & Nu-Metal ---
	else if (p == 36) { act_bg = 10; act_fg = 12; act_par = 2; act_kal_on = true; act_kal_seg = 6;    bg_sc_mult = 0.90; }
	else if (p == 37) { act_bg = 6;  act_fg = 11; act_par = 5; bg_sc_mult = 1.10; bg_ang_add = -0.22; fg_sc_mult = 1.08; }
	else if (p == 38) { act_bg = 7;  act_fg = 6;  act_par = 1; bg_sc_mult = 0.72; act_round = 0.06;   fg_sc_mult = 1.05; }
	else if (p == 39) { act_bg = 17; act_fg = 11; act_par = 4; bg_sc_mult = 0.92; act_cam_mode = 2;   fg_sc_mult = 1.10; }
	else if (p == 40) { act_bg = 13; act_fg = 9;  act_par = 5; bg_sc_mult = 0.85; act_rough = 0.30;   fg_sc_mult = 1.10; }
	// --- 2010s: Vaporwave OS, EDM Low-Poly, Trap 808, Coachella & Lo-Fi ---
	else if (p == 41) { act_bg = 4;  act_fg = 15; act_par = 0; bg_sc_mult = 0.85; bg_ang_add = -0.22; fg_sc_mult = 1.10; }
	else if (p == 42) { act_bg = 13; act_fg = 17; act_par = 3; bg_sc_mult = 0.95; act_cam_mode = 2;   fg_sc_mult = 1.08; }
	else if (p == 43) { act_bg = 0;  act_fg = 5;  act_par = 2; bg_sc_mult = 1.25; act_cam_mode = 2;   fg_sc_mult = 1.10; }
	else if (p == 44) { act_bg = 14; act_fg = 8;  act_par = 3; act_kal_on = true; act_kal_seg = 8;    bg_sc_mult = 0.78; }
	else if (p == 45) { act_bg = 11; act_fg = 19; act_par = 1; bg_sc_mult = 0.70; act_round = 0.08;   act_cam_mode = 6; }
	// --- 2020s: Acid Brutalism, Hyperpop, Nu-Disco, Drift Phonk & 4D Mecha ---
	else if (p == 46) { act_bg = 16; act_fg = 16; act_par = 5; bg_sc_mult = 0.88; bg_ang_add = -0.15; fg_sc_mult = 1.08; }
	else if (p == 47) { act_bg = 18; act_fg = 16; act_par = 4; act_kal_on = true; act_kal_seg = 6;    act_cam_mode = 3; }
	else if (p == 48) { act_bg = 3;  act_fg = 13; act_par = 3; bg_sc_mult = 0.90; fg_sc_mult = 1.05; }
	else if (p == 49) { act_bg = 16; act_fg = 21; act_par = 5; bg_sc_mult = 1.05; act_cam_mode = 3;   fg_sc_mult = 1.12; }
	else if (p == 50) { act_bg = 18; act_fg = 22; act_par = 2; act_kal_on = true; act_kal_seg = 8;    act_cam_mode = 4; }
}

// Curated Harmonious Color Chords for the 10 Decades (+ 5 sub-variations each)
void apply_decade_color_harmony(
	int preset_id, float flavor,
	inout vec3 base, inout vec3 pat_col, inout vec3 c1, inout vec3 c2, inout vec3 c3, inout vec3 c4
) {
	if (preset_id <= 0 || flavor <= 0.001) return;
	int dec = (preset_id - 1) / 5;
	int sub_v = (preset_id - 1) % 5;

	vec3 e_base = base;
	vec3 e_pat = pat_col;
	vec3 e1 = c1, e2 = c2, e3 = c3, e4 = c4;

	if (dec == 0) {
		// 1920s-30s: Obsidian & Champagne Gold / Speakeasy Copper / Weimar Bauhaus Primary
		e_base = vec3(0.055, 0.048, 0.042);
		e_pat  = vec3(0.24, 0.19, 0.11);
		e1 = vec3(0.76, 0.60, 0.22); // Art Deco Brass Gold
		e2 = vec3(0.16, 0.34, 0.32); // Tiffany Empire Teal
		e3 = vec3(0.58, 0.22, 0.18); // Cabaret Crimson
		e4 = vec3(0.92, 0.82, 0.55); // Champagne Cream
	} else if (dec == 1) {
		// 1940s: Bakelite Mahogany, Warm Vacuum-Tube Amber, Phosphor Radar Green & Brass
		e_base = vec3(0.058, 0.042, 0.035);
		e_pat  = vec3(0.20, 0.15, 0.10);
		e1 = vec3(0.72, 0.38, 0.14); // Bakelite Amber
		e2 = vec3(0.18, 0.52, 0.36); // Radar Oscilloscope Green
		e3 = vec3(0.32, 0.22, 0.16); // Walnut Cabinet
		e4 = vec3(0.90, 0.72, 0.30); // Filament Glow
	} else if (dec == 2) {
		// 1950s: Diner Mint Turquoise, Cadillac Cherry Red, Wurlitzer Chrome & Cream
		e_base = vec3(0.045, 0.075, 0.095);
		e_pat  = vec3(0.11, 0.22, 0.26);
		e1 = vec3(0.84, 0.20, 0.26); // Cherry Diner Red
		e2 = vec3(0.18, 0.68, 0.64); // 57 Chevy Mint Turquoise
		e3 = vec3(0.92, 0.74, 0.22); // Jukebox Gold
		e4 = vec3(0.94, 0.90, 0.80); // Milkshake Cream
	} else if (dec == 3) {
		// 1960s: Haight-Ashbury Magenta, Tangerine Sunshine, Electric Lime & Royal Plum
		e_base = vec3(0.075, 0.035, 0.115);
		e_pat  = vec3(0.22, 0.09, 0.29);
		e1 = vec3(0.86, 0.18, 0.52); // Fillmore Hot Magenta
		e2 = vec3(0.94, 0.48, 0.12); // Tangerine Lava
		e3 = vec3(0.16, 0.66, 0.58); // Carnaby Teal
		e4 = vec3(0.95, 0.82, 0.18); // Submarine Yellow
	} else if (dec == 4) {
		// 1970s: Studio 54 Burnt Orange, Harvest Gold, Avocado Funk & Deep Espresso
		e_base = vec3(0.070, 0.042, 0.032);
		e_pat  = vec3(0.24, 0.13, 0.08);
		e1 = vec3(0.88, 0.36, 0.10); // 70s Supergraphic Orange
		e2 = vec3(0.94, 0.68, 0.14); // Harvest Ochre Gold
		e3 = vec3(0.56, 0.16, 0.28); // Burgundy Velvet
		e4 = vec3(0.22, 0.54, 0.46); // Funk Teal
	} else if (dec == 5) {
		// 1980s: Outrun Laser Magenta, Cyber Cyan, Memphis Yellow & Midnight Violet
		e_base = vec3(0.048, 0.032, 0.125);
		e_pat  = vec3(0.16, 0.08, 0.32);
		e1 = vec3(0.92, 0.14, 0.62); // Outrun Neon Pink
		e2 = vec3(0.06, 0.78, 0.88); // Synthwave Laser Cyan
		e3 = vec3(0.42, 0.18, 0.72); // Arcade Purple
		e4 = vec3(0.98, 0.86, 0.16); // Memphis Sottsass Yellow
	} else if (dec == 6) {
		// 1990s: UK Rave Acid Yellow-Green, Grunge Flannel Crimson, Industrial Slate & Cobalt
		e_base = vec3(0.045, 0.055, 0.068);
		e_pat  = vec3(0.12, 0.17, 0.21);
		e1 = vec3(0.68, 0.90, 0.12); // 1992 Acid House Lime
		e2 = vec3(0.78, 0.18, 0.22); // Seattle Grunge Plaid Red
		e3 = vec3(0.14, 0.48, 0.76); // MTV Eurodance Blue
		e4 = vec3(0.96, 0.76, 0.14); // Hazard Stripe Gold
	} else if (dec == 7) {
		// 2000s: Y2K Ice Chrome, Cobalt Trance Blue, Winamp Emerald & Titanium White
		e_base = vec3(0.035, 0.058, 0.110);
		e_pat  = vec3(0.09, 0.18, 0.30);
		e1 = vec3(0.12, 0.56, 0.94); // Y2K Vector Cobalt
		e2 = vec3(0.08, 0.82, 0.76); // Ice Aqua Chrome
		e3 = vec3(0.45, 0.28, 0.82); // Millenium Indigo
		e4 = vec3(0.88, 0.94, 1.00); // iPod Acrylic White
	} else if (dec == 8) {
		// 2010s: Vaporwave Sunset Pink, Fiji Mint, Lavender & EDM Festival Ultraviolet
		e_base = vec3(0.062, 0.042, 0.118);
		e_pat  = vec3(0.19, 0.11, 0.29);
		e1 = vec3(0.94, 0.32, 0.64); // Vaporwave Helios Pink
		e2 = vec3(0.18, 0.84, 0.72); // Fiji Water Mint
		e3 = vec3(0.52, 0.30, 0.86); // Mainstage Ultraviolet
		e4 = vec3(0.98, 0.72, 0.32); // Coachella Sunset Peach
	} else {
		// 2020s: Acid Neo-Brutalist Chrome, Phonk Redline Crimson, Hyperpop Cyan & Lime
		e_base = vec3(0.042, 0.042, 0.058);
		e_pat  = vec3(0.14, 0.14, 0.20);
		e1 = vec3(0.92, 0.16, 0.30); // Redline Phonk Crimson
		e2 = vec3(0.00, 0.84, 0.92); // Hyperpop Acid Cyan
		e3 = vec3(0.48, 0.22, 0.88); // Boiler Room Violet
		e4 = vec3(0.82, 0.96, 0.20); // Neo-Brutalist Chartreuse
	}

	// Subtle per-subvariant harmonic rotation of the 4 accent colors so all 5 presets in a decade have distinct color balance
	if (sub_v == 1) { vec3 t = e1; e1 = e2; e2 = e3; e3 = e4; e4 = t; }
	else if (sub_v == 2) { vec3 t = e1; e1 = e3; e3 = t; vec3 t2 = e2; e2 = e4; e4 = t2; }
	else if (sub_v == 3) { vec3 t = e4; e4 = e3; e3 = e2; e2 = e1; e1 = t; }
	else if (sub_v == 4) { vec3 t = e1; e1 = e4; e4 = t; }

	base    = mix(base, e_base, flavor * 0.85);
	pat_col = mix(pat_col, e_pat, flavor);
	c1 = mix(c1, e1, flavor);
	c2 = mix(c2, e2, flavor);
	c3 = mix(c3, e3, flavor);
	c4 = mix(c4, e4, flavor);
}

// ==================== KALEIDOSCOPE DOMAIN FOLDING ====================
vec2 apply_kaleidoscope(vec2 p, vec2 center, int segments, float spin_speed, float bass_twist, float radial_pulse, float fracture, float bass, float sub) {
	vec2 q = p - center;
	float r = length(q);
	float a = atan(q.y, q.x) + TIME * spin_speed + r * bass_twist * (bass * 0.7 + sub * 0.5);

	float n = max(float(segments), 1.0);
	float slice = TAU_VAL / (n * 2.0);
	float sector_id = floor((a + PI_VAL) / (2.0 * slice));
	a = mod(a, 2.0 * slice);
	a = abs(a - slice);

	if (fracture > 0.001) {
		float shift = (mod(sector_id, 2.0) - 0.5) * fracture * (1.0 + bass * 0.8);
		r = max(0.0, r + shift);
	}
	r *= max(0.25, 1.0 - radial_pulse * (sub * 0.6 + bass * 0.4) * sin(r * 6.0 - TIME * 4.0));
	return center + vec2(cos(a), sin(a)) * r;
}

// ================= EXTRA CAMERA EVENTS (camera_event_mode 7..16) =================
// One event per flip_interval, lasting flip_duration. `p` is centred on the screen centre; the
// caller then zooms/tilts it and folds it back into the screen (the mirror fold has a period of
// 2*ext, so a pan by 2*ext lands back on the same picture). u = progress 0..1, m = 0->1->0 bump,
// e = eased progress, seed = event index.
vec2 apply_camera_event(vec2 p, vec2 p_raw, vec2 center, vec2 ext, int mode, float u, float m, float e, float seed, float bass, float sub) {
	float k_ev = camera_event_strength;
	float r = length(p);
	if (mode == 7) {
		// Dolly Zoom (Vertigo): the middle pushes in while the edges pull away
		float k = m * 0.55 * k_ev;
		p *= mix(1.0 - k, 1.0 + k * 0.8, smoothstep(0.0, 0.9, r));
	} else if (mode == 8) {
		// Earthquake: a handheld rumble that hits hard and settles, shaken harder by the bass
		float amp = (1.0 - u) * smoothstep(0.0, 0.04, u) * (0.05 + bass * 0.04) * k_ev;
		float tt = TIME * 31.0;
		p += vec2(sin(tt) + 0.5 * sin(tt * 2.3 + 1.0), cos(tt * 1.13) + 0.5 * sin(tt * 2.9)) * amp;
		p = rot2d(p, sin(tt * 0.7) * amp * 2.0);
	} else if (mode == 9) {
		// Whip Pan: a fast sideways pan by two screen widths with a motion stretch; alternates direction
		float dir = (mod(seed, 2.0) < 0.5) ? 1.0 : -1.0;
		p.x = p.x * (1.0 + m * 0.6 * k_ev) + dir * e * ext.x * 2.0;
	} else if (mode == 10) {
		// Roaming Magnifier: a round lens glides across the stage, magnifying what is under it
		vec2 lc = vec2(mix(-ext.x * 0.55, ext.x * 0.55, e), sin(e * TAU_VAL) * 0.15);
		float R = 0.30 * min(k_ev, 1.5);
		float dl = length(p - lc);
		float mag = mix(1.0, 0.5, m * (1.0 - smoothstep(R * 0.75, R, dl)));
		p = lc + (p - lc) * mag;
	} else if (mode == 11) {
		// Shattered Mirror: the screen breaks into tiles that spin, scale and drift on their own, then snap back
		const float N_TILES = 6.0;
		vec2 cell = floor(p_raw * N_TILES);
		vec2 c_c = (cell + 0.5) / N_TILES - center;
		float h = hash21(cell + seed);
		vec2 lp = rot2d(p - c_c, (h - 0.5) * TAU_VAL * m * k_ev) * (1.0 + (h - 0.3) * m * 0.8 * k_ev);
		p = c_c + lp + (hash22(cell + seed) - 0.5) * m * 0.15 * k_ev;
	} else if (mode == 12) {
		// 3D Tumble: the stage plane flips over its horizontal axis in perspective; every other event flips it back
		const float D = 1.6;
		float th = (mod(seed, 2.0) + e) * PI_VAL;
		float s = sin(th) * clamp(k_ev, 0.0, 1.0);
		float c = cos(th);
		float den = c * D - p.y * s;
		den = (abs(den) < 0.04) ? ((den < 0.0) ? -0.04 : 0.04) : den;
		float v = p.y * D / den;
		p = vec2(p.x * (D + v * s) / D, v);
	} else if (mode == 13) {
		// 8-Bit Pixel Crunch: the picture crumbles into chunky pixels and resolves back
		float bs = m * 0.07 * k_ev;
		if (bs > 0.002) {
			p = (floor(p / bs) + 0.5) * bs;
		}
	} else if (mode == 14) {
		// Pendulum: the camera hangs above the top edge and swings, a decaying oscillation
		float ang = sin(u * PI_VAL * 5.0) * 0.32 * (1.0 - u) * k_ev;
		vec2 pivot = vec2(0.0, -center.y - 0.6);
		p = pivot + rot2d(p - pivot, ang);
	} else if (mode == 15) {
		// Jelly Wobble: the stage wobbles and squashes like gelatine, faster on the bass
		float k = m * 0.045 * k_ev;
		float ph = TIME * (9.0 + bass * 8.0);
		p += vec2(sin(p.y * 7.0 + ph), sin(p.x * 6.0 - ph * 1.1)) * k;
		p *= vec2(1.0 + sin(ph * 0.5) * k * 3.0, 1.0 - sin(ph * 0.5) * k * 3.0);
	} else {
		// 16 Black Hole: a gravity lens opens in the middle, pulling the stage into an Einstein ring
		float k = m * 0.08 * k_ev * (1.0 + sub * 0.5);
		p = rot2d(p, k * 3.0 / (r + 0.08)) * (1.0 + k / (r * r + 0.015));
	}
	return p;
}

// ==================== VERTEX SHADER (PRECOMPUTE) =====================
void vertex() {
	int c_bg, c_fg, c_par, c_kal_seg, c_kal_tgt, c_cam, c_sub_var, c_preset;
	bool c_kal_on;
	float c_rough, c_round, c_bg_sc, c_bg_ang, c_fg_sc;
	resolve_active_config(
		c_bg, c_fg, c_par,
		c_kal_on, c_kal_seg, c_kal_tgt,
		c_cam, c_rough, c_round,
		c_bg_sc, c_bg_ang, c_fg_sc, c_sub_var, c_preset
	);
	v_cfg_styles = ivec4(c_bg, c_fg, c_par, c_cam);
	v_cfg_misc = ivec4(c_kal_seg, c_kal_tgt, c_sub_var, c_preset);
	v_cfg_look = vec4(c_rough, c_round, c_bg_sc, c_bg_ang);
	v_cfg_fg = vec2(c_fg_sc, c_kal_on ? 1.0 : 0.0);

	float sub = shape_band(avg_bands(0, 1), gain_sub);
	float bass = shape_band(avg_bands(1, 3), gain_bass);
	float lowm = shape_band(avg_bands(3, 6), gain_lowmid);
	float midb = shape_band(avg_bands(6, 9), gain_mid);
	float himid = shape_band(avg_bands(9, 12), gain_highmid);
	float high_pk = shape_band(avg_peaks(12, 15), gain_treble_peaks);
	float tot_e = (sub + bass + lowm + midb + himid + high_pk) / 6.0;

	vec2 flip_st = get_flip_state(TIME, flip_interval, flip_duration, flip_overshoot);
	float flip_angle = flip_st.x;
	float flip_motion = flip_st.y;

	float flash_trig = clamp(high_pk * outline_flash_amount + flip_motion * 0.8, 0.0, 1.0);
	float cam_zoom = 1.0 - (bass * 0.6 + sub * 0.4) * bass_zoom_punch + flip_motion * 0.08;
	float cam_tilt = sin(TIME * 7.0) * sub * bass_tilt_punch;

	v_audio_a = vec4(sub, bass, lowm, midb);
	v_audio_b = vec4(himid, high_pk, tot_e, flash_trig);
	v_cam_state = vec4(flip_angle, flip_motion, cam_zoom, cam_tilt);

	float t = TIME * idle_speed;
	float br = idle_breath;
	float wt = TIME * wedge_wobble_speed;
	float wa = wedge_wobble_amount;
	float mw = wedge_music_wobble;
	float S = size_scale;

	float sz_br = S * size_bottom_right;
	float rc_br = react_bottom_right;
	v_len_br = vec4(
		sz_br * (0.60 + rc_br * 0.36 * sub + 0.03 * br * sin(t * 0.33)),
		sz_br * (0.45 + rc_br * 0.32 * bass),
		sz_br * (0.30 + rc_br * 0.26 * midb),
		sz_br * (0.13 + rc_br * 0.34 * high_pk)
	);
	v_rot_br = vec4(
		sin(wt * 1.1 + 0.0) * wa + sin(wt * 3.0) * sub * mw,
		sin(wt * 1.3 + 1.2) * wa - cos(wt * 2.5) * bass * mw,
		sin(wt * 1.5 + 2.4) * wa + sin(wt * 3.5) * midb * mw,
		sin(wt * 1.9 + 3.6) * wa * 1.3 + high_pk * mw
	);

	float sz_tl = S * size_top_left;
	float rc_tl = react_top_left;
	float sz_tr = S * size_top_right;
	float rc_tr = react_top_right;
	v_len_corners = vec4(
		sz_tl * (0.52 + rc_tl * 0.40 * bass + 0.03 * br * sin(t * 0.31)),
		sz_tl * (0.28 + rc_tl * 0.32 * lowm),
		sz_tr * (0.40 + rc_tr * 0.36 * midb + 0.03 * br * sin(t * 0.27 + 1.0)),
		sz_tr * (0.18 + rc_tr * 0.26 * himid)
	);
	v_rot_corners = vec4(
		sin(wt * 1.0 + 0.5) * wa + bass * mw * sin(wt * 2.2),
		sin(wt * 1.4 + 2.1) * wa - lowm * mw * cos(wt * 2.8),
		cos(wt * 1.2 + 1.0) * wa + midb * mw,
		cos(wt * 1.6 + 2.8) * wa - himid * mw
	);

	float sz_bl = S * size_bottom_left;
	float rc_bl = react_bottom_left;
	float sz_se = S * size_side_edges;
	float rc_se = react_side_edges;
	v_len_bl_side = vec4(
		sz_bl * (0.44 + rc_bl * 0.36 * lowm + 0.03 * br * sin(t * 0.29 + 2.0)),
		sz_bl * (0.22 + rc_bl * 0.28 * himid),
		sz_se * (0.12 + rc_se * 0.22 * himid),
		sz_se * (0.12 + rc_se * 0.20 * midb)
	);
	v_rot_bl_side = vec4(
		sin(wt * 1.15 + 3.0) * wa - lowm * mw,
		sin(wt * 1.55 + 4.5) * wa + himid * mw,
		sin(wt * 1.7) * wa * 1.2,
		cos(wt * 1.8) * wa * 1.2
	);
}

// =====================================================================
//         24 HARMONIOUS BACKGROUND STYLES (bg_style 0..23)
// =====================================================================

// Clock of a style's own animation (morphing, sweeping, pulsing), separate from the drift.
// Same convention as the Music Icons mosaic: bg_geo_morph_speed 0 still moves at 0.8x the drift.
float bg_morph(float bt) {
	return bt * (0.8 + bg_geo_morph_speed);
}

// Accent colour of a frequency band group (0..3 -> c1..c4).
vec3 bg_accent(int i, vec3 c1, vec3 c2, vec3 c3, vec3 c4) {
	return (i == 0) ? c1 : ((i == 1) ? c2 : ((i == 2) ? c3 : c4));
}

// --- BG 0: Topographic Waves with Golden Ratio Harmonic Frequencies & Cartographic Index Lines ---
float topo_field(vec2 uv, float time) {
	vec2 q = uv;
	q.x += INV_PHI2 * sin(uv.y * PHI + time * 0.45);
	q.y += INV_PHI2 * cos(uv.x * INV_PHI * 2.0 - time * 0.38);

	float v = sin(q.x * PHI + time * 0.3);
	v += cos(q.y * PHI - time * 0.25);
	v += INV_PHI * sin((q.x + q.y) * 1.3 + time * 0.2);
	v += INV_PHI2 * cos((q.x - q.y) * 2.1 - time * 0.35);
	return v * 0.26;
}

vec3 draw_topographic_bg(vec3 col, vec3 pat_col, vec2 p_bg, float bt, float aa, float bass, float sub, float sc_m) {
	float w_scale = bg_wave_scale * sc_m;
	vec2 uv_topo = p_bg * w_scale + vec2(bt * 0.22, -bt * 0.14);
	float f = topo_field(uv_topo, bt + bass * 0.14 * bg_music_reactivity);

	float phase = f * bg_contour_density + sub * 0.22 * bg_music_reactivity;
	float fw = max(fwidth(phase), 0.002 * bg_contour_density * w_scale);
	float dist_to_iso = (abs(fract(phase) - 0.5) / fw) * aa * 1.30;

	// Cartographic hierarchy: every 4th contour is a bold Master Index Line (1.75x thicker)
	float is_index = smoothstep(0.35, 0.48, abs(fract(phase * 0.25) - 0.5));
	float lw = outline_width * bg_line_width * mix(0.72, 1.45, is_index) * (1.0 + bass * 0.22);
	float iso_line = cov(dist_to_iso - lw * 0.5, aa);

	float alt_band = smoothstep(-0.1, 0.1, sin(phase * PI_VAL));
	col = mix(col, pat_col, alt_band * bg_band_tint * bg_pattern_opacity);
	col = mix(col, pat_col, iso_line * bg_pattern_opacity);
	return col;
}

// --- BG 1: Bauhaus & Swiss Modular Grid (Golden Ratio Subdivisions & Kandinsky Arcs) ---
vec3 draw_geometric_bg(vec3 col, vec3 pat_col, vec2 p_bg, float bt, float aa, vec4 aud_a, vec4 aud_b, float sc_m, float ang_a) {
	float bass = aud_a.y;
	float midb = aud_a.w;
	float high_pk = aud_b.y;
	float scale = bg_geo_scale * sc_m;
	vec2 uv = rot2d(p_bg, bg_geo_angle + ang_a) * scale + vec2(bt * 0.30, -bt * 0.19);
	vec2 cell_id = floor(uv);
	if (bg_row_step_dance > 0.001) {
		uv.x += mod(cell_id.y, 2.0) * bg_row_step_dance * bass * 0.38;
		cell_id = floor(uv);
	}
	vec2 gv = fract(uv) - 0.5;

	float h = hash21(cell_id);
	float h2 = fract(h * 31.415);

	float morph_t = bt * bg_geo_morph_speed + h * TAU_VAL + bass * 0.28 * bg_music_reactivity;
	float quarter_turns = floor(morph_t) + smoothstep(0.78, 1.0, fract(morph_t));
	float tile_ang = floor(h * 4.0) * 1.5707963 + quarter_turns * 1.5707963;
	vec2 lv = rot2d(gv, tile_ang);

	float lw = (outline_width * bg_line_width) * scale;
	float aa_cell = aa * scale;

	float d_line = 1e5;
	float fill_mask = 0.0;

	if (h2 < 0.38) {
		// Dual Smith-Truchet arcs with Golden Ratio inner ring (0.382)
		float r1 = length(lv - vec2(0.5, 0.5)) - 0.5;
		float r2 = length(lv + vec2(0.5, 0.5)) - 0.5;
		d_line = min(abs(r1), abs(r2));
		d_line = min(d_line, abs(abs(r1) - INV_PHI2 * 0.5 - midb * 0.04 * bg_music_reactivity));
		fill_mask = smoothstep(aa_cell, -aa_cell, min(r1, r2));
	} else if (h2 < 0.70) {
		// Swiss asymmetric Golden Ratio split (0.5 - 0.618 = -0.118) + Kandinsky disc
		float split_x = lv.x - (INV_PHI - 0.5);
		float disc = length(lv - vec2(-0.14, 0.0)) - (INV_PHI2 * 0.55 + bass * 0.04 * bg_music_reactivity);
		d_line = min(abs(split_x), abs(disc));
		fill_mask = smoothstep(aa_cell, -aa_cell, max(-split_x, disc));
	} else {
		// Concentric Bauhaus Square / Rhombus at Golden Ratio 0.309 radius
		float breath = INV_PHI * 0.5 + 0.03 * sin(bt * 2.0 + h * 10.0) + high_pk * 0.05 * bg_music_reactivity;
		float d_box = max(abs(lv.x), abs(lv.y)) - breath;
		float d_dia = (abs(lv.x) + abs(lv.y)) * INV_SQRT2 - breath * INV_PHI;
		d_line = min(abs(d_box), abs(d_dia));
		fill_mask = smoothstep(aa_cell, -aa_cell, d_dia);
	}

	float d_grid = 0.5 - max(abs(gv.x), abs(gv.y));
	d_line = min(d_line - lw * 0.48, d_grid - lw * 0.30);

	float cell_checker = mod(cell_id.x + cell_id.y, 2.0);
	float final_fill = mix(fill_mask, 1.0 - fill_mask, cell_checker);
	col = mix(col, pat_col, final_fill * bg_band_tint * bg_pattern_opacity);

	float line_cov = cov(d_line, aa_cell);
	col = mix(col, pat_col, line_cov * bg_pattern_opacity);
	return col;
}

// --- BG 2: 12-Glyph Musical Museum Mosaic (Refined Golden Ratio Padding & Proportions) ---
vec3 draw_music_icons_bg(vec3 col, vec3 pat_col, vec2 p_bg, vec2 center, float bt, float aa, vec4 aud_a, vec4 aud_b, float sc_m, float ang_a, vec3 c1, vec3 c2, vec3 c3, vec3 c4) {
	float sub = aud_a.x;
	float bass = aud_a.y;
	float lowm = aud_a.z;
	float midb = aud_a.w;
	float himid = aud_b.x;
	float high_pk = aud_b.y;
	float m_react = bg_music_reactivity;
	float base_sc = bg_geo_scale * sc_m;

	vec2 uv_base = rot2d(p_bg, bg_geo_angle + ang_a) * base_sc + vec2(bt * 0.30, -bt * 0.18);

	float row_idx = floor(uv_base.y);
	if (bg_row_step_dance > 0.001) {
		float step_dir = (mod(row_idx, 2.0) < 0.5) ? 1.0 : -1.0;
		uv_base.x += step_dir * bg_row_step_dance * (bass * 0.28 + sin(bt * 3.0 + row_idx) * 0.05);
	}

	vec2 mega_id = floor(uv_base * 0.5);
	float h_mega = hash21(mega_id + vec2(19.3, 7.1));
	bool is_mega = (h_mega < bg_megatile_chance);

	vec2 uv = is_mega ? (uv_base * 0.5) : uv_base;
	float eff_scale = is_mega ? (base_sc * 0.5) : base_sc;
	vec2 cell_id = floor(uv);
	vec2 gv = fract(uv) - 0.5;

	float h = hash21(cell_id + (is_mega ? vec2(100.0) : vec2(0.0)));
	int max_icons = clamp(bg_icon_variety, 6, 12);
	int icon_id = int(mod(floor(h * 23.0) + abs(cell_id.x) * 2.0 + abs(cell_id.y) * 3.0, float(max_icons)));

	int band_slot = int(mod(float(icon_id), 6.0));
	float cell_energy = (band_slot == 0) ? sub : ((band_slot == 1) ? bass : ((band_slot == 2) ? lowm : ((band_slot == 3) ? midb : ((band_slot == 4) ? himid : high_pk))));

	float anim_t = bt * (0.8 + bg_geo_morph_speed);
	float beat_snap = (mod(cell_id.x + cell_id.y, 2.0) < 0.5 ? 1.0 : -1.0) * sub * 0.11 * m_react;
	float gentle_sway = sin(anim_t + h * TAU_VAL) * 0.07 + beat_snap;
	// Golden Ratio breathing room: scale icons so they sit comfortably inside the 0.618 inner zone of the tile!
	float scale_pop = 1.16 / (1.0 + cell_energy * 0.10 * m_react);
	vec2 lv = rot2d(gv * scale_pop, gentle_sway);

	float lw = (outline_width * bg_line_width) * eff_scale;
	float aa_cell = aa * eff_scale;

	if (bg_bass_shockwave > 0.001) {
		float dist_c = length(p_bg - center);
		float wave_r = fract(TIME * 0.65) * 1.4;
		float ring_hit = smoothstep(0.18, 0.0, abs(dist_c - wave_r)) * bass * bg_bass_shockwave;
		lw *= (1.0 + ring_hit * 1.1);
	}

	float d_outline = 1e5;
	float d_fill_shape = 1e5;

	if (icon_id == 0) {
		// 1. GIRADISCHI (Golden Ratio Platter 0.34, Groove 0.21, Label 0.13)
		float r = length(lv);
		float platter = r - (0.34 + sub * 0.025 * m_react);
		float label = r - (0.13 + bass * 0.03 * m_react);
		float groove = abs(r - (0.21 + 0.015 * sin(anim_t * 4.0 - r * 16.0 * sub)));
		vec2 arm_pivot = vec2(0.33, -0.31);
		vec2 arm_tip = vec2(0.18 + (0.025 * sin(anim_t * 2.0) + high_pk * 0.05 * m_react), 0.15);
		float arm = min(sd_seg(lv, arm_pivot, arm_tip), length(lv - arm_pivot) - 0.045);
		d_fill_shape = max(platter, -label);
		d_outline = min(min(abs(platter), abs(label)), min(groove, arm));

	} else if (icon_id == 1) {
		// 2. AUDIOCASSETTA (1.618:1 Golden Rectangle Shell 0.36 x 0.222)
		float shell = sd_round_box(lv, vec2(0.36, 0.222 + sub * 0.012 * m_react), 0.03);
		vec2 rp = vec2(abs(lv.x) - 0.145, lv.y + 0.015);
		vec2 rp_rot = rot2d(rp, anim_t * 2.5 + (bass + midb) * 1.6 * m_react);
		float reels = length(rp) - 0.072;
		float spokes = min(abs(rp_rot.x), abs(rp_rot.y)) - 0.014;
		reels = max(reels, -spokes);
		float head_trap = sd_box(lv - vec2(0.0, 0.165), vec2(0.18 - lv.y * 0.25, 0.055));
		d_fill_shape = max(shell, -(length(rp) - 0.088));
		d_outline = min(min(abs(shell), abs(reels)), abs(head_trap));

	} else if (icon_id == 2) {
		// 3. NOTA MUSICALE CROMA
		vec2 np = lv - vec2(0.0, 0.025 * sin(anim_t * 3.0) - bass * 0.035 * m_react);
		vec2 head_p = rot2d(np - vec2(-0.07, 0.15), -0.35);
		float note_head = length(head_p * vec2(1.0, 1.38)) - 0.125;
		float stem = sd_seg(np, vec2(0.025, 0.15), vec2(0.025, -0.25));
		float fl_open = himid * 0.05 * m_react;
		float flag1 = sd_seg(np, vec2(0.025, -0.25), vec2(0.20 + fl_open, -0.11 - fl_open));
		float flag2 = sd_seg(np, vec2(0.025, -0.15), vec2(0.18 + fl_open, -0.03));
		d_fill_shape = note_head;
		d_outline = min(min(abs(note_head), stem), min(flag1, flag2));

	} else if (icon_id == 3) {
		// 4. MICROFONO STUDIO RETRO + ONDE VOCALI
		float cap = sd_seg(lv, vec2(0.0, -0.19), vec2(0.0, -0.04)) - 0.105;
		float grill = max(cap, abs(sin(lv.y * 36.0)) * 0.024 - 0.008);
		float mount_arc = max(abs(length(lv - vec2(0.0, -0.04)) - 0.165), lv.y + 0.04);
		float stand = min(sd_seg(lv, vec2(0.0, 0.125), vec2(0.0, 0.29)), sd_seg(lv, vec2(-0.13, 0.29), vec2(0.13, 0.29)));
		float wave_r = 0.23 + midb * 0.07 * m_react;
		float vox_wave = max(abs(length(lv - vec2(0.0, -0.11)) - wave_r), -abs(lv.x) + 0.14);
		d_fill_shape = cap;
		d_outline = min(min(abs(cap), grill), min(mount_arc, min(stand, vox_wave)));

	} else if (icon_id == 4) {
		// 5. CHITARRA / CASSA ACUSTICA (1 : 0.618 Body Bouts)
		vec2 gp = rot2d(lv, -0.45);
		float pump = bass * 0.035 * m_react;
		float upper_bout = length(gp - vec2(0.0, -0.04)) - (0.125 + pump * INV_PHI);
		float lower_bout = length(gp - vec2(0.0, 0.14)) - (0.195 + pump);
		float body = smin(upper_bout, lower_bout, 0.04);
		float sound_hole = length(gp - vec2(0.0, 0.05)) - (0.058 + sub * 0.025 * m_react);
		float neck = sd_seg(gp, vec2(0.0, -0.34), vec2(0.0, 0.21));
		d_fill_shape = max(body, -sound_hole);
		d_outline = min(min(abs(body), abs(sound_hole)), neck);

	} else if (icon_id == 5) {
		// 6. CHIAVE DI VIOLINO BAUHAUS
		float spine = sd_seg(lv, vec2(-0.02, -0.32), vec2(-0.02, 0.28));
		float top_loop = max(abs(length(lv - vec2(0.02, -0.15)) - 0.105), -(lv.x + 0.02));
		float bot_belly = abs(length(lv - vec2(0.0, 0.09)) - (0.155 + bass * 0.025 * m_react));
		float inner_curl = length(lv - vec2(0.03, 0.11)) - (0.055 + high_pk * 0.02 * m_react);
		float tail_dot = length(lv - vec2(-0.08, 0.28)) - 0.038;
		d_fill_shape = min(inner_curl, tail_dot);
		d_outline = min(min(spine, top_loop), min(bot_belly, min(abs(inner_curl), abs(tail_dot))));

	} else if (icon_id == 6) {
		// 7. CUFFIE DA DJ
		float squeeze = bass * 0.04 * m_react;
		float headband = max(abs(length(lv - vec2(0.0, 0.04)) - 0.26), lv.y - 0.04);
		vec2 cup_p = vec2(abs(lv.x) - (0.23 - squeeze), lv.y - 0.07);
		float cups = sd_round_box(cup_p, vec2(0.065, 0.125), 0.03);
		d_fill_shape = cups;
		d_outline = min(headband, abs(cups));

	} else if (icon_id == 7) {
		// 8. MIXER A 3 FADER
		float tracks = min(sd_seg(lv, vec2(-0.19, -0.25), vec2(-0.19, 0.25)), min(sd_seg(lv, vec2(0.0, -0.25), vec2(0.0, 0.25)), sd_seg(lv, vec2(0.19, -0.25), vec2(0.19, 0.25))));
		float y1 = mix(0.15, -0.17, clamp(bass * m_react, 0.0, 1.0));
		float y2 = mix(0.15, -0.17, clamp(midb * m_react, 0.0, 1.0));
		float y3 = mix(0.15, -0.17, clamp(himid * m_react, 0.0, 1.0));
		float knobs = min(sd_round_box(lv - vec2(-0.19, y1), vec2(0.06, 0.038), 0.01), min(sd_round_box(lv - vec2(0.0, y2), vec2(0.06, 0.038), 0.01), sd_round_box(lv - vec2(0.19, y3), vec2(0.06, 0.038), 0.01)));
		d_fill_shape = knobs;
		d_outline = min(tracks, abs(knobs));

	} else if (icon_id == 8) {
		// 9. OTTAVA DI PIANOFORTE
		float frame = sd_round_box(lv, vec2(0.32, 0.24), 0.025);
		float divs = min(sd_seg(lv, vec2(-0.105, -0.24), vec2(-0.105, 0.24)), sd_seg(lv, vec2(0.105, -0.24), vec2(0.105, 0.24)));
		float bkeys = min(sd_box(lv - vec2(-0.105, -0.08 + midb * 0.025 * m_react), vec2(0.05, 0.15)), sd_box(lv - vec2(0.105, -0.08 + himid * 0.025 * m_react), vec2(0.05, 0.15)));
		d_fill_shape = bkeys;
		d_outline = min(min(abs(frame), divs), abs(bkeys));

	} else if (icon_id == 9) {
		// 10. DIAPASON ARMONICO
		float buzz = sin(TIME * 40.0) * 0.02 * high_pk * m_react;
		float handle = sd_seg(lv, vec2(0.0, 0.06), vec2(0.0, 0.30));
		float base_u = max(abs(length(lv - vec2(0.0, -0.04)) - 0.115), -(lv.y + 0.04));
		float prongs = min(sd_seg(lv, vec2(-0.115 - buzz, -0.04), vec2(-0.115 + buzz, -0.29)), sd_seg(lv, vec2(0.115 + buzz, -0.04), vec2(0.115 - buzz, -0.29)));
		float tip = length(vec2(abs(lv.x) - 0.115, lv.y + 0.29)) - 0.032;
		d_fill_shape = tip;
		d_outline = min(min(handle, base_u), prongs);

	} else if (icon_id == 10) {
		// 11. METRONOMO MECCANICO
		float body_tri = sd_equilateral_triangle(lv - vec2(0.0, 0.09), 0.31);
		float pend_ang = sin(anim_t * 3.0) * (0.40 + bass * 0.22 * m_react);
		vec2 pend_top = rot2d(vec2(0.0, -0.24), pend_ang) + vec2(0.0, 0.18);
		float arm = sd_seg(lv, vec2(0.0, 0.18), pend_top);
		float weight = sd_round_box(lv - mix(vec2(0.0, 0.18), pend_top, INV_PHI), vec2(0.048, 0.035), 0.01);
		d_fill_shape = weight;
		d_outline = min(abs(body_tri), min(arm, abs(weight)));

	} else {
		// 12. VINILE 45 GIRI CON SPIDER INSERT
		float r = length(lv);
		float outer = r - 0.33;
		float hole = r - 0.12;
		float spider = abs(r - (0.075 + 0.025 * cos(atan(lv.y, lv.x) * 3.0 + anim_t * 2.0)));
		d_fill_shape = max(outer, -hole);
		d_outline = min(abs(outer), min(abs(hole), spider));
	}

	float d_grid = 0.5 - max(abs(gv.x), abs(gv.y));
	// Hierarchy: tile grid line is subtle (0.28x), icon line is crisp (0.50x)
	float d_line = min(d_outline - lw * 0.48, d_grid - lw * 0.24);

	if (bg_launchpad_glow > 0.001) {
		vec3 pad_col = (band_slot == 0) ? c1 : ((band_slot == 1) ? c2 : ((band_slot == 2) ? c3 : c4));
		float cell_box = cov(sd_round_box(gv, vec2(0.45), 0.04), aa_cell);
		float glow_amt = clamp(cell_energy * bg_launchpad_glow * 0.26, 0.0, 0.42) * bg_pattern_opacity;
		col = mix(col, mix(pat_col, pad_col, 0.58), cell_box * glow_amt);
	}

	if (bg_tile_relief_shadow > 0.001 && cell_energy > 0.15) {
		float d_sh = d_fill_shape + bg_tile_relief_shadow * eff_scale * cell_energy;
		col = mix(col, outline_color.rgb, cov(d_sh, aa_cell) * 0.22 * bg_pattern_opacity);
	}

	float fill_cov = cov(d_fill_shape, aa_cell);
	col = mix(col, pat_col, fill_cov * bg_band_tint * (1.35 + cell_energy * 0.75) * bg_pattern_opacity);

	float line_cov = cov(d_line, aa_cell);
	col = mix(col, pat_col, line_cov * bg_pattern_opacity);
	return col;
}

// --- BG 3: Vinyl Microgrooves & Golden Angle (137.5°) Phyllotaxis Spiral ---
vec3 draw_vinyl_grooves_bg(vec3 col, vec3 pat_col, vec2 p_bg, vec2 center, float bt, float aa, vec4 aud_a, vec4 aud_b, float sc_m, int sub_var) {
	vec2 q = (p_bg - center) * sc_m;
	float r = length(q);
	float a = atan(q.y, q.x);
	float bass = aud_a.y;
	float sub = aud_a.x;
	float lw = outline_width * bg_line_width;

	if (sub_var == 2 || sub_var == 4) {
		// Golden Angle (137.508 deg) Phyllotaxis sunflower: every seed is tested within a local window
		const int N = 144;
		float d_best = 1e5;
		for (int i = 0; i < N; i++) {
			float fi = float(i) + 0.5;
			float sr = sqrt(fi / float(N)) * 1.08;
			float sa = fi * GOLDEN_ANGLE + bt * 0.25;
			vec2 dd = q - vec2(cos(sa), sin(sa)) * sr;
			if (abs(dd.x) > 0.16 || abs(dd.y) > 0.16) continue;
			float b_v = band_at(int(mod(float(i), 16.0))) * bg_music_reactivity;
			float rad = (0.030 + 0.050 * b_v) * (0.45 + 0.75 * sr);
			d_best = min(d_best, length(dd) - rad);
		}
		col = mix(col, pat_col, cov(d_best, aa) * bg_band_tint * 2.4 * bg_pattern_opacity);
		col = mix(col, pat_col, cov(abs(d_best) - lw * 0.45, aa) * bg_pattern_opacity);
		return col;
	}

	int b_idx = int(clamp(floor(r * 16.0), 0.0, 15.0));
	float b_val = band_at(b_idx) * bg_music_reactivity;
	float deform = sin(a * 6.0 + bt * 1.4 + float(b_idx)) * 0.014 * b_val + cos(a * 10.0 - bt * 2.0) * 0.008 * sub;

	float groove_freq = bg_contour_density * 2.8;
	float phase = (r + deform) * groove_freq - bt * 0.35;
	// Realistic LP Track Gaps: every 5th groove is a wider silent track-separator band!
	float track_gap = smoothstep(0.42, 0.49, abs(fract(phase * 0.2) - 0.5));
	float d_groove = (abs(fract(phase) - 0.5) / groove_freq) * mix(1.0, 1.8, track_gap);

	float sheen = pow(0.5 + 0.5 * sin(a * 2.0 - bt * 0.7), 4.0) * 0.38;
	float strobe_ring = max(abs(r - INV_PHI * 0.72) - 0.010, abs(sin(a * 32.0 + TIME * 7.0)) - 0.42);

	col = mix(col, pat_col, sheen * bg_band_tint * 2.0 * bg_pattern_opacity);
	col = mix(col, pat_col, cov(min(d_groove - lw * 0.45, strobe_ring), aa) * bg_pattern_opacity);
	if (r < 0.16 + bass * 0.02) {
		col = mix(col, pat_col, cov(abs(r - 0.095) - 0.065, aa) * bg_band_tint * 2.2 * bg_pattern_opacity);
	}
	return col;
}

// --- BG 4: Unknown Pleasures Ridges (Joy Division pulsar plot: full-width occluding ridgelines) ---
// FIXED: the ridges were tiny flat dashes. Now each ridge rises several row pitches in the middle,
// so the front ones really hide the back ones; bg_contour_density = rows, bg_geo_scale = jaggedness.
vec3 draw_horizon_spectrogram_bg(vec3 col, vec3 pat_col, vec2 p_bg, float bt, float aa, vec4 aud_a, vec4 aud_b, float sc_m, float ang_a) {
	vec2 ctr = rect_size / (2.0 * min(rect_size.x, rect_size.y));
	float mt = bg_morph(bt);
	vec2 q = rot2d(p_bg - ctr, (bg_geo_angle + ang_a) * 0.5) / max(sc_m, 0.2);
	vec3 bgc = col;
	float rows = clamp(bg_contour_density * 2.2, 6.0, 30.0);
	float pitch = (2.0 * ctr.y + 0.4) / rows;
	float lw = max(outline_width * bg_line_width * 0.6, aa * 0.4);
	float step_t = bt * 0.5;
	float scroll = fract(step_t);
	float row_off = floor(step_t);
	float jag = 0.6 + bg_geo_scale * 0.25;

	float xn = clamp(q.x / (2.0 * ctr.x) + 0.5, 0.0, 0.999);
	float b_here = shape_band(band_at(int(xn * 16.0)), 1.1) * bg_music_reactivity;
	float env = exp(-pow(q.x / (ctr.x * 0.42), 2.0));
	float dqx = max(abs(dFdx(q.x)), 1e-6);

	// from the back (top, k=0) to the front (bottom): each ridge hides the ones above it
	for (int k = 0; k < 32; k++) {
		if (float(k) > rows + 1.0) { break; }
		float rid = float(k) - row_off;                 // stable identity while scrolling
		float base_y = -ctr.y - 0.2 + (float(k) + scroll) * pitch;
		float n = 0.55 * sin(q.x * 9.0 * jag + rid * 1.7 + mt * 0.9)
			+ 0.30 * sin(q.x * 23.0 * jag - rid * 2.9 + mt * 1.6)
			+ 0.15 * sin(q.x * 47.0 * jag + rid * 4.1 - mt * 2.3);
		n = clamp(0.5 + 0.5 * n, 0.0, 1.0);
		float h = pitch * (0.12 * n + env * n * n * (1.4 + 3.2 * b_here));
		float y_r = base_y - h;

		// line thickness measured across the ridge, not vertically
		float slope = dFdx(y_r) / dqx;
		float d_line = abs(q.y - y_r) / sqrt(1.0 + slope * slope);
		vec3 fill = mix(bgc, pat_col, bg_band_tint * 0.6 * (1.0 - n * env));
		col = mix(col, fill, cov(y_r - q.y, aa));
		col = mix(col, pat_col, cov(d_line - lw, aa) * bg_pattern_opacity);
	}
	return col;
}

// --- BG 5: Audio PCB & Moog Modular Synth Panel (Golden Ratio Pots & Patch Sockets) ---
vec3 draw_pcb_synth_bg(vec3 col, vec3 pat_col, vec2 p_bg, float bt, float aa, vec4 aud_a, vec4 aud_b, float sc_m, float ang_a) {
	float scale = bg_geo_scale * sc_m;
	vec2 uv = rot2d(p_bg, bg_geo_angle + ang_a) * scale + vec2(bt * 0.18, -bt * 0.12);
	vec2 cell_id = floor(uv);
	vec2 gv = fract(uv) - 0.5;
	float h = hash21(cell_id);
	float aa_cell = aa * scale;
	float lw = outline_width * bg_line_width * scale;

	int b_idx = int(mod(abs(cell_id.x * 3.0 + cell_id.y * 5.0), 16.0));
	float sig = band_at(b_idx) * bg_music_reactivity;

	vec2 lv = rot2d(gv, floor(h * 4.0) * 1.5707963);
	float d_trace = 1e5;
	float d_fill = 1e5;

	if (fract(h * 13.7) < 0.52) {
		float t1 = sd_seg(lv, vec2(-0.5, 0.0), vec2(-0.12, 0.0));
		float t2 = sd_seg(lv, vec2(0.08, 0.08), vec2(0.36, 0.36));
		float pad = length(lv) - (0.14 + sig * 0.025);
		float hole = length(lv) - 0.058;
		d_trace = min(min(t1, t2), abs(pad));
		d_fill = max(pad, -hole);
	} else {
		// Moog Rotary Potentiometer with calibrated outer tick ring (1 : 0.618 ratio)
		float outer_scale = abs(length(lv) - 0.34);
		float knob = length(lv) - 0.21;
		float ang = mix(-2.3, 2.3, clamp(sig, 0.0, 1.0)) + sin(bt + h * 6.0) * 0.25;
		vec2 dir = vec2(sin(ang), -cos(ang));
		float tick = sd_seg(lv, dir * 0.06, dir * 0.21);
		d_trace = min(outer_scale, min(abs(knob), tick));
		d_fill = knob;
	}

	float d_panel = 0.5 - max(abs(gv.x), abs(gv.y));
	d_trace = min(d_trace - lw * 0.45, d_panel - lw * 0.22);

	col = mix(col, pat_col, cov(d_fill, aa_cell) * bg_band_tint * (1.1 + sig * 0.9) * bg_pattern_opacity);
	col = mix(col, pat_col, cov(d_trace, aa_cell) * bg_pattern_opacity);
	return col;
}

// --- BG 6: Studio LED Spectrum & Disco Dancefloor Tiles (Beveled Golden Ratio Pads) ---
vec3 draw_led_matrix_bg(vec3 col, vec3 pat_col, vec2 p_bg, float bt, float aa, vec4 aud_a, vec4 aud_b, float sc_m, float ang_a, vec3 c1, vec3 c2, vec3 c3, vec3 c4) {
	float scale = bg_geo_scale * sc_m * 1.45;
	vec2 uv = rot2d(p_bg, (bg_geo_angle + ang_a) * 0.25) * scale;
	vec2 cell_id = floor(uv);
	vec2 gv = fract(uv) - 0.5;
	float aa_cell = aa * scale;
	float lw = outline_width * bg_line_width * scale;

	int col_band = int(mod(abs(cell_id.x), 16.0));
	float lvl = shape_band(band_at(col_band), 1.15) * bg_music_reactivity;
	float pk = shape_band(peak_at(col_band), 1.15) * bg_music_reactivity;

	float row_norm = fract((-cell_id.y + bt * 0.45) * 0.125);
	bool is_lit = (row_norm < clamp(lvl * 0.85, 0.08, 0.95));
	bool is_peak = (abs(row_norm - clamp(pk * 0.85, 0.08, 0.95)) < 0.08);

	// Golden ratio pill aspect 0.382 x 0.236
	vec2 b_sz = is_lit ? vec2(0.38, 0.26) : vec2(0.30, 0.20);
	float d_pill = sd_round_box(gv, b_sz, 0.06);
	float d_inner = sd_round_box(gv, b_sz * INV_PHI, 0.03);
	float fill_mult = is_peak ? 2.8 : (is_lit ? 1.75 : 0.32);

	vec3 tile_tint = is_peak ? c4 : (is_lit ? mix(pat_col, c2, 0.35) : pat_col);
	col = mix(col, tile_tint, cov(d_pill, aa_cell) * bg_band_tint * fill_mult * bg_pattern_opacity);
	col = mix(col, pat_col, cov(min(abs(d_pill), abs(d_inner)) - lw * 0.42, aa_cell) * bg_pattern_opacity);
	return col;
}

// --- BG 7: True Over/Under Braided Cassette Tape Ribbons (With Cross-Occlusion) ---
vec3 draw_braided_tape_bg(vec3 col, vec3 pat_col, vec2 p_bg, float bt, float aa, vec4 aud_a, vec4 aud_b, float sc_m, float ang_a) {
	float scale = bg_wave_scale * sc_m;
	vec2 uv = rot2d(p_bg, bg_geo_angle + ang_a) * scale;
	float bass = aud_a.y * bg_music_reactivity;
	float midb = aud_a.w * bg_music_reactivity;

	float w1 = sin(uv.x * 2.0 + bt * 1.1) * (0.32 + bass * 0.10);
	float w2 = cos(uv.y * 2.0 - bt * 0.9) * (0.32 + midb * 0.10);

	float d1 = abs(fract(uv.y - w1) - 0.5);
	float d2 = abs(fract(uv.x - w2) - 0.5);
	float rib_w = 0.115 + aud_a.x * 0.025 * bg_music_reactivity;
	float lw = outline_width * bg_line_width * scale;
	float aa_s = aa * scale;

	// Center stripe inside each magnetic tape ribbon (Golden Ratio 0.382 width)
	float s1_edge = min(abs(d1 - rib_w), abs(d1 - rib_w * INV_PHI2));
	float s2_edge = min(abs(d2 - rib_w), abs(d2 - rib_w * INV_PHI2));

	// Over/under weaving: alternate which ribbon is on top based on cell parity!
	float parity = mod(floor(uv.x - w2) + floor(uv.y - w1), 2.0);
	float top_d = (parity < 0.5) ? (d1 - rib_w) : (d2 - rib_w);
	float bot_d = (parity < 0.5) ? (d2 - rib_w) : (d1 - rib_w);
	float top_e = (parity < 0.5) ? s1_edge : s2_edge;
	float bot_e = (parity < 0.5) ? s2_edge : s1_edge;

	// Draw bottom ribbon first, occluded by top ribbon + cast shadow
	float mask_top = cov(top_d - lw * 0.8, aa_s);
	col = mix(col, pat_col, cov(bot_d, aa_s) * (1.0 - mask_top * 0.75) * bg_band_tint * 1.3 * bg_pattern_opacity);
	col = mix(col, pat_col, cov(bot_e - lw * 0.45, aa_s) * (1.0 - mask_top) * bg_pattern_opacity);

	// Draw top ribbon
	col = mix(col, pat_col, cov(top_d, aa_s) * bg_band_tint * 1.85 * bg_pattern_opacity);
	col = mix(col, pat_col, cov(top_e - lw * 0.48, aa_s) * bg_pattern_opacity);
	return col;
}

// --- BG 8: Scrolling Sheet Music (readable staves, quarter/half/eighth notes that hop with their band) ---
// FIXED: the staff lines were thinner than a pixel and the notes floated off the staff. Now the notes
// sit on lines and spaces, stems point the right way, and alternate staves scroll in opposite directions.
vec3 draw_sheet_music_bg(vec3 col, vec3 pat_col, vec2 p_bg, float bt, float aa, vec4 aud_a, vec4 aud_b, float sc_m, float ang_a) {
	float scale = bg_wave_scale * sc_m * 1.7;
	float mt = bg_morph(bt);
	vec2 uv = rot2d(p_bg, bg_geo_angle + ang_a) * scale;
	float staff_id = floor(uv.y);
	uv.x += bt * 0.45 * (mod(staff_id, 2.0) * 2.0 - 1.0);
	uv.y += sin(uv.x * 0.9 - mt * 0.8 + staff_id) * 0.04;
	float sy = fract(uv.y) - 0.5;
	float aa_s = aa * scale;
	float lw = max(outline_width * bg_line_width * scale * 0.9, aa_s * 0.7);
	const float GAP = 0.075;                     // distance between two staff lines

	// 5 staff lines, each trembling with its own band
	float d_lines = 1e5;
	for (int i = 0; i < 5; i++) {
		float fi = float(i) - 2.0;
		float b_v = band_at(i * 3) * bg_music_reactivity;
		float vib = sin(uv.x * 10.0 + mt * 12.0 + fi * 1.9) * 0.010 * b_v;
		d_lines = min(d_lines, abs(sy - fi * GAP - vib));
	}
	d_lines = max(d_lines, abs(sy) - 2.0 * GAP - lw);

	// Barline every 4 beats (2 uv units), a bold one every 4 bars
	float d_bar = abs(fract(uv.x * 0.5 + 0.5) - 0.5) * 2.0;
	float bold = (mod(floor(uv.x * 0.5 + 0.5), 4.0) < 0.5) ? 2.2 : 0.6;
	float d_barline = max(d_bar - lw * bold, abs(sy) - 2.0 * GAP);

	// One note per beat (0.5 uv units)
	float beat_id = floor(uv.x * 2.0);
	float bx = (fract(uv.x * 2.0) - 0.5) * 0.5;
	float h = hash21(vec2(beat_id, staff_id * 7.3));
	float step_n = floor(fract(h * 13.7) * 11.0) - 5.0;     // -5..5 half-gaps: lines and spaces
	int b_i = int(mod(step_n + 5.0 + staff_id * 3.0, 16.0));
	float hop = shape_band(band_at(b_i), 1.2) * bg_music_reactivity;
	float note_y = -step_n * GAP * 0.5 - hop * GAP * 0.6;
	vec2 np = vec2(bx, sy - note_y);
	float pop = 1.0 + hop * 0.25;

	float d_fill = 1e5;
	float d_line = 1e5;
	if (h > 0.16) {
		vec2 hp = rot2d(np, -0.38) * vec2(1.0, 1.45);
		float d_head = length(hp) - GAP * 0.66 * pop;
		bool hollow = fract(h * 5.31) < 0.25;
		float d_hole = length(rot2d(np, -0.38) * vec2(1.0, 2.6)) - GAP * 0.42 * pop;
		d_fill = hollow ? max(d_head, -d_hole) : d_head;
		// stem up on the right for low notes, down on the left for high ones
		float dir = (step_n > 0.0) ? 1.0 : -1.0;
		float sx = GAP * 0.62 * pop * -dir;
		vec2 tip = vec2(sx, dir * GAP * 3.4);
		d_line = sd_seg(np, vec2(sx, 0.0), tip) - lw * 0.55;
		if (fract(h * 9.13) < 0.4) {
			// eighth-note flag
			float d_flag = sd_seg(np, tip, tip + vec2(GAP * 0.9, -dir * GAP * 1.3)) - lw * 0.9;
			d_line = min(d_line, d_flag);
		}
	} else {
		// quarter rest: a little zig-zag block
		vec2 rp = np + vec2(0.0, note_y);
		float zig = abs(rp.x - 0.35 * GAP * sin(rp.y * 40.0)) - GAP * 0.18;
		d_fill = max(zig, abs(rp.y) - GAP * 1.4);
	}

	col = mix(col, pat_col, cov(d_lines - lw * 0.5, aa_s) * bg_pattern_opacity * 0.8);
	col = mix(col, pat_col, cov(d_barline, aa_s) * bg_pattern_opacity * 0.7);
	col = mix(col, pat_col, cov(d_fill, aa_s) * bg_pattern_opacity);
	col = mix(col, pat_col, cov(d_line, aa_s) * bg_pattern_opacity);
	return col;
}

// --- BG 9: 3D Pyramid Studio Foam & Woven Vox AC30 Diamond Grill ---
vec3 draw_acoustic_foam_bg(vec3 col, vec3 pat_col, vec2 p_bg, float bt, float aa, vec4 aud_a, vec4 aud_b, float sc_m, float ang_a) {
	float scale = bg_geo_scale * sc_m;
	vec2 uv = rot2d(p_bg, bg_geo_angle + ang_a) * scale + vec2(bt * 0.18, bt * 0.12);
	vec2 gv = fract(uv) - 0.5;
	float aa_cell = aa * scale;
	float lw = outline_width * bg_line_width * scale;

	vec2 apex_shift = vec2(sin(bt * 1.8), cos(bt * 1.5)) * (0.06 + aud_a.y * 0.10 * bg_music_reactivity);
	vec2 p = gv - apex_shift;
	float d_diag1 = abs(p.x - p.y) * INV_SQRT2;
	float d_diag2 = abs(p.x + p.y) * INV_SQRT2;
	float d_grid = 0.5 - max(abs(gv.x), abs(gv.y));
	float d_diamond = abs((abs(gv.x) + abs(gv.y)) * INV_SQRT2 - (INV_PHI2 + aud_a.x * 0.05 * bg_music_reactivity));

	// 4-facet directional studio lighting
	float shade = step(p.x, p.y) * 0.55 + step(p.x, -p.y) * 0.35;
	col = mix(col, pat_col, shade * bg_band_tint * 1.45 * bg_pattern_opacity);
	float d_all = min(min(d_diag1 - lw * 0.35, d_diag2 - lw * 0.35), min(d_grid - lw * 0.3, d_diamond - lw * 0.55));
	col = mix(col, pat_col, cov(d_all, aa_cell) * bg_pattern_opacity);
	return col;
}

// --- BG 10: CRT Vector Oscilloscope, Sonar Radar & 1950s TV Monoscope ---
vec3 draw_oscilloscope_radar_bg(vec3 col, vec3 pat_col, vec2 p_bg, vec2 center, float bt, float aa, vec4 aud_a, vec4 aud_b, float sc_m, int sub_var) {
	vec2 q = (p_bg - center) * sc_m;
	float r = length(q);
	float a = atan(q.y, q.x);
	float lw = outline_width * bg_line_width;

	// Golden ratio calibration rings (0.236, 0.382, 0.618)
	float r_gold = min(abs(r - INV_PHI3), min(abs(r - INV_PHI2), abs(r - INV_PHI)));
	float cross_h = min(abs(q.x), abs(q.y));
	float ticks = max(abs(r - INV_PHI2) - 0.018, abs(sin(a * 24.0)) - 0.25);

	float sweep_a = mod(a + PI_VAL - bt * 1.6, TAU_VAL);
	float sweep_glow = exp(-sweep_a * 2.8) * smoothstep(0.68, 0.0, r);

	float lobes = (sub_var == 4) ? 4.0 : 3.0;
	float liss_r = INV_PHI2 + 0.12 * sin(a * lobes + bt * 2.2) * (1.0 + aud_a.y * bg_music_reactivity)
		+ 0.07 * cos(a * (lobes + 2.0) - bt * 3.1) * (1.0 + aud_b.x * bg_music_reactivity);
	float d_liss = abs(r - liss_r);

	col = mix(col, pat_col, sweep_glow * bg_band_tint * 2.4 * bg_pattern_opacity);
	float d_total = min(min(r_gold - lw * 0.38, min(cross_h, ticks) - lw * 0.32), d_liss - lw * 0.72);
	col = mix(col, pat_col, cov(d_total, aa) * bg_pattern_opacity);
	return col;
}

// --- BG 11: Synthesia Piano Roll (note bars scroll into a keyboard and light the keys they hit) ---
// REPLACED the record-crate spines, which read as a second copy of the Cassette Wall (17).
vec3 draw_piano_roll_bg(vec3 col, vec3 pat_col, vec2 p_bg, vec2 center, float bt, float aa, vec4 aud_a, vec4 aud_b, float sc_m, float ang_a, vec3 c1, vec3 c2, vec3 c3, vec3 c4) {
	float scale = bg_geo_scale * sc_m;
	float ang = bg_geo_angle + ang_a;
	vec2 uv = rot2d(p_bg - center, ang) * scale;
	float aa_c = aa * scale;
	float lw = max(outline_width * bg_line_width * scale * 0.5, aa_c * 0.4);
	const float LANES = 4.0;                      // keys per uv unit
	float lane_h = 1.0 / LANES;

	float key = floor(uv.y * LANES);
	float ly = (fract(uv.y * LANES) - 0.5) * lane_h;
	float k12 = mod(-key, 12.0);
	bool black = (k12 == 1.0 || k12 == 3.0 || k12 == 6.0 || k12 == 8.0 || k12 == 10.0);
	int octave = int(mod(floor(-key / 12.0), 4.0));
	int b_i = int(mod(abs(key) * 5.0, 16.0));
	float energy = shape_band(band_at(b_i), 1.15) * bg_music_reactivity;

	// the keyboard sits on the left side of the rotated roll
	float half_w = (rect_size.x / min(rect_size.x, rect_size.y)) * 0.5;
	float kb_edge = -half_w * scale * 0.82;
	float kb_w = 0.9;

	// note bars: a beat grid of a lane-dependent size, ~1/3 of the cells hold a note
	float speed = 0.9;
	float cw = 0.5 + floor(hash21(vec2(key, 3.1)) * 3.0) * 0.5;
	float x = uv.x + bt * speed;
	float cid = floor(x / cw);
	float fx = fract(x / cw);
	float h = hash21(vec2(key, cid));
	float len = mix(0.35, 0.92, fract(h * 7.13));
	bool on = h < 0.34;

	// is a note crossing the keyboard edge right now? then the key is pressed
	float x_ph = kb_edge + bt * speed;
	float h_ph = hash21(vec2(key, floor(x_ph / cw)));
	bool pressed = h_ph < 0.34 && fract(x_ph / cw) < mix(0.35, 0.92, fract(h_ph * 7.13));
	vec3 acc = bg_accent(octave, c1, c2, c3, c4);

	if (uv.x > kb_edge) {
		// lane background: black-key lanes darker, an octave line under every C
		col = mix(col, pat_col, (black ? 0.9 : 0.25) * bg_band_tint * bg_pattern_opacity);
		float d_oct = (k12 == 0.0) ? abs(ly - lane_h * 0.5) - lw * 0.6 : 1e5;
		float d_beat = abs(fract(x * 0.5 + 0.5) - 0.5) * 2.0 - lw * 0.25;
		col = mix(col, pat_col, cov(min(d_oct, d_beat), aa_c) * bg_pattern_opacity * 0.45);
		if (on) {
			float d_note = sd_round_box(vec2((fx - len * 0.5) * cw, ly), vec2(len * 0.5 * cw, lane_h * 0.36), lane_h * 0.18);
			vec3 n_col = mix(pat_col, acc, clamp(0.35 + energy * 0.65, 0.0, 1.0));
			col = mix(col, n_col, cov(d_note, aa_c) * bg_pattern_opacity * (0.55 + energy * 0.45));
			col = mix(col, pat_col, cov(abs(d_note) - lw * 0.5, aa_c) * bg_pattern_opacity);
		}
	} else if (uv.x > kb_edge - kb_w) {
		// keyboard: white keys full length, black keys shorter and darker; pressed keys glow
		float kx = uv.x - (kb_edge - kb_w);
		float k_len = black ? kb_w * 0.62 : kb_w;
		float d_key = sd_round_box(vec2(kx - (kb_w - k_len * 0.5), ly), vec2(k_len * 0.5, lane_h * 0.44), 0.02);
		vec3 k_col = pressed ? acc : pat_col;
		float k_amt = pressed ? 0.95 : (black ? 0.9 : 0.35);
		col = mix(col, k_col, cov(d_key, aa_c) * k_amt * bg_pattern_opacity);
		col = mix(col, pat_col, cov(abs(d_key) - lw * 0.5, aa_c) * bg_pattern_opacity);
	}
	// the hit line, flashing on the bass
	float d_hit = abs(uv.x - kb_edge) - lw * (1.0 + aud_a.y * 2.0 * bg_music_reactivity);
	col = mix(col, pat_col, cov(d_hit, aa_c) * bg_pattern_opacity);
	return col;
}

// --- BG 12: Bridget Riley "Current" Op-Art (dense tapering wave stripes + a bass lens bulge) ---
// FIXED: it drew a few big soft blobs. Now it is the real thing: dozens of black/colour stripes whose
// waves and thickness change across the screen. bg_contour_density x bg_geo_scale = stripe count.
vec3 draw_op_art_bg(vec3 col, vec3 pat_col, vec2 p_bg, vec2 center, float bt, float aa, vec4 aud_a, vec4 aud_b, float sc_m, float ang_a) {
	float mt = bg_morph(bt);
	vec2 q = rot2d(p_bg - center, bg_geo_angle + ang_a) * sc_m;
	float r2 = dot(q, q);
	float bulge = (0.22 + (aud_a.x * 0.45 + aud_a.y * 0.35) * bg_music_reactivity) * exp(-r2 * 3.5);
	vec2 w = q * (1.0 - bulge * 0.7);              // magnifying lens in the middle

	float freq = bg_contour_density * (1.0 + bg_geo_scale * 0.5);
	float amp = 0.05 + 0.035 * sin(w.x * 1.7 + mt * 0.35);
	float phase = (w.y + amp * sin(w.x * 7.0 + mt * 1.1) + 0.025 * sin(w.x * 15.0 - mt * 0.8)) * freq;
	float s = sin(phase * PI_VAL);
	// the stripes taper from thin to fat across the screen, Riley-style
	float thr = 0.65 * sin(w.x * 1.6 - mt * 0.25 + aud_a.w * bg_music_reactivity * 0.6);
	float fw = max(fwidth(s), 1e-4);
	float stripe = smoothstep(-fw, fw, s - thr);

	col = mix(col, pat_col, stripe * bg_pattern_opacity * (0.7 + bg_band_tint));
	return col;
}

// --- BG 13: Leaded Voronoi Stained Glass & Low-Poly Delaunay Jewels ---
vec3 draw_voronoi_crystals_bg(vec3 col, vec3 pat_col, vec2 p_bg, float bt, float aa, vec4 aud_a, vec4 aud_b, float sc_m, float ang_a) {
	float scale = bg_geo_scale * sc_m;
	vec2 uv = rot2d(p_bg, bg_geo_angle + ang_a) * scale + vec2(bt * 0.22, -bt * 0.14);
	vec2 n = floor(uv);
	vec2 f = fract(uv);

	float md1 = 8.0;
	float md2 = 8.0;
	vec2 best_id = vec2(0.0);
	float pulse = (aud_a.y * 0.32 + aud_b.x * 0.22) * bg_music_reactivity;

	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = hash22(n + g);
			o = 0.5 + (0.36 + pulse * 0.09) * sin(bt * 1.3 + TAU_VAL * o);
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < md1) {
				md2 = md1;
				md1 = d;
				best_id = n + g;
			} else if (d < md2) {
				md2 = d;
			}
		}
	}
	float d_edge = sqrt(md2) - sqrt(md1);
	// Inner facet bevel ring at Golden Ratio distance (0.236)
	float d_facet = abs(d_edge - 0.18);
	float lw = outline_width * bg_line_width * scale;
	float h_cell = hash21(best_id);
	int b_idx = int(mod(floor(h_cell * 16.0), 16.0));
	float cell_lit = band_at(b_idx) * bg_music_reactivity;

	col = mix(col, pat_col, clamp(h_cell * 0.45 + cell_lit * 0.65, 0.0, 1.0) * bg_band_tint * 1.55 * bg_pattern_opacity);
	float d_comb = min(d_edge - lw * 0.55, d_facet - lw * 0.28);
	col = mix(col, pat_col, cov(d_comb, aa * scale) * bg_pattern_opacity);
	return col;
}

// --- BG 14: Art Deco Chrysler Overlapping Scallop Fans (true Seigaiha, overlapping scales) ---
vec3 draw_art_deco_fans_bg(vec3 col, vec3 pat_col, vec2 p_bg, float bt, float aa, vec4 aud_a, vec4 aud_b, float sc_m, float ang_a) {
	float scale = bg_geo_scale * sc_m;
	vec2 uv = rot2d(p_bg, bg_geo_angle + ang_a) * scale + vec2(0.0, bt * 0.22);
	float aa_c = aa * scale;
	float lw = outline_width * bg_line_width * scale;

	// Seigaiha: circles of radius 0.5, pitch 1.0 in x and 0.5 in y, odd rows staggered.
	// The circle of the highest row wins, so the scales truly overlap.
	float best_row = -1e5;
	vec2 best_l = vec2(0.0);
	float found = 0.0;
	for (int j = -1; j <= 1; j++) {
		float ry = floor(uv.y * 2.0) + float(j);
		float off = mod(ry, 2.0) * 0.5;
		for (int i = -1; i <= 1; i++) {
			vec2 c = vec2(floor(uv.x - off) + 0.5 + off + float(i), ry * 0.5);
			vec2 l = uv - c;
			if (length(l) < 0.5 && ry >= best_row) {
				best_row = ry;
				best_l = l;
				found = 1.0;
			}
		}
	}
	if (found < 0.5) return col;

	float r = length(best_l);
	float alt = mod(floor(r * 8.0), 2.0);
	float lvl = band_at(int(mod(abs(best_row), 16.0))) * bg_music_reactivity;
	float d_ring = abs(fract(r * 8.0 + 0.5) - 0.5) / 8.0;   // 4 concentric rings, the last one is the rim

	col = mix(col, pat_col, (0.35 + 0.65 * alt) * (1.0 + lvl * 0.6) * bg_band_tint * 1.4 * bg_pattern_opacity);
	col = mix(col, pat_col, cov(d_ring - lw * 0.42, aa_c) * bg_pattern_opacity);
	return col;
}

// --- BG 15: 80s Memphis Sottsass Pattern & 90s Woven Scottish Tartan Plaid ---
vec3 draw_memphis_grunge_bg(vec3 col, vec3 pat_col, vec2 p_bg, float bt, float aa, vec4 aud_a, vec4 aud_b, float sc_m, float ang_a, int sub_var) {
	float scale = bg_geo_scale * sc_m;
	vec2 uv = rot2d(p_bg, bg_geo_angle + ang_a) * scale + vec2(bt * 0.25, -bt * 0.18);
	float aa_c = aa * scale;
	float lw = outline_width * bg_line_width * scale;

	if (sub_var == 1 || sub_var == 2) {
		// True Woven 77 Punk / 90s Grunge Scottish Tartan Plaid (Golden Ratio stripe spacing)
		vec2 g = abs(fract(uv) - 0.5);
		float band_maj = min(abs(g.x - INV_PHI3), abs(g.y - INV_PHI3)) - 0.055 * (1.0 + aud_a.y * 0.25);
		float band_min = min(abs(g.x - INV_PHI2), abs(g.y - INV_PHI2)) - 0.018;
		float twill = sin((uv.x + uv.y) * 45.0) * 0.5 + 0.5;
		col = mix(col, pat_col, cov(band_maj, aa_c) * twill * bg_band_tint * 2.0 * bg_pattern_opacity);
		col = mix(col, pat_col, cov(min(abs(band_maj), abs(band_min)) - lw * 0.4, aa_c) * bg_pattern_opacity);
		return col;
	}

	float mt = bg_morph(bt);
	// confetti layer on the half-offset grid: small dots, crosses and dashes fill the gaps
	vec2 uv2 = uv * 2.0 + 0.5;
	vec2 cid2 = floor(uv2);
	float h2 = hash21(cid2 + 41.7);
	vec2 cv = rot2d(fract(uv2) - 0.5, h2 * TAU_VAL + mt * 0.8);
	float d_conf = (h2 < 0.33) ? length(cv) - 0.09
		: ((h2 < 0.66) ? min(sd_box(cv, vec2(0.16, 0.035)), sd_box(cv, vec2(0.035, 0.16))) : sd_box(cv, vec2(0.18, 0.03)));
	col = mix(col, pat_col, cov(d_conf, aa_c * 2.0) * bg_pattern_opacity * 0.55);

	vec2 cell_id = floor(uv);
	vec2 gv = fract(uv) - 0.5;
	float h = hash21(cell_id);
	// FIXED: shapes were clipped by the cell border; they now shrink to 0.8 and jitter only inside the margin
	gv = (gv - (hash22(cell_id) - 0.5) * 0.12) / 0.8;
	vec2 lv = rot2d(gv, h * TAU_VAL + mt * 0.6 + aud_a.y * 0.45 * bg_music_reactivity);
	float d_shape = 1e5;
	float d_fill = 1e5;

	if (h < 0.36) {
		// Sottsass Bacterio Squiggle with rounded caps
		float wave = sin(lv.x * 16.0 + TIME * 5.0) * 0.085 * (1.0 + aud_b.x * 0.45);
		d_shape = max(abs(lv.y - wave) - 0.032, abs(lv.x) - 0.30);
		d_fill = d_shape;
	} else if (h < 0.68) {
		// Asymmetric Memphis Triangle + Floating Polka Dot
		float tri = sd_equilateral_triangle(lv - vec2(-0.05, 0.04), 0.24 + aud_a.y * 0.04 * bg_music_reactivity);
		float dot_c = length(lv - vec2(0.16, -0.14)) - 0.075;
		d_fill = min(tri, dot_c);
		d_shape = abs(d_fill);
	} else {
		// Split Semi-Circle Arch & Terrazzo Ring
		float ring = abs(length(lv) - 0.24) - 0.045;
		d_fill = max(ring, lv.y);
		d_shape = abs(d_fill);
	}

	col = mix(col, pat_col, cov(d_fill, aa_c) * bg_band_tint * 1.65 * bg_pattern_opacity);
	col = mix(col, pat_col, cov(d_shape - lw * 0.48, aa_c) * bg_pattern_opacity);
	return col;
}

// --- BG 16: 3D Double-Helix DNA Soundwave (With Front/Back Strand Depth) ---
vec3 draw_dna_helix_bg(vec3 col, vec3 pat_col, vec2 p_bg, float bt, float aa, vec4 aud_a, vec4 aud_b, float sc_m, float ang_a) {
	float scale = bg_wave_scale * sc_m;
	vec2 uv = rot2d(p_bg, bg_geo_angle + ang_a) * scale;
	float lane_id = floor(uv.y);
	float ly = fract(uv.y) - 0.5;
	float x_phase = uv.x * 3.2 + bt * 1.4 + lane_id * PHI;

	float amp = 0.28 + aud_a.y * 0.09 * bg_music_reactivity;
	float s1 = sin(x_phase) * amp;
	float s2 = -s1;
	float z1 = cos(x_phase); // Depth of strand 1

	float rung_x = fract(uv.x * 3.8 + bt * 0.45) - 0.5;
	int b_i = int(mod(abs(floor(uv.x * 3.8)), 16.0));
	float rung_h = abs(s1) * (0.7 + 0.3 * band_at(b_i) * bg_music_reactivity);
	float d_rung = max(abs(rung_x) - 0.06, abs(ly) - rung_h);

	float w1 = (z1 > 0.0) ? 0.042 : 0.024;
	float w2 = (z1 < 0.0) ? 0.042 : 0.024;
	float d_s1 = abs(ly - s1) - w1;
	float d_s2 = abs(ly - s2) - w2;

	float aa_s = aa * scale;
	float lw = outline_width * bg_line_width * scale;
	col = mix(col, pat_col, cov(min(d_s1, d_s2), aa_s) * bg_band_tint * 1.8 * bg_pattern_opacity);
	col = mix(col, pat_col, cov(min(min(abs(d_s1), abs(d_s2)), abs(d_rung)) - lw * 0.42, aa_s) * bg_pattern_opacity);
	return col;
}

// --- BG 17: Golden-Ratio Cassette Brick Wall (1.618:1 Proportionate Bricks) ---
vec3 draw_cassette_wall_bg(vec3 col, vec3 pat_col, vec2 p_bg, float bt, float aa, vec4 aud_a, vec4 aud_b, float sc_m, float ang_a) {
	float scale = bg_geo_scale * sc_m;
	vec2 uv = rot2d(p_bg, (bg_geo_angle + ang_a) * 0.3) * scale + vec2(bt * 0.22, 0.0);
	// True 1.618 : 1 brick aspect ratio
	float row = floor(uv.y * PHI);
	uv.x += mod(row, 2.0) * 0.5;
	vec2 gv = vec2(fract(uv.x) - 0.5, (fract(uv.y * PHI) - 0.5) * INV_PHI);

	float aa_c = aa * scale;
	float lw = outline_width * bg_line_width * scale;
	float outer = sd_round_box(gv, vec2(0.44, 0.26), 0.035);
	vec2 rp = vec2(abs(gv.x) - 0.17, gv.y);
	float reels = abs(length(rp) - (0.068 + aud_a.y * 0.018 * bg_music_reactivity));
	float window_box = sd_round_box(gv, vec2(0.10, 0.055), 0.015);

	col = mix(col, pat_col, cov(window_box, aa_c) * bg_band_tint * 2.0 * bg_pattern_opacity);
	col = mix(col, pat_col, cov(min(abs(outer), min(reels, abs(window_box))) - lw * 0.42, aa_c) * bg_pattern_opacity);
	return col;
}

// --- BG 18: Cyber Hex Honeycombs & Isometric 3D Cubes (fixed tiling + 3-face shaded cubes) ---
vec3 draw_hex_honeycomb_bg(vec3 col, vec3 pat_col, vec2 p_bg, float bt, float aa, vec4 aud_a, vec4 aud_b, float sc_m, float ang_a) {
	float scale = bg_geo_scale * sc_m * 1.30;
	vec2 uv = rot2d(p_bg, bg_geo_angle + ang_a) * scale + vec2(bt * 0.22, -bt * 0.14);
	const vec2 s = vec2(1.0, 1.7320508);
	vec4 hC = floor(vec4(uv, uv - vec2(1.0, 0.5)) / s.xyxy) + 0.5;
	vec4 hP = vec4(uv - hC.xy * s, uv - (hC.zw + 0.5) * s);
	vec4 hex = (dot(hP.xy, hP.xy) < dot(hP.zw, hP.zw)) ? vec4(hP.xy, hC.xy) : vec4(hP.zw, hC.zw);
	vec2 hp = hex.xy;

	int b_i = int(mod(abs(hex.z * 3.0 + hex.w * 5.0), 16.0));
	float b_val = shape_band(band_at(b_i), 1.1) * bg_music_reactivity;

	// apothem 0.5 = touching hexagons; .yx makes them pointy-top
	float d_outer = sd_hexagon(hp.yx, 0.5);
	float r_in = clamp(0.30 + b_val * 0.14, 0.20, 0.46);
	float d_inner = sd_hexagon(hp.yx, r_in);

	// isometric cube: 3 edges from the centre to 3 alternate vertices
	float R = r_in * 1.1547;
	float ribs = min(sd_seg(hp, vec2(0.0), vec2(0.0, R)),
		min(sd_seg(hp, vec2(0.0), vec2(0.866 * R, -0.5 * R)),
			sd_seg(hp, vec2(0.0), vec2(-0.866 * R, -0.5 * R))));
	float a = atan(hp.y, hp.x);
	float face = floor(mod(a - 1.5707963, TAU_VAL) / (TAU_VAL / 3.0));   // 0,1,2 = three faces

	float aa_c = aa * scale;
	float lw = outline_width * bg_line_width * scale;
	col = mix(col, pat_col, cov(d_inner, aa_c) * bg_band_tint * (1.0 + face * 1.2) * (0.8 + b_val) * bg_pattern_opacity);
	col = mix(col, pat_col, cov(min(min(abs(d_outer), abs(d_inner)), ribs) - lw * 0.42, aa_c) * bg_pattern_opacity);
	return col;
}

// --- BG 19: 60s Tie-Dye Spiral (crinkled log-spiral arms dyed in the four accent colours) ---
// REPLACED the liquid marble, which was nearly invisible and a second copy of the Topographic waves (0).
vec3 draw_tie_dye_bg(vec3 col, vec3 pat_col, vec2 p_bg, vec2 center, float bt, float aa, vec4 aud_a, vec4 aud_b, float sc_m, vec3 c1, vec3 c2, vec3 c3, vec3 c4) {
	float mt = bg_morph(bt);
	vec2 q = (p_bg - center) * sc_m;
	float r = length(q) + 1e-4;
	float a = atan(q.y, q.x);
	float bass = aud_a.y * bg_music_reactivity;
	float arms = floor(bg_contour_density * 0.5) + 1.0;

	// the spiral coordinate: arms around the centre, winding tighter with bg_wave_scale
	float u = a * arms / TAU_VAL + log(r) * bg_wave_scale * 0.55 - mt * 0.3;
	u += 0.18 * sin(r * 6.0 - mt * 1.4) * (1.0 + bass * 0.8);
	// the crinkles of the folded cloth: fine ripples that make the dye bleed
	u += 0.045 * sin(a * 37.0 + r * 41.0) + 0.03 * sin(a * 23.0 - r * 63.0 + mt);

	float band = fract(u) * 4.0;
	int idx = int(floor(band));
	float f = fract(band);
	vec3 dye = mix(bg_accent(idx, c1, c2, c3, c4), bg_accent(int(mod(float(idx + 1), 4.0)), c1, c2, c3, c4), smoothstep(0.72, 1.0, f));
	// bleached white-ish seams where two dyes meet
	float fw = max(fwidth(band), 1e-4);
	float seam = 1.0 - smoothstep(0.0, fw * 2.5 + outline_width * bg_line_width * 3.0, min(f, 1.0 - f));
	float fade = smoothstep(0.0, 0.12, r);

	col = mix(col, dye, bg_pattern_opacity * (0.35 + bg_band_tint * 1.5) * fade);
	col = mix(col, pat_col, seam * bg_pattern_opacity * fade);
	// a bright knot in the middle where the cloth was tied
	col = mix(col, c4, exp(-r * 22.0) * (0.4 + bass * 0.6) * bg_pattern_opacity);
	return col;
}

// --- BG 20: Hyperspace Speaker Tunnel (rings rush out of a vanishing point, each one a frequency band) ---
vec3 draw_speaker_tunnel_bg(vec3 col, vec3 pat_col, vec2 p_bg, vec2 center, float bt, float aa, vec4 aud_a, vec4 aud_b, float sc_m, float ang_a, vec3 c1, vec3 c2, vec3 c3, vec3 c4) {
	float mt = bg_morph(bt);
	vec2 q = rot2d(p_bg - center, bg_geo_angle + ang_a + mt * 0.12) / max(sc_m, 0.2);
	// the tunnel breathes between a round cone and a square cabinet
	float sq = pow(pow(abs(q.x), 4.0) + pow(abs(q.y), 4.0), 0.25);
	float r = max(mix(length(q), sq, 0.5 + 0.5 * sin(mt * 0.21)), 1e-3);
	float a = atan(q.y, q.x);
	float k = bg_contour_density * 0.3;
	const float Z0 = 0.35;
	float speed = 1.6 * (1.0 + aud_a.x * 0.8 * bg_music_reactivity);
	float zz = (Z0 / r) * k - bt * speed * 2.0;
	float ring_id = floor(zz);
	float f = fract(zz);
	// distance to the nearest ring, converted back to screen units
	float dr = min(f, 1.0 - f) * r * r / (Z0 * k);
	float fog = smoothstep(0.02, 0.22, r);
	float lw = outline_width * bg_line_width * (0.4 + r * 1.6);

	int b_i = int(mod(abs(ring_id) * 3.0, 16.0));
	float energy = shape_band(band_at(b_i), 1.15) * bg_music_reactivity;
	vec3 acc = bg_accent(int(mod(abs(ring_id), 4.0)), c1, c2, c3, c4);
	// the wall panel between two rings lights up with its band
	float panel = mod(ring_id, 2.0);
	col = mix(col, mix(pat_col, acc, clamp(energy, 0.0, 1.0)), fog * (bg_band_tint * (0.6 + panel) + energy * 0.35) * bg_pattern_opacity);

	// spokes: the surround of a speaker cone
	float spokes = 8.0 + 4.0 * floor(bg_geo_scale * 0.5);
	float d_sp = abs(fract(a / TAU_VAL * spokes) - 0.5) * TAU_VAL / spokes * r;
	float d_all = min(dr - lw * (1.0 + energy), d_sp - lw * 0.45);
	col = mix(col, pat_col, cov(d_all, aa) * fog * bg_pattern_opacity);
	// the dust cap at the vanishing point, kicking on the bass
	float cap = length(q) - (0.05 + aud_a.y * 0.04 * bg_music_reactivity);
	col = mix(col, c4, cov(cap, aa) * bg_pattern_opacity * 0.8);
	col = mix(col, pat_col, cov(abs(cap) - lw, aa) * bg_pattern_opacity);
	return col;
}

// --- BG 21: Ripple Interference Moire (three wandering drops whose waves cross and beat) ---
vec3 draw_ripple_moire_bg(vec3 col, vec3 pat_col, vec2 p_bg, vec2 center, float bt, float aa, vec4 aud_a, vec4 aud_b, float sc_m, float ang_a, vec3 c1, vec3 c2, vec3 c3, vec3 c4) {
	float mt = bg_morph(bt);
	vec2 q = rot2d(p_bg - center, bg_geo_angle + ang_a);
	float freq = bg_geo_scale * sc_m * 5.0;
	vec2 s1 = vec2(sin(mt * 0.37), cos(mt * 0.29)) * vec2(0.55, 0.32);
	vec2 s2 = vec2(cos(mt * 0.31 + 2.0), sin(mt * 0.43 + 1.0)) * vec2(0.55, 0.32);
	vec2 s3 = vec2(sin(mt * 0.23 + 4.0), cos(mt * 0.19 + 3.0)) * 0.25;
	float a1 = 1.0 + aud_a.y * bg_music_reactivity;
	float a2 = 1.0 + aud_a.w * bg_music_reactivity;
	float a3 = 0.6 + aud_b.y * bg_music_reactivity;
	float f = (a1 * sin(length(q - s1) * freq - mt * 3.0)
		+ a2 * sin(length(q - s2) * freq - mt * 3.0)
		+ a3 * sin(length(q - s3) * freq * 1.3 - mt * 4.0)) / (a1 + a2 + a3);

	// iso lines of the summed wave: they bunch up where the waves interfere
	float phase = f * bg_contour_density * 0.5;
	float fw = max(fwidth(phase), 1e-4);
	float d_iso = abs(fract(phase) - 0.5) / fw * aa;
	float lw = outline_width * bg_line_width;
	// crests where all the waves agree flash in the accent colours
	float crest = smoothstep(0.55, 0.95, f);
	float trough = smoothstep(-0.55, -0.95, f);
	col = mix(col, pat_col, smoothstep(-0.2, 0.2, f) * bg_band_tint * 1.5 * bg_pattern_opacity);
	col = mix(col, mix(c2, c4, crest), crest * bg_pattern_opacity * 0.7);
	col = mix(col, c1, trough * bg_pattern_opacity * 0.45);
	col = mix(col, pat_col, cov(d_iso - lw * 0.5, aa) * bg_pattern_opacity);
	return col;
}

// --- BG 22: Outrun Horizon (striped sunset, spectrum mountains and an endless neon grid floor) ---
vec3 draw_outrun_grid_bg(vec3 col, vec3 pat_col, vec2 p_bg, vec2 center, float bt, float aa, vec4 aud_a, vec4 aud_b, float sc_m, float ang_a, vec3 c1, vec3 c2, vec3 c3, vec3 c4) {
	float mt = bg_morph(bt);
	// the horizon stays level: bg_geo_angle only banks it a little, like a car taking a curve
	vec2 q = rot2d(p_bg - center, (bg_geo_angle + ang_a) * 0.08) / max(sc_m, 0.2);
	float half_w = (rect_size.x / min(rect_size.x, rect_size.y)) * 0.5;
	const float HZ = 0.08;                         // horizon, just below the middle
	float y = q.y - HZ;
	float lw = outline_width * bg_line_width;
	float bass = aud_a.y * bg_music_reactivity;

	if (y < 0.0) {
		// sun: a disc with horizontal slices that widen towards the horizon
		vec2 sp = q - vec2(0.0, HZ - 0.02);
		float R = 0.3 * (1.0 + aud_a.x * 0.12 * bg_music_reactivity);
		float d_sun = length(sp) - R;
		float t = clamp(-sp.y / R, 0.0, 1.0);
		float slice = sin(sp.y * 70.0 + mt * 3.0) - mix(1.0, -0.6, t);
		float sun = cov(d_sun, aa) * step(slice, 0.0);
		vec3 sun_col = mix(c1, c4, t);
		col = mix(col, sun_col, sun * bg_pattern_opacity);
		col += sun_col * exp(-max(d_sun, 0.0) * 9.0) * 0.25 * bg_pattern_opacity;
		// mountains: their ridge is the spectrum, left to right
		float xn = clamp(q.x / (2.0 * half_w) + 0.5, 0.0, 0.999);
		float b_v = shape_band(band_at(int(xn * 16.0)), 1.1) * bg_music_reactivity;
		float tri = abs(fract(q.x * 3.0 + 0.5) - 0.5) * 2.0;
		float m_h = 0.03 + 0.05 * (1.0 - tri) + 0.11 * b_v;
		float d_m = -y - m_h;
		col = mix(col, mix(col, pat_col, 0.4), cov(d_m, aa) * bg_pattern_opacity);
		col = mix(col, pat_col, cov(abs(d_m) - lw * 0.6, aa) * bg_pattern_opacity);
	} else {
		// floor: perspective grid that scrolls towards the player
		const float CAM = 0.14;
		float ay = max(y, 1e-3);
		float z = CAM / ay;
		float gs = bg_geo_scale * 0.25;
		float xw = q.x * z * gs;
		float zw = (z + bt * 4.0 * (1.0 + aud_a.x * 0.5 * bg_music_reactivity)) * gs;
		float d_x = (0.5 - abs(fract(xw) - 0.5)) / (z * gs);
		float d_z = (0.5 - abs(fract(zw) - 0.5)) / gs * ay * ay / CAM;
		float d_grid = min(d_x, d_z) - max(lw * (0.5 + 2.5 * ay), aa * 0.6);
		float near = smoothstep(0.0, 0.35, ay);
		vec3 g_col = mix(pat_col, c3, clamp(bass * near, 0.0, 1.0));
		col = mix(col, pat_col, near * bg_band_tint * bg_pattern_opacity);
		col = mix(col, g_col, cov(d_grid, aa) * near * bg_pattern_opacity);
	}
	// glowing horizon line
	col = mix(col, c4, exp(-abs(y) * 120.0) * (0.5 + bass * 0.5) * bg_pattern_opacity);
	return col;
}

// --- BG 23: Hyperdrive Starfield (stars streak out of the centre; the bass is the warp throttle) ---
vec3 draw_starfield_warp_bg(vec3 col, vec3 pat_col, vec2 p_bg, vec2 center, float bt, float aa, vec4 aud_a, vec4 aud_b, float sc_m, float ang_a, vec3 c1, vec3 c2, vec3 c3, vec3 c4) {
	vec2 q = rot2d(p_bg - center, bg_geo_angle + ang_a) / max(sc_m, 0.2);
	float r = length(q);
	float a01 = atan(q.y, q.x) / TAU_VAL + 0.5;
	float warp = 0.4 + (aud_a.y * 1.4 + aud_a.x * 0.8) * bg_music_reactivity;
	float lw = outline_width * bg_line_width;
	float density = 40.0 + bg_geo_scale * 12.0;

	for (int layer = 0; layer < 3; layer++) {
		float fl = float(layer);
		float n_sp = density * (1.0 + fl * 0.5);
		float x = a01 * n_sp + fl * 0.37;
		float aid = floor(x);
		float h = hash21(vec2(aid, fl * 17.0));
		float jit = (fract(h * 13.1) - 0.5) * 0.6;
		float z = fract(h * 7.0 + bt * (0.35 + fl * 0.15) * (1.0 + warp));
		float rr = z * z * 1.3;                     // stars accelerate as they come closer
		float len = (0.01 + 0.22 * z * z) * warp;
		float d_ang = abs(fract(x) - 0.5 - jit) * TAU_VAL / n_sp * r;
		float d_rad = max(r - rr, (rr - len) - r);
		float d_star = max(d_ang - lw * (0.3 + 1.6 * z), d_rad);
		vec3 s_col = mix(pat_col, bg_accent(int(fract(h * 3.7) * 4.0), c1, c2, c3, c4), 0.5 + 0.5 * z);
		col = mix(col, s_col, min(cov(d_star, aa) * z * bg_pattern_opacity * 1.4, 1.0));
	}
	col += mix(pat_col, c4, 0.5) * exp(-r * 9.0) * (0.25 + warp * 0.2) * bg_pattern_opacity;
	return col;
}

// =====================================================================
//                 7 PARALLAX OVERLAY STYLES (0..6)
// =====================================================================
vec3 draw_parallax_layer(vec3 col, vec3 pat_col, vec2 p_bg, float bt, float aa, int par_style, vec4 aud_a, vec4 aud_b) {
	if (bg_crosses_opacity <= 0.001) return col;

	float bass = aud_a.y;
	float high_pk = aud_b.y;
	float cell_size = 0.16 / max(parallax_scale, 0.2);
	vec2 uv_cross = rot2d(p_bg, 0.25) - vec2(bt * 0.08, bt * 0.11);
	vec2 cell_id = floor(uv_cross / cell_size);
	vec2 cell_uv = (fract(uv_cross / cell_size) - 0.5) * cell_size;

	float h = hash21(cell_id);
	float bounce = (bass * 0.3 + high_pk * 0.25) * parallax_music_bounce;
	float c_ang = sin(bt * 0.8 + cell_id.x * 1.3 + cell_id.y * 0.9) * 0.6 + bounce;
	vec2 cp = rot2d(cell_uv, c_ang);

	float arm_len = 0.014 * (1.0 + bounce * 0.85) * parallax_scale;
	float arm_thk = outline_width * 0.35 * parallax_scale;
	float d_par = 1e5;

	if (par_style == 0) {
		float d_horiz = max(abs(cp.x) - arm_len, abs(cp.y) - arm_thk);
		float d_vert  = max(abs(cp.y) - arm_len, abs(cp.x) - arm_thk);
		d_par = min(d_horiz, d_vert);
	} else if (par_style == 1) {
		float head = length((cp - vec2(-arm_len * 0.3, arm_len * 0.4)) * vec2(1.0, 1.35)) - arm_len * 0.48;
		float stem = sd_seg(cp, vec2(arm_len * 0.12, arm_len * 0.4), vec2(arm_len * 0.12, -arm_len * 0.85)) - arm_thk * 0.6;
		float flag = sd_seg(cp, vec2(arm_len * 0.12, -arm_len * 0.85), vec2(arm_len * 0.75, -arm_len * 0.35)) - arm_thk * 0.6;
		d_par = min(head, min(stem, flag));
	} else if (par_style == 2) {
		float r_bub = arm_len * (0.65 + 0.55 * fract(bt * 0.5 + h));
		d_par = abs(length(cp) - r_bub) - arm_thk * 0.55;
	} else if (par_style == 3) {
		d_par = sd_star(cp, arm_len * 1.25, 4, 2.6) - arm_thk * 0.3;
	} else if (par_style == 4) {
		float w = sin(cp.x * 180.0 + bt * 4.0) * arm_len * 0.35;
		d_par = max(abs(cp.y - w) - arm_thk * 0.65, abs(cp.x) - arm_len);
	} else if (par_style == 5) {
		float stripe_x = abs(fract(cp.x / max(arm_thk * 1.6, 0.001)) - 0.5) * arm_thk * 1.6;
		d_par = max(stripe_x - arm_thk * 0.4, max(abs(cp.x) - arm_len, abs(cp.y) - arm_len * 0.65));
	} else {
		float dot_d = length(cp - vec2(h - 0.5, fract(h * 7.0) - 0.5) * arm_len) - arm_thk * 0.75;
		float scratch = sd_seg(cp, vec2(0.0, -arm_len * 1.3), vec2(0.0, arm_len * 1.3)) - arm_thk * 0.35;
		d_par = (h > 0.5) ? dot_d : scratch;
	}

	float mask = 0.5 + 0.5 * sin(cell_id.x * 2.1 + cell_id.y * 1.7 + bt * 0.4);
	float cross_cov = cov(d_par, aa) * smoothstep(0.3, 0.8, mask);
	col = mix(col, pat_col, cross_cov * bg_crosses_opacity * bg_pattern_opacity);
	return col;
}

// =====================================================================
//               CENTER TABLETOP EMBLEM & STAGE LIGHTING
// =====================================================================
vec3 draw_center_emblem_and_stage(vec3 col, vec3 pat_col, vec2 p_bg, vec2 center, float aa, vec4 aud_a, vec4 aud_b, vec3 c1, vec3 c3) {
	if (stage_spotlights > 0.001) {
		vec2 sp1 = center + vec2(sin(TIME * 0.7) * 0.42, cos(TIME * 0.55) * 0.25);
		vec2 sp2 = center + vec2(cos(TIME * 0.63) * 0.42, sin(TIME * 0.82) * 0.25);
		float beam1 = exp(-length(p_bg - sp1) * 4.2) * (0.5 + aud_a.w * 0.5);
		float beam2 = exp(-length(p_bg - sp2) * 4.2) * (0.5 + aud_b.x * 0.5);
		col += (c3 * beam1 + c1 * beam2) * stage_spotlights * 0.25;
	}

	if (center_emblem_style > 0 && center_emblem_opacity > 0.001) {
		vec2 q = (p_bg - center) / max(center_emblem_scale, 0.1);
		float r = length(q);
		float a = atan(q.y, q.x);
		float lw = (outline_width * bg_line_width) / max(center_emblem_scale, 0.1);
		float aa_e = aa / max(center_emblem_scale, 0.1);
		float d_emb = 1e5;

		if (center_emblem_style == 1) {
			float outer_r = abs(r - (0.85 + aud_a.y * 0.06));
			float inner_r = abs(r - INV_PHI2);
			float spider = abs(r - (INV_PHI3 + 0.05 * cos(a * 3.0 + TIME * 1.5)));
			d_emb = min(outer_r, min(inner_r, spider));
		} else if (center_emblem_style == 2) {
			int b_i = int(mod(floor(((a + PI_VAL) / TAU_VAL) * 16.0), 16.0));
			float b_h = shape_band(band_at(b_i), 1.2) * 0.42;
			float seg_a = abs(fract(((a + PI_VAL) / TAU_VAL) * 16.0) - 0.5);
			float bar = max(abs(r - (0.55 + b_h * 0.5)) - b_h * 0.5, (seg_a - 0.32) * r * 0.35);
			d_emb = min(abs(r - 0.50), bar);
		} else if (center_emblem_style == 3) {
			float star8 = sd_star(rot2d(q, TIME * 0.25), 0.72 + aud_a.y * 0.06, 8, 3.2);
			d_emb = min(abs(star8), abs(r - INV_PHI));
		} else if (center_emblem_style == 4) {
			float pump = (aud_a.x * 0.12 + aud_a.y * 0.08);
			d_emb = min(abs(r - (0.82 + pump)), min(abs(r - (INV_PHI * 0.82 + pump * 0.7)), abs(r - (INV_PHI2 * 0.82 + pump * 1.2))));
		} else {
			float wave = sin(a * 8.0 + TIME * 6.0) * 0.08 * aud_a.y + cos(a * 16.0 - TIME * 9.0) * 0.05 * aud_b.x;
			d_emb = abs(r - (INV_PHI + wave));
		}

		col = mix(col, pat_col, cov(d_emb - lw * 0.6, aa_e) * center_emblem_opacity);
	}
	return col;
}

// --- Dispatcher Sfondo ---
vec3 draw_drifting_background(
	vec3 col, vec3 pat_col, vec2 p_bg, vec2 center, float time, float aa,
	int act_bg, int act_par, vec4 aud_a, vec4 aud_b,
	float sc_m, float ang_a, int sub_var, vec3 c1, vec3 c2, vec3 c3, vec3 c4
) {
	float bt = time * bg_drift_speed;
	float bass = aud_a.y;

	// --- Generic sliders: they used to work on one or two styles only, now they reach every style ---
	// Tilt: the styles without their own rotation turn around the centre of the screen.
	if (act_bg == 0 || act_bg == 3 || act_bg == 10 || act_bg == 19) {
		p_bg = center + rot2d(p_bg - center, bg_geo_angle + ang_a);
	}
	// Bass shockwave: a ring that pushes the pattern outwards as it crosses it.
	if (bg_bass_shockwave > 0.001 && act_bg != 2) {
		vec2 dc = p_bg - center;
		float dist_c = length(dc) + 1e-4;
		float wave_r = fract(TIME * 0.65) * 1.4;
		float ring_d = (dist_c - wave_r) * 9.0;
		float ring_hit = exp(-ring_d * ring_d) * bass * bg_bass_shockwave;
		p_bg += dc / dist_c * ring_hit * 0.045;
	}
	// Row step dance: horizontal slices slide in opposite directions on the kick.
	if (bg_row_step_dance > 0.001 && act_bg != 1 && act_bg != 2) {
		float row = floor(p_bg.y * 7.0);
		float step_dir = (mod(row, 2.0) < 0.5) ? 1.0 : -1.0;
		p_bg.x += step_dir * bg_row_step_dance * (bass * 0.06 + sin(bt * 3.0 + row) * 0.008);
	}
	vec3 col_before = col;

	if (act_bg == 0) {
		col = draw_topographic_bg(col, pat_col, p_bg, bt, aa, aud_a.y, aud_a.x, sc_m);
	} else if (act_bg == 1) {
		col = draw_geometric_bg(col, pat_col, p_bg, bt, aa, aud_a, aud_b, sc_m, ang_a);
	} else if (act_bg == 2) {
		col = draw_music_icons_bg(col, pat_col, p_bg, center, bt, aa, aud_a, aud_b, sc_m, ang_a, c1, c2, c3, c4);
	} else if (act_bg == 3) {
		col = draw_vinyl_grooves_bg(col, pat_col, p_bg, center, bt, aa, aud_a, aud_b, sc_m, sub_var);
	} else if (act_bg == 4) {
		col = draw_horizon_spectrogram_bg(col, pat_col, p_bg, bt, aa, aud_a, aud_b, sc_m, ang_a);
	} else if (act_bg == 5) {
		col = draw_pcb_synth_bg(col, pat_col, p_bg, bt, aa, aud_a, aud_b, sc_m, ang_a);
	} else if (act_bg == 6) {
		col = draw_led_matrix_bg(col, pat_col, p_bg, bt, aa, aud_a, aud_b, sc_m, ang_a, c1, c2, c3, c4);
	} else if (act_bg == 7) {
		col = draw_braided_tape_bg(col, pat_col, p_bg, bt, aa, aud_a, aud_b, sc_m, ang_a);
	} else if (act_bg == 8) {
		col = draw_sheet_music_bg(col, pat_col, p_bg, bt, aa, aud_a, aud_b, sc_m, ang_a);
	} else if (act_bg == 9) {
		col = draw_acoustic_foam_bg(col, pat_col, p_bg, bt, aa, aud_a, aud_b, sc_m, ang_a);
	} else if (act_bg == 10) {
		col = draw_oscilloscope_radar_bg(col, pat_col, p_bg, center, bt, aa, aud_a, aud_b, sc_m, sub_var);
	} else if (act_bg == 11) {
		col = draw_piano_roll_bg(col, pat_col, p_bg, center, bt, aa, aud_a, aud_b, sc_m, ang_a, c1, c2, c3, c4);
	} else if (act_bg == 12) {
		col = draw_op_art_bg(col, pat_col, p_bg, center, bt, aa, aud_a, aud_b, sc_m, ang_a);
	} else if (act_bg == 13) {
		col = draw_voronoi_crystals_bg(col, pat_col, p_bg, bt, aa, aud_a, aud_b, sc_m, ang_a);
	} else if (act_bg == 14) {
		col = draw_art_deco_fans_bg(col, pat_col, p_bg, bt, aa, aud_a, aud_b, sc_m, ang_a);
	} else if (act_bg == 15) {
		col = draw_memphis_grunge_bg(col, pat_col, p_bg, bt, aa, aud_a, aud_b, sc_m, ang_a, sub_var);
	} else if (act_bg == 16) {
		col = draw_dna_helix_bg(col, pat_col, p_bg, bt, aa, aud_a, aud_b, sc_m, ang_a);
	} else if (act_bg == 17) {
		col = draw_cassette_wall_bg(col, pat_col, p_bg, bt, aa, aud_a, aud_b, sc_m, ang_a);
	} else if (act_bg == 18) {
		col = draw_hex_honeycomb_bg(col, pat_col, p_bg, bt, aa, aud_a, aud_b, sc_m, ang_a);
	} else if (act_bg == 19) {
		col = draw_tie_dye_bg(col, pat_col, p_bg, center, bt, aa, aud_a, aud_b, sc_m, c1, c2, c3, c4);
	} else if (act_bg == 20) {
		col = draw_speaker_tunnel_bg(col, pat_col, p_bg, center, bt, aa, aud_a, aud_b, sc_m, ang_a, c1, c2, c3, c4);
	} else if (act_bg == 21) {
		col = draw_ripple_moire_bg(col, pat_col, p_bg, center, bt, aa, aud_a, aud_b, sc_m, ang_a, c1, c2, c3, c4);
	} else if (act_bg == 22) {
		col = draw_outrun_grid_bg(col, pat_col, p_bg, center, bt, aa, aud_a, aud_b, sc_m, ang_a, c1, c2, c3, c4);
	} else {
		col = draw_starfield_warp_bg(col, pat_col, p_bg, center, bt, aa, aud_a, aud_b, sc_m, ang_a, c1, c2, c3, c4);
	}

	// Launchpad glow: wherever the style drew something, it lights up in the accent colour of the
	// band under it (bands run left to right across the screen). Music Icons has its own pads.
	if (bg_launchpad_glow > 0.001 && act_bg != 2) {
		float span = 2.0 * center.x;
		int b_i = int(clamp(p_bg.x / max(span, 0.01), 0.0, 0.999) * 16.0);
		float energy = shape_band(band_at(b_i), 1.1) * bg_music_reactivity;
		float drawn = clamp(length(col - col_before) / max(length(pat_col - col_before), 0.04), 0.0, 1.0);
		vec3 pad = bg_accent(b_i / 4, c1, c2, c3, c4);
		col = mix(col, pad, clamp(drawn * energy * bg_launchpad_glow * 0.45, 0.0, 0.6));
	}

	col = draw_parallax_layer(col, pat_col, p_bg, bt, aa, act_par, aud_a, aud_b);
	col = draw_center_emblem_and_stage(col, pat_col, p_bg, center, aa, aud_a, aud_b, c1, c3);
	return col;
}

// =====================================================================
//   24 ARCHITECTURAL FOREGROUND STAGE STYLES (fg_style 0..23)
// =====================================================================

// Classic Single Wedge primitive used by fg_style = 0 (Mondrian Wedges) and fg_style = 5 (Torn/Shattered Shards)
vec3 draw_wedge_classic(
	vec3 col, vec2 p, vec2 corner, vec2 dir, float len, float rot,
	vec3 fill, vec3 line, float aa, float ow, vec2 sh_off, float sh_op, float ht_dots,
	int style_id, float act_rough, float act_round, vec4 aud_a, vec4 aud_b
) {
	if (len <= 0.0001) {
		return col;
	}
	vec2 d = (p - corner) * dir;
	float max_reach = len * 1.35 + ow * 2.0 + 0.06;
	if (d.x > max_reach || d.y > max_reach || d.x < -0.05 || d.y < -0.05) {
		return col;
	}

	vec2 n = rot2d(vec2(INV_SQRT2, INV_SQRT2), rot);
	float cut_dist = len * INV_SQRT2;
	float on = smoothstep(0.0, 0.02, len);
	float along = d.x - d.y;
	float sd_plane = dot(d, n) - cut_dist;
	float detail = 0.0;

	if (style_id == 5) {
		// Faceted angular crystal shards & torn collage
		float ang = atan(d.y, max(d.x, 1e-5));
		float shard = abs(sin(ang * 6.0 + rot * 3.0)) * 0.055 * (1.0 + aud_a.x * 0.7);
		sd_plane += shard;
		detail = smoothstep(0.010, 0.0, abs(sin(ang * 6.0 + rot * 3.0) * 0.04)) * fg_detail_intensity;
	}
	if (act_rough > 0.001) {
		float tear = (sin(along * fg_edge_roughness_freq) * 0.6 + cos(along * fg_edge_roughness_freq * 2.3 + 1.7) * 0.4);
		sd_plane += tear * 0.018 * act_rough;
	}
	if (act_round > 0.001) {
		sd_plane -= act_round * 0.22;
	}

	float sd = max(sd_plane, max(-d.x, -d.y));
	if (sh_op > 0.001) {
		vec2 d_sh = d - sh_off * dir;
		float sh_delta = dot(sh_off * dir, n);
		float sd_sh = max(sd_plane - sh_delta, max(-d_sh.x, -d_sh.y));
		col = mix(col, outline_color.rgb, cov(sd_sh - ow, aa) * on * sh_op);
	}
	col = mix(col, line, cov(sd - ow, aa) * on);
	vec3 final_fill = mix(fill * (1.0 + ht_dots), line, detail * 0.55);
	col = mix(col, final_fill, cov(sd, aa) * on);
	return col;
}

// Master Architectural Foreground Composer for fg_style 1..23.
// Builds whole-stage compositions with Golden Ratio proportions.
// FIXED: size_*, react_*, fg_edge_roughness and fg_corner_roundness used to reach only the wedges
// (fg 0 and 5). Here the size sliders scale S per region (0 hides that region), the react sliders
// scale the audio, and roughness/roundness go through paint_fg's `emod`.
vec3 draw_foreground_architecture(
	vec3 col, vec2 p, vec2 ext, vec2 center, float aa, float ow, vec2 sh_off, float sh_op, float ht_dots,
	int act_fg, float S_in, float act_rough, float act_round, vec4 aud_a, vec4 aud_b,
	vec3 c1, vec3 c2, vec3 c3, vec3 c4, vec3 c_tl2, vec3 c_tr2, vec3 line
) {
	float size_local = fg_cluster_blend(p, ext, size_top_left, size_top_right, size_bottom_left, size_bottom_right, size_side_edges);
	if (size_local < 0.01) {
		return col;
	}
	float react_local = fg_cluster_blend(p, ext, react_top_left, react_top_right, react_bottom_left, react_bottom_right, react_side_edges);
	float S = S_in * clamp(size_local, 0.35, 2.0);
	float sub = aud_a.x * react_local;
	float bass = aud_a.y * react_local;
	float lowm = aud_a.z * react_local;
	float midb = aud_a.w * react_local;
	float himid = aud_b.x * react_local;
	float high_pk = aud_b.y * react_local;
	float det_str = fg_detail_intensity;
	vec3 sh_col = outline_color.rgb;

	// Symmetrical corner folding coordinates (q_edge.x = distance from left/right edge, q_edge.y = distance from top/bottom edge)
	vec2 q_edge = vec2(min(p.x, ext.x - p.x), min(p.y, ext.y - p.y));

	// Edge modifier for paint_fg: torn edges + rounding swell, and a fade-out as a region's size goes to 0
	float along_e = (q_edge.x < q_edge.y) ? p.y : p.x;
	float tear = sin(along_e * fg_edge_roughness_freq) * 0.6 + cos(along_e * fg_edge_roughness_freq * 2.3 + 1.7) * 0.4;
	float emod = tear * 0.018 * act_rough - act_round * 0.22 + (1.0 - smoothstep(0.01, 0.35, size_local)) * 0.6;
	vec2 corner_sign = vec2(p.x < center.x ? 1.0 : -1.0, p.y < center.y ? 1.0 : -1.0);
	vec2 sh_local = sh_off * corner_sign;

	if (act_fg == 1) {
		// 1. SOUND SYSTEM WOOFER TOWERS (Left & Right Vertical Speaker Cabinets with 3 Golden-Ratio Cones: R, R/phi, R/phi^2)
		// FIXED: cones now sit inside the cabinet and their heights follow the screen height.
		float cab_w = 0.26 * S * (1.0 + sub * 0.04);
		float cx = cab_w * 0.5;
		float d_cab = q_edge.x - cab_w + max(0.0, 0.08 - q_edge.y) * 0.5;
		float d_cab_sh = (q_edge.x - abs(sh_off.x)) - cab_w;
		float cab_bolts = length(vec2(abs(q_edge.x - cab_w * 0.82), mod(p.y, 0.18) - 0.09)) - 0.010;
		col = paint_fg(emod, col, d_cab, d_cab_sh, c_tr2, line, sh_col, aa, ow, sh_op, ht_dots, cov(cab_bolts, aa));

		// 3 stacked speaker cones along the vertical tower (Bottom Woofer, Mid Cone, Top Tweeter)
		vec2 p_bot = vec2(q_edge.x - cx, p.y - ext.y * 0.70);
		vec2 p_mid = vec2(q_edge.x - cx, p.y - ext.y * 0.42);
		vec2 p_top = vec2(q_edge.x - cx, p.y - ext.y * 0.21);

		float r_woof = cab_w * 0.36 * (1.0 + sub * 0.22 + bass * 0.14);   // max ~0.49*cab_w: stays inside
		float r_midc = r_woof * INV_PHI * (1.0 + midb * 0.18);
		float r_twet = r_woof * INV_PHI2 * (1.0 + high_pk * 0.24);

		float d_w = length(p_bot) - r_woof;
		float det_w = cov(abs(length(p_bot) - r_woof * INV_PHI) - 0.005, aa) + cov(length(p_bot) - r_woof * INV_PHI2, aa) * 0.6;
		col = paint_fg(emod, col, d_w, length(p_bot - sh_local) - r_woof, c1, line, sh_col, aa, ow, sh_op, ht_dots, det_w * det_str);

		float d_m = length(p_mid) - r_midc;
		float det_m = cov(abs(length(p_mid) - r_midc * INV_PHI) - 0.004, aa) + cov(length(p_mid) - r_midc * INV_PHI2, aa) * 0.6;
		col = paint_fg(emod, col, d_m, length(p_mid - sh_local) - r_midc, c2, line, sh_col, aa, ow, sh_op, ht_dots, det_m * det_str);

		float d_t = length(p_top) - r_twet;
		float det_t = cov(abs(p_top.y) - 0.006, aa);
		col = paint_fg(emod, col, d_t, length(p_top - sh_local) - r_twet, c4, line, sh_col, aa, ow, sh_op, ht_dots, det_t * det_str);

	} else if (act_fg == 2) {
		// 2. 60s LAVA LAMPS (NEW VARIANT): a tall lamp on each side edge; wax blobs leave the pool,
		// rise, merge and sink back, each one swelling with its own band. The old corner blobs were tiny.
		float side_id = (p.x < center.x) ? 0.0 : 1.0;
		float lx = q_edge.x - 0.17 * S;
		float top = 0.12 * ext.y;
		float bot = 0.82 * ext.y;
		float hh = (bot - top) * 0.5;
		float ly = p.y - (top + hh);
		float t01 = clamp((p.y - top) / (bot - top), 0.0, 1.0);
		float half_w = (0.075 + 0.045 * sin(t01 * PI_VAL)) * S;       // the glass bulges in the middle
		float d_glass = max(abs(lx) - half_w, abs(ly) - hh);

		// metal cap (a cone narrowing upwards) and base (a cone flaring downwards)
		float cap_t = clamp((top - p.y) / (0.07 * ext.y), 0.0, 1.0);
		float d_cap = max(abs(lx) - mix(0.075, 0.035, cap_t) * S, abs(p.y - (top - 0.035 * ext.y)) - 0.035 * ext.y);
		float base_t = clamp((p.y - bot) / (0.16 * ext.y), 0.0, 1.0);
		float d_base = max(abs(lx) - mix(0.075, 0.13, base_t) * S, abs(p.y - (bot + 0.08 * ext.y)) - 0.08 * ext.y);

		// the wax: a pool at the bottom that rises with the bass, plus 5 blobs fused with smin
		float d_wax = (bot - (0.04 + bass * 0.05) * ext.y) - p.y;
		for (int i = 0; i < 5; i++) {
			float fi = float(i);
			float ph = fi * 1.7 + side_id * 2.3;
			float cyc = 0.5 - 0.5 * cos(TIME * (0.21 + 0.06 * fi) + ph);   // 0 = in the pool, 1 = at the top
			float by = mix(bot - 0.02 * ext.y, top + 0.07 * ext.y, cyc);
			float bx = sin(TIME * 0.7 + ph * 2.0) * 0.025 * S;
			float b_lv = band_at(int(mod(fi * 3.0 + side_id * 8.0, 16.0))) * react_local;
			float br = (0.042 + 0.018 * fract(fi * INV_PHI)) * S * (1.0 + b_lv * 0.45);
			vec2 bp = vec2(lx - bx, (p.y - by) * (1.0 + 0.3 * sin(TIME * 0.9 + ph)));   // wobbling, stretching drop
			d_wax = smin(d_wax, length(bp) - br, 0.05 * S);
		}
		d_wax = max(d_wax, d_glass + 0.010 * S);

		float glare = cov(abs(lx + half_w * 0.55) - 0.005 * S, aa) * (1.0 - abs(ly) / hh) * det_str;
		col = paint_fg(emod, col, d_glass, d_glass + 0.014, c_tr2, line, sh_col, aa, ow, sh_op, ht_dots, glare);
		col += c1 * exp(-max(d_wax, 0.0) / (0.03 * S)) * cov(d_glass, aa) * (0.18 + bass * 0.25);
		float wax_shine = cov(abs(d_wax + 0.014 * S) - 0.003 * S, aa) * 0.5 * det_str;
		col = paint_fg(emod, col, d_wax, d_wax + 0.006, mix(c1, c4, t01 * 0.6), line, sh_col, aa, ow * 0.6, 0.0, ht_dots, wax_shine);
		float ridges = cov(abs(fract(p.y * 40.0) - 0.5) / 40.0 - 0.002, aa) * 0.4 * det_str;
		col = paint_fg(emod, col, d_cap, d_cap + 0.012, c3, line, sh_col, aa, ow, sh_op, ht_dots, ridges);
		col = paint_fg(emod, col, d_base, d_base + 0.012, c3, line, sh_col, aa, ow, sh_op, ht_dots, ridges);

	} else if (act_fg == 3) {
		// 3. SAUL BASS ELLIPTICAL SUNBURST CUTOUT STAGE (16 Trapezoidal Spectrum Blades around an Elliptical Arena)
		vec2 q = p - center;
		vec2 q_ell = q * vec2(INV_PHI, 1.0);
		float r_ell = length(q_ell);
		float a = atan(q.y, q.x);
		float num_rays = 24.0;
		float ray_id = floor(((a + PI_VAL) / TAU_VAL) * num_rays);
		float ray_uv = fract(((a + PI_VAL) / TAU_VAL) * num_rays) - 0.5;
		int b_i = int(mod(ray_id, 16.0));
		float b_reach = shape_band(band_at(b_i), 1.15) * 0.14 * S;

		// Outer ring + inner stepped Saul Bass cutouts
		float stage_ap = 0.56 - (0.06 * S + b_reach);
		float blade_w = abs(ray_uv) - 0.36;
		float d_outer = -(r_ell - (stage_ap + 0.08 * S));
		float d_blades = max(-(r_ell - stage_ap), blade_w * r_ell * 0.25);

		vec3 ray_c = (mod(ray_id, 3.0) < 0.5) ? c1 : ((mod(ray_id, 3.0) < 1.5) ? c2 : c3);
		col = paint_fg(emod, col, d_outer, d_outer + 0.014, c_tr2, line, sh_col, aa, ow, sh_op, ht_dots, 0.0);
		col = paint_fg(emod, col, d_blades, d_blades + 0.012, ray_c, line, sh_col, aa, ow, sh_op, ht_dots, 0.0);

	} else if (act_fg == 4) {
		// 4. CRISS-CROSS 35MM CINEMA FILM & MAGNETIC TAPE X-STRAPS (Overlapping ribbons across the 4 corners)
		vec2 n1 = rot2d(vec2(INV_SQRT2, INV_SQRT2), 0.22 + sin(TIME * 1.4) * 0.04);
		vec2 n2 = rot2d(vec2(INV_SQRT2, INV_SQRT2), -0.24 - cos(TIME * 1.2) * 0.04);
		float pos1 = dot(q_edge, n1);
		float pos2 = dot(q_edge, n2);
		float along1 = dot(q_edge, vec2(-n1.y, n1.x)) + TIME * 0.18;
		float along2 = dot(q_edge, vec2(-n2.y, n2.x)) - TIME * 0.15;

		float d_strap1 = abs(pos1 - (0.30 * S + bass * 0.05)) - 0.052 * S;
		float d_strap2 = abs(pos2 - (0.20 * S + midb * 0.05)) - 0.042 * S;

		// 35mm sprocket holes along both edges of the film strip
		float sp1 = sd_box(vec2(mod(along1, 0.045) - 0.0225, abs(pos1 - (0.30 * S + bass * 0.05)) - 0.036 * S), vec2(0.009, 0.006));
		float sp2 = sd_box(vec2(mod(along2, 0.045) - 0.0225, abs(pos2 - (0.20 * S + midb * 0.05)) - 0.028 * S), vec2(0.008, 0.005));

		col = paint_fg(emod, col, d_strap1, d_strap1 + 0.014, c1, line, sh_col, aa, ow, sh_op, ht_dots, cov(sp1, aa) * det_str);
		col = paint_fg(emod, col, d_strap2, d_strap2 + 0.014, c4, line, sh_col, aa, ow, sh_op, ht_dots, cov(sp2, aa) * det_str);

	} else if (act_fg == 6) {
		// 6. TWIN DJ TURNTABLE BATTLE-DECKS & TONEARMS (Complete corner platters + S-tonearm + pitch fader)
		vec2 deck_c = vec2(0.06, 0.06);
		vec2 dp = q_edge - deck_c;
		float r = length(dp);
		float a = atan(dp.y, dp.x) + TIME * 2.4 + bass * 1.2;
		float r_plat = 0.36 * S * (1.0 + sub * 0.08);
		float r_vinyl = r_plat * 0.90;
		float r_label = r_vinyl * INV_PHI2;

		// Platter base + Strobe dots
		float strobe = cov(max(abs(r - r_plat * 0.95) - 0.008, abs(sin(a * 28.0)) - 0.45), aa);
		col = paint_fg(emod, col, r - r_plat, length(dp - sh_local) - r_plat, c3, line, sh_col, aa, ow, sh_op, ht_dots, strobe * det_str);

		// Dark Vinyl Record with spiral microgrooves
		float grooves = cov(abs(fract(r * 38.0) - 0.5) / 38.0 - 0.003, aa) * 0.55;
		col = paint_fg(emod, col, r - r_vinyl, r - r_vinyl + 0.008, c_tr2, line, sh_col, aa, ow, 0.2, ht_dots, grooves * det_str);

		// Colored Record Label + Spindle Hole
		float label_sec = step(0.0, sin(a * 2.0)) * 0.45;
		float spindle = cov(r - 0.018, aa);
		col = paint_fg(emod, col, r - r_label, r - r_label + 0.005, c4, line, sh_col, aa, ow, 0.0, ht_dots, max(label_sec, spindle) * det_str);

		// Separate Pivoting Tonearm & Headshell Cartridge riding the groove!
		vec2 pivot = vec2(r_plat * 1.08, 0.08 * S);
		vec2 needle = vec2(r_vinyl * 0.62, r_vinyl * (0.48 + 0.04 * sin(TIME * 3.0) + high_pk * 0.05));
		float d_arm = min(length(q_edge - pivot) - 0.042 * S, sd_seg(q_edge, pivot, needle) - 0.010 * S);
		float d_cart = sd_round_box(rot2d(q_edge - needle, -0.65), vec2(0.028, 0.016) * S, 0.004);
		float d_tonearm = min(d_arm, d_cart);
		col = paint_fg(emod, col, d_tonearm, d_tonearm + 0.010, c1, line, sh_col, aa, ow * 0.85, sh_op, ht_dots, 0.0);

	} else if (act_fg == 7) {
		// 7. BRAIDED MONSTER AUDIO CABLES & 6.3MM TRS JACKS (Weaving serpentine cables along perimeter)
		float b_dist = q_edge.x * INV_SQRT2 + q_edge.y * INV_SQRT2;
		float b_along = (q_edge.x - q_edge.y) * INV_SQRT2;
		float w_a = sin(b_along * 14.0 + TIME * 4.0) * 0.032 * (1.0 + bass * 0.6);
		float w_b = -w_a;
		float d_c1 = abs(b_dist - 0.24 * S - w_a) - 0.034 * S;
		float d_c2 = abs(b_dist - 0.24 * S - w_b) - 0.034 * S;
		float coils = cov(abs(fract(b_along * 36.0) - 0.5) / 36.0 - 0.004, aa) * 0.5 * det_str;

		if (cos(b_along * 14.0 + TIME * 4.0) > 0.0) {
			col = paint_fg(emod, col, d_c2, d_c2 + 0.012, c2, line, sh_col, aa, ow, sh_op, ht_dots, coils);
			col = paint_fg(emod, col, d_c1, d_c1 + 0.012, c1, line, sh_col, aa, ow, sh_op, ht_dots, coils);
		} else {
			col = paint_fg(emod, col, d_c1, d_c1 + 0.012, c1, line, sh_col, aa, ow, sh_op, ht_dots, coils);
			col = paint_fg(emod, col, d_c2, d_c2 + 0.012, c2, line, sh_col, aa, ow, sh_op, ht_dots, coils);
		}

	} else if (act_fg == 8) {
		// 8. 1920s ART DECO GATSBY PROSCENIUM ARCH & ZIGGURAT PILLARS (True full-perimeter stepped architecture)
		float step1 = step(q_edge.y, 0.38 * S) * 0.055 * S + step(q_edge.y, 0.22 * S) * 0.055 * S;
		float d_pillar = q_edge.x - (0.095 * S + step1 + bass * 0.025);
		float step_top = step(q_edge.x, 0.42 * S) * 0.045 * S + step(q_edge.x, 0.24 * S) * 0.045 * S;
		float d_cornice = q_edge.y - (0.055 * S + step_top + sub * 0.02);
		float d_arch = min(d_pillar, d_cornice);

		// Sunburst fan rays in the corners
		float r_c = length(q_edge);
		float a_c = atan(q_edge.y, q_edge.x);
		float d_fan = r_c - (0.34 * S + 0.025 * abs(sin(a_c * 12.0)) + midb * 0.04);
		float deco_lines = cov(abs(fract(d_arch * 26.0) - 0.5) / 26.0 - 0.004, aa) * 0.65 * det_str;

		col = paint_fg(emod, col, d_fan, d_fan + 0.014, c1, line, sh_col, aa, ow, sh_op, ht_dots, abs(sin(a_c * 12.0)) * 0.4 * det_str);
		col = paint_fg(emod, col, d_arch, d_arch + 0.014, c4, line, sh_col, aa, ow, sh_op, ht_dots, deco_lines);

	} else if (act_fg == 9) {
		// 9. MESHING 3-GEAR GOLDEN RATIO CLOCKWORK TRAINS (3 distinct tangent gears counter-rotating in each corner!)
		float r1 = 0.22 * S;
		float r2 = r1 * INV_PHI;
		float r3 = r2 * INV_PHI;
		vec2 g1_c = vec2(0.06, 0.06);
		vec2 g2_c = g1_c + vec2(r1 + r2 + 0.018 * S, 0.05 * S);
		vec2 g3_c = g1_c + vec2(0.05 * S, r1 + r3 + 0.016 * S);

		float omega = TIME * 1.4 + bass * 0.8;
		// Gear 1 (Large Driver, 16 teeth)
		vec2 p1 = q_edge - g1_c;
		float a1 = atan(p1.y, p1.x) + omega;
		float d_g1 = length(p1) - (r1 + smoothstep(-0.2, 0.2, cos(a1 * 16.0)) * 0.026 * S);
		float sp1 = cov( max(abs(length(p1) - r1 * 0.55) - 0.025 * S, -abs(sin(a1 * 3.0)) + 0.25), aa);

		// Gear 2 (Medium Driven, 10 teeth, counter-rotating at PHI speed!)
		vec2 p2 = q_edge - g2_c;
		float a2 = atan(p2.y, p2.x) - omega * PHI + 0.31;
		float d_g2 = length(p2) - (r2 + smoothstep(-0.2, 0.2, cos(a2 * 10.0)) * 0.022 * S);
		float sp2 = cov(abs(length(p2) - r2 * 0.48) - 0.014 * S, aa);

		// Gear 3 (Small Pinion, 6 teeth, counter-rotating)
		vec2 p3 = q_edge - g3_c;
		float a3 = atan(p3.y, p3.x) - omega * PHI * PHI;
		float d_g3 = length(p3) - (r3 + smoothstep(-0.2, 0.2, cos(a3 * 6.0)) * 0.018 * S);
		float sp3 = cov(length(p3) - r3 * 0.32, aa);

		col = paint_fg(emod, col, d_g2, d_g2 + 0.012, c2, line, sh_col, aa, ow, sh_op, ht_dots, sp2 * det_str);
		col = paint_fg(emod, col, d_g3, d_g3 + 0.012, c4, line, sh_col, aa, ow, sh_op, ht_dots, sp3 * det_str);
		col = paint_fg(emod, col, d_g1, d_g1 + 0.014, c1, line, sh_col, aa, ow, sh_op, ht_dots, sp1 * det_str);

	} else if (act_fg == 10) {
		// 10. 90s MTV COMIC "KAPOW!" BORDER (wavy starburst ring around the elliptical arena)
		vec2 q = p - center;
		vec2 q_ell = q * vec2(INV_PHI, 1.0);
		float r_ell = length(q_ell);
		float a = atan(q.y, q.x);
		float freq = 18.0;
		float sharpness = 1.2;

		float s1 = pow(abs(sin(a * freq + TIME * 1.5)), sharpness) * (0.14 + sub * 0.10) * S;
		float s2 = pow(abs(cos(a * (freq * INV_PHI) - TIME * 2.1)), sharpness) * (0.11 + high_pk * 0.12) * S;

		float d_ring1 = -(r_ell - (0.58 - s1));
		float d_ring2 = -(r_ell - (0.63 - s2));
		col = paint_fg(emod, col, d_ring1, d_ring1 + 0.014, c1, line, sh_col, aa, ow, sh_op, ht_dots, 0.0);
		col = paint_fg(emod, col, d_ring2, d_ring2 + 0.010, c4, line, sh_col, aa, ow, sh_op, ht_dots, 0.0);

	} else if (act_fg == 12) {
		// 12. MANGA FOCUS LINES (NEW VARIANT): ~56 thin radial slivers, sharp near a clear centre zone,
		// widening towards the edges, with stepped flickering lengths like manga concentration lines.
		vec2 q = p - center;
		float r = length(q * vec2(INV_PHI, 1.0));
		float ang01 = (atan(q.y, q.x) + PI_VAL) / TAU_VAL;
		const float n_lines = 56.0;

		for (int layer = 0; layer < 2; layer++) {
			float shift = (layer == 0) ? 0.0 : 0.5;
			float x = ang01 * n_lines + shift;
			float id = floor(x);
			float u = fract(x) - 0.5;
			float h = hash21(vec2(id, 3.7 + float(layer) * 11.0));
			float jit = hash21(vec2(id, floor(TIME * 9.0) + float(layer) * 5.0));

			float inner = ((layer == 0) ? 0.30 : 0.44) * S + 0.10 * h * S + (sub * 0.05 + bass * 0.04) * S;
			float reach = (0.30 + 0.55 * jit) * (1.0 + high_pk * 0.5);
			float w_max = 0.12 + 0.30 * h;
			float t = clamp((r - inner) / max(reach, 0.05), 0.0, 1.0);
			float w = w_max * t;
			float d_sl = (abs(u) - w) * r * TAU_VAL / n_lines;
			d_sl = max(d_sl, inner - r);

			vec3 f_col = (layer == 0) ? c4 : c1;
			col = paint_fg(emod, col, d_sl, d_sl + 0.010, f_col, line, sh_col, aa, ow * 0.55, (layer == 0) ? sh_op * 0.6 : 0.0, ht_dots, 0.0);
		}

	} else if (act_fg == 11) {
		// 11. 16-BAND STUDIO EQUALIZER PILLARS & FLOATING PEAK CAPS (Discrete rounded pills on Left & Right margins)
		float lane_h = 1.0 / 8.0;
		float lane_idx = clamp(floor(p.y / lane_h), 0.0, 7.0);
		float ly = (fract(p.y / lane_h) - 0.5) * lane_h;
		int b_i = int(lane_idx) + ((p.x < center.x) ? 0 : 8);

		float bar_len = (0.06 + shape_band(band_at(b_i), 1.25) * 0.22) * S;
		float pk_pos  = (0.06 + shape_band(peak_at(b_i), 1.25) * 0.22) * S + 0.024 * S;

		float d_bar = sd_round_box(vec2(q_edge.x - bar_len * 0.5, ly), vec2(bar_len * 0.5, lane_h * 0.34), 0.015);
		float d_cap = sd_round_box(vec2(q_edge.x - pk_pos, ly), vec2(0.012 * S, lane_h * 0.34), 0.006);

		vec3 b_col = (lane_idx < 2.0) ? c1 : ((lane_idx < 5.0) ? c2 : c3);
		float seg_ticks = cov(abs(fract(q_edge.x * 32.0) - 0.5) / 32.0 - 0.003, aa) * 0.5 * det_str;
		col = paint_fg(emod, col, d_bar, d_bar + 0.012, b_col, line, sh_col, aa, ow * 0.85, sh_op, ht_dots, seg_ticks);
		col = paint_fg(emod, col, d_cap, d_cap + 0.008, c4, line, sh_col, aa, ow * 0.75, sh_op, ht_dots, 0.0);

	} else if (act_fg == 13) {
		// 13. 1970s SUPERGRAPHIC CONTINUOUS S-CURVE RAINBOW RIBBONS (4 parallel rounded tracks wrapping the corners)
		// FIXED: d_arc is now a continuous distance field (arc in the corner, straight beyond it).
		vec2 pivot = vec2(0.36 * S, 0.36 * S);
		vec2 rel = q_edge - pivot;
		float d_arc = length(max(-rel, vec2(0.0))) - 0.30 * S;
		float w_step = (0.042 + bass * 0.012) * S;

		// 4 concentric parallel 70s stripes (c1, c2, c3, c4)
		for (int i = 0; i < 4; i++) {
			float fi = float(i);
			float d_band = abs(d_arc + fi * w_step) - w_step * 0.52;
			vec3 r_col = (i == 0) ? c1 : ((i == 1) ? c2 : ((i == 2) ? c3 : c4));
			col = paint_fg(emod, col, d_band, d_band + 0.012, r_col, line, sh_col, aa, ow * 0.85, (i == 0) ? sh_op : 0.0, ht_dots, 0.0);
		}

	} else if (act_fg == 14) {
		// 14. 80s SYNTHWAVE SLICED SUNSET & WIREFRAME MOUNTAIN PEAKS
		// FIXED: the slice gaps are now really cut out of the sun, wider towards the edge/horizon.
		vec2 sun_c = vec2(0.12 * S, 0.12 * S);
		float r_sun = length(q_edge - sun_c) - (0.34 + sub * 0.05) * S;
		float thr = clamp(q_edge.y * 2.6 - 0.45, -0.75, 0.75);
		float slice_w = sin(q_edge.y * 52.0 - TIME * 3.5) - thr;
		float d_sun = max(r_sun, slice_w * 0.05);

		// Jagged Low-Poly Mountains along the bottom/top edges
		float m_x = p.x * 5.0;
		float m_h = (0.065 + 0.045 * abs(fract(m_x) - 0.5) * 2.0 + 0.03 * sin(floor(m_x) * 2.3) + bass * 0.035) * S;
		float d_mtn = q_edge.y - m_h;
		float wf_grid = cov(min(abs(fract(m_x * 2.0) - 0.5) / 10.0, abs(fract(q_edge.y * 24.0) - 0.5) / 24.0) - 0.003, aa) * det_str;

		col = paint_fg(emod, col, d_sun, d_sun + 0.014, c4, line, sh_col, aa, ow, sh_op, ht_dots, 0.0);
		col = paint_fg(emod, col, d_mtn, d_mtn + 0.012, c1, line, sh_col, aa, ow, sh_op, ht_dots, wf_grid);

	} else if (act_fg == 15) {
		// 15. BROADWAY MARQUEE (NEW VARIANT, replaces the popup windows that looked like the VU boxes):
		// a frame of chasing lightbulbs around the whole screen; each bulb burns with the band of its
		// position and the chase speeds up with the bass. Corners carry a big star bulb.
		float m_in = 0.045 * S;
		float d_rim = min(q_edge.x, q_edge.y) - 2.0 * m_in;
		float d_rim_sh = min(q_edge.x - abs(sh_off.x), q_edge.y - abs(sh_off.y)) - 2.0 * m_in;
		float rivets = cov(abs(min(q_edge.x, q_edge.y) - 2.0 * m_in + 0.006 * S) - 0.002 * S, aa) * det_str;
		col = paint_fg(emod, col, d_rim, d_rim_sh, c_tr2, line, sh_col, aa, ow, sh_op, ht_dots, rivets);

		bool vert = q_edge.x < q_edge.y;
		float along_m = vert ? p.y : p.x;
		float across_m = (vert ? q_edge.x : q_edge.y) - m_in;
		float spacing = 0.075 * S;
		float idx = floor(along_m / spacing + 0.5);
		float side_k = vert ? ((p.x < center.x) ? 0.0 : 1.0) : ((p.y < center.y) ? 2.0 : 3.0);
		vec2 bp = vec2(along_m - idx * spacing, across_m);
		float chase = floor(TIME * (5.0 + bass * 6.0));
		float lit = (mod(idx + side_k + chase, 3.0) < 0.5) ? 1.0 : 0.25;
		float pos01 = clamp((vert ? p.y / ext.y : p.x / ext.x), 0.0, 0.999);
		float b_lv = shape_band(band_at(int(pos01 * 16.0)), 1.1) * react_local;
		float glow_k = clamp(lit * (0.45 + b_lv * 1.3), 0.0, 1.6);
		vec3 bulb_col = bg_accent(int(mod(idx + side_k, 4.0)), c1, c2, c4, c3);
		float r_bulb = 0.017 * S * (1.0 + glow_k * 0.25);
		float d_bulb = length(bp) - r_bulb;
		col += bulb_col * exp(-max(d_bulb, 0.0) / (0.018 * S)) * glow_k * 0.35;
		col = paint_fg(emod, col, d_bulb, d_bulb + 0.006, mix(bulb_col * 0.45, bulb_col * 1.25, clamp(glow_k, 0.0, 1.0)), line, sh_col, aa, ow * 0.6, 0.0, 0.0, 0.0);

		// corner star bulbs, spinning with the sub
		vec2 st_p = rot2d(q_edge - vec2(m_in * 2.6), TIME * 0.8 + sub * 1.5);
		float d_star = sd_star(st_p, (0.06 + high_pk * 0.02) * S, 5, 2.4);
		col += c4 * exp(-max(d_star, 0.0) / (0.025 * S)) * (0.25 + high_pk * 0.5);
		col = paint_fg(emod, col, d_star, d_star + 0.010, c4, line, sh_col, aa, ow, sh_op, ht_dots, 0.0);

	} else if (act_fg == 16) {
		// 16. 2020s ACID STARBURSTS & PHONK REDLINE RPM TACHOMETER GAUGES
		vec2 g_c = vec2(0.10, 0.10) * S;
		vec2 gp = q_edge - g_c;
		float r = length(gp);
		float a = atan(gp.y, gp.x);

		// Curved Segmented Tachometer Arc
		float d_ring = abs(r - 0.30 * S) - 0.032 * S;
		float seg_gap = step(0.72, fract(a * 11.0));
		float d_tach = max(d_ring, seg_gap * 0.02);
		float active_rpm = step(a / 1.5707963, clamp((bass + himid) * 0.85, 0.15, 1.0));
		vec3 tach_col = (a > 1.15) ? outline_flash_color.rgb : mix(c_tr2, c2, active_rpm);
		col = paint_fg(emod, col, d_tach, d_tach + 0.012, tach_col, line, sh_col, aa, ow * 0.8, sh_op, ht_dots, 0.0);

		// Razor-sharp Acid 4-Point & 8-Point Chrome Starbursts
		vec2 st_p = rot2d(q_edge - vec2(0.18, 0.16) * S, TIME * 0.6 + sub * 0.5);
		float d_star = sd_star(st_p, (0.19 + high_pk * 0.06) * S, 4, 3.6);
		col = paint_fg(emod, col, d_star, d_star + 0.014, c1, line, sh_col, aa, ow, sh_op, ht_dots, 0.0);

	} else if (act_fg == 17) {
		// 17. DARK SIDE PROG-ROCK GLASS PRISMS & 6 DISPERSED SPECTRUM BEAMS
		vec2 pr_c = vec2(0.18, 0.18) * S;
		vec2 pp = rot2d(q_edge - pr_c, 0.785398 + sin(TIME) * 0.08);
		float d_prism = sd_equilateral_triangle(pp, 0.16 * S * (1.0 + bass * 0.12));

		// 6 dispersing rainbow laser beams fanning out from the prism face
		for (int i = 0; i < 4; i++) {
			float fi = float(i) - 1.5;
			float b_lvl = (i == 0) ? sub : ((i == 1) ? bass : ((i == 2) ? midb : high_pk));
			vec2 b_dir = rot2d(vec2(1.0, 0.25), fi * 0.14);
			float d_beam = sd_seg(q_edge, pr_c, pr_c + b_dir * (0.35 + b_lvl * 0.25) * S) - (0.012 + b_lvl * 0.008) * S;
			vec3 bm_col = (i == 0) ? c1 : ((i == 1) ? c2 : ((i == 2) ? c3 : c4));
			col = paint_fg(emod, col, d_beam, d_beam + 0.008, bm_col, line, sh_col, aa, ow * 0.65, 0.2, ht_dots, 0.0);
		}
		float inner_tri = cov(abs(sd_equilateral_triangle(pp, 0.09 * S)) - 0.005, aa) * det_str;
		col = paint_fg(emod, col, d_prism, d_prism + 0.014, c_tl2, line, sh_col, aa, ow, sh_op, ht_dots, inner_tri);

	} else if (act_fg == 18) {
		// 18. 50s WURLITZER BUBBLE-TUBE PILASTERS & 1959 CADILLAC TAILFINS
		float tube_w = 0.085 * S;
		// FIXED: the corner term was negative everywhere inside the screen, so the tube filled it all.
		// The pilaster now ends in a quarter-disc jukebox crown in each corner.
		float d_tube = min(q_edge.x - tube_w, length(q_edge) - 0.30 * S);
		// Rising air bubbles inside the Wurlitzer tube + chrome collars
		float bub = length(vec2(q_edge.x - tube_w * 0.5, mod(p.y + TIME * 0.22, 0.09) - 0.045)) - 0.014 * S;
		float collars = cov(abs(fract(p.y * 7.0) - 0.5) / 7.0 - 0.008, aa);
		float det_b = max(cov(bub, aa), collars * 0.7) * det_str;
		col = paint_fg(emod, col, d_tube, d_tube + 0.014, c1, line, sh_col, aa, ow, sh_op, ht_dots, det_b);

		// Twin Rocket Tailfin in the corner
		float d_fin = sd_uneven_capsule(rot2d(q_edge - vec2(0.11, 0.11) * S, -0.785398), 0.055 * S, 0.012 * S, (0.22 + bass * 0.08) * S);
		col = paint_fg(emod, col, d_fin, d_fin + 0.012, c4, line, sh_col, aa, ow, sh_op, ht_dots, 0.0);

	} else if (act_fg == 19) {
		// 19. VELVET STAGE CURTAINS (NEW VARIANT, replaces the piano arcs that copied the turntables):
		// drapes on both sides, gathered by a golden tieback, with folds that ripple and a scalloped
		// valance across the top that breathes with the bass.
		float yn = clamp(p.y / ext.y, 0.0, 1.0);
		const float TIE = 0.58;
		float sway = sin(TIME * 1.1 + yn * 3.0 + ((p.x < center.x) ? 0.0 : 2.0)) * (0.010 + bass * 0.02) * S * yn;
		float cw = (yn < TIE)
			? mix(0.36, 0.13, smoothstep(0.0, TIE, yn)) * S
			: (0.13 + 0.15 * smoothstep(TIE, 1.0, yn)) * S;
		cw += sway;
		float d_drape = q_edge.x - cw;
		float u_f = q_edge.x / max(cw, 1e-3);
		float folds = 0.5 + 0.5 * cos(u_f * TAU_VAL * 3.5 + sin(yn * 4.0 + TIME * 0.7) * (0.6 + midb));
		vec3 velvet = c1 * (0.55 + 0.6 * folds);
		float sheen = cov(abs(folds - 0.92) - 0.03, aa * 6.0) * 0.35 * det_str;
		col = paint_fg(emod, col, d_drape, d_drape - abs(sh_off.x), velvet, line, sh_col, aa, ow, sh_op, ht_dots, sheen);

		// golden tieback rope
		vec2 tie_p = vec2(q_edge.x - 0.13 * S * 0.75, p.y - TIE * ext.y);
		float d_tie = sd_round_box(rot2d(tie_p, 0.35), vec2(0.06, 0.014) * S, 0.012 * S);
		col = paint_fg(emod, col, d_tie, d_tie + 0.008, c4, line, sh_col, aa, ow * 0.8, sh_op, ht_dots, 0.0);

		// valance: scallops along the top edge with a gold fringe
		float sw = 0.16 * S;
		float sv = fract(p.x / sw) - 0.5;
		float drop = (0.07 + 0.05 * sqrt(max(0.25 - sv * sv, 0.0)) * 2.0) * S * (1.0 + bass * 0.25);
		float d_val = p.y - drop;
		float v_folds = 0.5 + 0.5 * cos(sv * TAU_VAL * 2.0);
		float fringe = cov(abs(d_val + 0.012 * S) - 0.004 * S, aa) * det_str;
		col = paint_fg(emod, col, d_val, d_val - abs(sh_off.y), c2 * (0.6 + 0.5 * v_folds), line, sh_col, aa, ow, sh_op, ht_dots, fringe);

	} else if (act_fg == 20) {
		// 20. LUTHIER GUITAR FRETBOARDS & 6 VIBRATING STRINGS
		// FIXED: exactly 6 strings, real 12-TET fret spacing, inlays on frets 3-5-7-9.
		vec2 fp = rot2d(q_edge - vec2(0.16, 0.16) * S, -0.785398);
		float d_neck = sd_round_box(fp, vec2(0.11 * S, 0.34 * S), 0.015);
		float u = clamp((fp.y + 0.34 * S) / (0.68 * S), 0.0, 0.999);

		// Frets with real spacing (12-TET): lines at the integers of fret_n
		float fret_n = -12.0 * log2(1.0 - 0.5 * u);
		float dn_dy = (12.0 / 0.693147) * 0.5 / ((1.0 - 0.5 * u) * 0.68 * S);
		float frets = cov(abs(fract(fret_n + 0.5) - 0.5) / dn_dy - 0.003, aa) * 0.6;

		// Pearl inlays at frets 3-5-7-9
		float fi = floor(fret_n);
		float u_mid = 2.0 * (1.0 - exp2(-(fi + 0.5) / 12.0));
		bool has_inlay = (fi == 2.0 || fi == 4.0 || fi == 6.0 || fi == 8.0);
		float inlay = has_inlay ? cov(length(vec2(fp.x, fp.y - (u_mid * 0.68 * S - 0.34 * S))) - 0.016 * S, aa) * 0.85 : 0.0;

		// Exactly 6 vibrating strings
		float str_vib = sin(fp.y * 28.0 + TIME * 24.0) * 0.005 * (bass + midb);
		float sx = (fp.x + str_vib) / (0.032 * S);
		float strings = cov(max(abs(fract(sx) - 0.5) * 0.032 * S - 0.0025, abs(sx) - 3.0), aa) * 0.9;

		col = paint_fg(emod, col, d_neck, d_neck + 0.014, c1, line, sh_col, aa, ow, sh_op, ht_dots, max(frets, max(inlay, strings)) * det_str);

	} else if (act_fg == 21) {
		// 21. CONCERT LASER FANS (NEW VARIANT, replaces the small VU boxes): a laser head in each corner
		// fans 7 beams across the stage. The fan sweeps, every beam strobes with its band and the
		// beams fade with distance so the table in the middle stays readable.
		vec2 lo = vec2(0.05, 0.05) * S;
		vec2 lp = q_edge - lo;
		float r = length(lp);
		float a = atan(lp.y, lp.x);
		float corner_k = ((p.x < center.x) ? 0.0 : 1.0) + ((p.y < center.y) ? 0.0 : 2.0);
		float sweep = sin(TIME * (0.6 + 0.15 * corner_k) + corner_k * 1.9) * (0.22 + bass * 0.15);
		float fade = exp(-r / (1.0 * S)) * smoothstep(0.0, 0.05 * S, r);
		for (int i = 0; i < 7; i++) {
			float fi = float(i);
			float a_i = mix(0.10, 1.47, (fi + 0.5) / 7.0) + sweep * (1.0 - abs(fi - 3.0) / 6.0);
			float d_beam = abs(sin(a - a_i)) * r;
			if (cos(a - a_i) < 0.0) {
				continue;
			}
			float b_lv = shape_band(band_at(int(mod(fi * 2.0 + corner_k * 3.0, 16.0))), 1.2) * react_local;
			float strobe_k = 0.25 + b_lv * 1.3;
			vec3 b_col = bg_accent(int(mod(fi + corner_k, 4.0)), c1, c2, c3, c4);
			float w = (0.002 + 0.004 * b_lv) * S;
			col += b_col * (cov(d_beam - w, aa) * 0.8 + exp(-d_beam / (0.014 * S)) * 0.28) * strobe_k * fade;
		}
		// the laser head: a rounded housing with a lens that flashes on the highs
		vec2 hp = rot2d(q_edge - vec2(0.06, 0.06) * S, -0.785398);
		float d_head = sd_round_box(hp, vec2(0.075, 0.045) * S, 0.015 * S);
		float lens = cov(length(hp - vec2(0.0, 0.0)) - 0.022 * S, aa);
		col = paint_fg(emod, col, d_head, d_head + 0.012, c_tr2, line, sh_col, aa, ow, sh_op, ht_dots, 0.0);
		col = mix(col, mix(c4, vec3(1.0), high_pk * 0.6), lens * (0.6 + high_pk * 0.4));

	} else if (act_fg == 23) {
		// 23. EQUALIZER SKYLINE (NEW): a night city along the bottom edge, one building per band,
		// each rising with its band; windows light up with the level, a floating beacon marks the
		// peak and a far, darker skyline gives depth.
		float yb = ext.y - p.y;                                     // height above the bottom edge
		float pos01 = clamp(p.x / ext.x, 0.0, 0.999);

		// far skyline (no audio, slow parallax)
		float fw = 0.05 * S;
		float fx = p.x + TIME * 0.01;
		float f_id = floor(fx / fw);
		float f_h = (0.10 + 0.14 * hash21(vec2(f_id, 4.2))) * S;
		float d_far = max(abs(fract(fx / fw) - 0.5) * fw - fw * 0.46, yb - f_h);
		col = paint_fg(emod, col, d_far, d_far + 1.0, mix(c_tr2, outline_color.rgb, 0.45), line, sh_col, aa, ow * 0.5, 0.0, ht_dots, 0.0);

		// near buildings: 16 across the screen, one band each
		float bw = ext.x / 16.0;
		float b_id = floor(p.x / bw);
		float bx = (fract(p.x / bw) - 0.5) * bw;
		int b_i = int(clamp(b_id, 0.0, 15.0));
		float lvl = shape_band(band_at(b_i), 1.15) * react_local;
		float pk = shape_band(peak_at(b_i), 1.15) * react_local;
		float hb = hash21(vec2(b_id, 9.1));
		float b_half = bw * (0.36 + 0.08 * hb);
		float h = (0.07 + 0.06 * hb + 0.26 * lvl) * S;
		float d_bld = max(abs(bx) - b_half, yb - h);
		// stepped roof on some buildings
		if (hb > 0.5) {
			d_bld = min(d_bld, max(abs(bx) - b_half * 0.55, yb - h - 0.03 * S));
		}
		// windows: a grid; a floor is lit when it is below the band level
		vec2 wcell = vec2(bx / (b_half * 0.5), yb / (0.028 * S));
		vec2 wf = abs(fract(wcell) - 0.5);
		float floor_id = floor(wcell.y);
		float w_on = step(hash21(vec2(b_id * 7.0 + floor(wcell.x), floor_id)), 0.35 + lvl * 0.8);
		float win = step(wf.x, 0.28) * step(wf.y, 0.22) * step(yb, h - 0.02 * S) * step(abs(bx), b_half - 0.008 * S);
		vec3 b_col = bg_accent(int(mod(b_id, 4.0)), c1, c2, c3, c1);
		col = paint_fg(emod, col, d_bld, d_bld - abs(sh_off.y), b_col * 0.75, line, sh_col, aa, ow * 0.8, sh_op, ht_dots, 0.0);
		col = mix(col, c4 * (1.0 + lvl * 0.4), win * w_on * cov(d_bld + 0.004, aa) * (0.55 + 0.45 * det_str * 0.5));

		// peak beacon floating above each roof, blinking on the highs
		float d_beacon = sd_round_box(vec2(bx, yb - (0.07 + 0.06 * hb + 0.26 * pk) * S - 0.05 * S), vec2(b_half * 0.5, 0.008 * S), 0.004 * S);
		col += c4 * exp(-max(d_beacon, 0.0) / (0.012 * S)) * (0.2 + high_pk * 0.5);
		col = paint_fg(emod, col, d_beacon, d_beacon + 1.0, c4, line, sh_col, aa, ow * 0.5, 0.0, 0.0, 0.0);

	} else {
		// 22. CYBER-MECHA HEXAGONAL HUD VISOR & SLIDING ARMOR PLATES
		float slide = (sub * 0.04 + bass * 0.03) * S;
		float d_h1 = sd_hexagon(q_edge - vec2(0.08 - slide, 0.08 - slide) * S, 0.28 * S);
		float d_h2 = sd_hexagon(q_edge - vec2(0.24 + slide, 0.06) * S, 0.16 * S);
		float d_h3 = sd_hexagon(q_edge - vec2(0.06, 0.24 + slide) * S, 0.16 * S);
		float hud_ticks = cov(abs(sd_hexagon(q_edge - vec2(0.08 - slide, 0.08 - slide) * S, 0.20 * S)) - 0.004, aa) * det_str;

		col = paint_fg(emod, col, min(d_h2, d_h3), min(d_h2, d_h3) + 0.012, c3, line, sh_col, aa, ow, sh_op, ht_dots, 0.0);
		col = paint_fg(emod, col, d_h1, d_h1 + 0.014, c1, line, sh_col, aa, ow, sh_op, ht_dots, hud_ticks);
	}

	// Optional Sonic Wave Rings on peaks
	if (fg_sonic_rings > 0.001 && high_pk > 0.1) {
		float ring_r = (0.30 + fract(TIME * 1.6) * 0.22) * S;
		float ring_d = abs(length(q_edge) - ring_r) - ow * 0.35;
		float ring_a = cov(ring_d, aa) * (1.0 - fract(TIME * 1.6)) * high_pk * fg_sonic_rings * 0.55;
		col = mix(col, line, ring_a);
	}

	return col;
}

// =====================================================================
//                           FRAGMENT SHADER
// =====================================================================
void fragment() {
	float m = min(rect_size.x, rect_size.y);
	vec2 p_raw = UV * rect_size / m;
	vec2 ext = rect_size / m;
	vec2 center = ext * 0.5;
	float aa = 1.5 / m;
	float t = TIME * idle_speed;

	float sub = v_audio_a.x;
	float bass = v_audio_a.y;
	float lowm = v_audio_a.z;
	float midb = v_audio_a.w;
	float himid = v_audio_b.x;
	float high_pk = v_audio_b.y;
	float flash_trigger = v_audio_b.w;

	int act_bg = v_cfg_styles.x;
	int act_fg = v_cfg_styles.y;
	int act_par = v_cfg_styles.z;
	int act_cam_mode = v_cfg_styles.w;
	int act_kal_seg = v_cfg_misc.x;
	int act_kal_tgt = v_cfg_misc.y;
	int sub_var = v_cfg_misc.z;
	int act_preset_id = v_cfg_misc.w;
	float act_rough = v_cfg_look.x;
	float act_round = v_cfg_look.y;
	float bg_sc_mult = v_cfg_look.z;
	float bg_ang_add = v_cfg_look.w;
	float fg_sc_mult = v_cfg_fg.x;
	bool act_kal_on = v_cfg_fg.y > 0.5;

	// --- CAMERA EVENTS & LENS DISTORTION ---
	float flip_angle = v_cam_state.x;
	float flip_motion = v_cam_state.y;
	float cam_zoom = v_cam_state.z;
	float cam_tilt = v_cam_state.w;

	if (act_cam_mode == 1) {
		flip_angle *= 0.5;
	} else if (act_cam_mode == 2) {
		flip_angle = 0.0;
		cam_zoom *= (1.0 - flip_motion * 0.18);
	} else if (act_cam_mode == 3) {
		flip_angle = 0.0;
	} else if (act_cam_mode == 4) {
		flip_angle = 0.0;
	} else if (act_cam_mode == 5) {
		flip_angle = sin(flip_motion * PI_VAL * 2.0) * 0.85;
	} else if (act_cam_mode == 6) {
		flip_angle = 0.0;
		flip_motion = 0.0;
	} else if (act_cam_mode >= 7) {
		flip_angle = 0.0;
	}

	vec2 p = p_raw - center;

	if (sub_lens_warp > 0.001) {
		float r_c = length(p);
		p *= (1.0 - sub * sub_lens_warp * 0.35 * exp(-r_c * 2.2));
	}

	if (act_cam_mode >= 7) {
		float ev_iv = max(flip_interval, 0.1);
		float ev_u = clamp(mod(TIME, ev_iv) / max(flip_duration, 0.01), 0.0, 1.0);
		p = apply_camera_event(p, p_raw, center, ext, act_cam_mode, ev_u, sin(ev_u * PI_VAL), smoothstep(0.0, 1.0, ev_u), floor(TIME / ev_iv), bass, sub);
	}

	if (act_cam_mode == 3 && flip_motion > 0.01) {
		float slice_id = floor(p_raw.y * camera_glitch_slices);
		float slice_shift = (hash21(vec2(slice_id, floor(TIME * 18.0))) - 0.5) * 0.12 * flip_motion;
		p.x += slice_shift;
	}

	float swirl_ang = (act_cam_mode == 4) ? (flip_motion * camera_vortex_strength * length(p)) : 0.0;

	p = rot2d(p, flip_angle + cam_tilt + swirl_ang) * cam_zoom;
	p += center;
	p = abs(mod(p + ext, ext * 2.0) - ext);

	if (act_kal_on && (act_kal_tgt == 1 || act_kal_tgt == 2)) {
		p = apply_kaleidoscope(p, center, act_kal_seg, kaleidoscope_spin_speed, kaleidoscope_bass_twist, kaleidoscope_radial_pulse, kaleidoscope_fracture, bass, sub);
		p = abs(mod(p + ext, ext * 2.0) - ext);
	}

	// --- RESOLVE PALETTE & ERA COLOR HARMONY ---
	vec3 base = background_color.rgb;
	vec3 pat_col = bg_pattern_color.rgb;
	vec3 c_br1 = tone(wedge_br_1, base);
	vec3 c_br2 = tone(wedge_br_2, base);
	vec3 c_br3 = tone(wedge_br_3, base);
	vec3 c_br4 = tone(wedge_br_4, base);
	vec3 c_tl1 = tone(wedge_tl_1, base);
	vec3 c_tl2 = tone(wedge_tl_2, base);
	vec3 c_tr1 = tone(wedge_tr_1, base);
	vec3 c_tr2 = tone(wedge_tr_2, base);
	vec3 c_bl1 = tone(wedge_bl_1, base);
	vec3 c_bl2 = tone(wedge_bl_2, base);
	vec3 c_le_col = tone(wedge_left, base);
	vec3 c_re_col = tone(wedge_right, base);

	apply_decade_color_harmony(act_preset_id, decade_color_flavor, base, pat_col, c_br1, c_br2, c_br3, c_br4);
	if (act_preset_id > 0 && decade_color_flavor > 0.001) {
		c_tl1 = c_br1;
		c_tl2 = c_br3;
		c_tr1 = c_br2;
		c_bl1 = c_br3;
		c_bl2 = c_br2;
	}

	vec3 line = mix(outline_color.rgb, outline_flash_color.rgb, flash_trigger);
	float ow = outline_width * (1.0 + bass * outline_swell + flip_motion * 0.4);
	vec2 sh_off = vec2(shadow_offset, shadow_offset) * (1.0 + bass * 0.6);

	vec2 ht_uv = rot2d(p_raw, 0.5) * halftone_scale;
	float ht_dots = (sin(ht_uv.x) * sin(ht_uv.y)) * halftone_intensity;

	vec3 col = base;

	// --- SELECTABLE BACKGROUND (0..23) + KALEIDOSCOPE ---
	vec2 p_bg = bg_ignore_flip ? p_raw : p;
	if (act_kal_on && (act_kal_tgt == 0 || act_kal_tgt == 2)) {
		p_bg = apply_kaleidoscope(p_bg, center, act_kal_seg, kaleidoscope_spin_speed, kaleidoscope_bass_twist, kaleidoscope_radial_pulse, kaleidoscope_fracture, bass, sub);
	}
	col = draw_drifting_background(col, pat_col, p_bg, center, TIME, aa, act_bg, act_par, v_audio_a, v_audio_b, bg_sc_mult, bg_ang_add, sub_var, c_br1, c_br2, c_br3, c_br4);

	// --- FOREGROUND STAGE ARCHITECTURE (0..23) ---
	if (act_fg == 0 || act_fg == 5) {
		// Classic 12-Element Asymmetric Mondrian Wedges (0) or Shattered/Torn Shards (5)
		vec2 c_br = ext;
		col = draw_wedge_classic(col, p, c_br, vec2(-1.0, -1.0), v_len_br.x * fg_sc_mult, v_rot_br.x, c_br1, line, aa, ow, -sh_off, shadow_opacity, ht_dots, act_fg, act_rough, act_round, v_audio_a, v_audio_b);
		col = draw_wedge_classic(col, p, c_br, vec2(-1.0, -1.0), v_len_br.y * fg_sc_mult, v_rot_br.y, c_br2, line, aa, ow, -sh_off, shadow_opacity, ht_dots, act_fg, act_rough, act_round, v_audio_a, v_audio_b);
		col = draw_wedge_classic(col, p, c_br, vec2(-1.0, -1.0), v_len_br.z * fg_sc_mult, v_rot_br.z, c_br3, line, aa, ow, -sh_off, shadow_opacity, ht_dots, act_fg, act_rough, act_round, v_audio_a, v_audio_b);
		col = draw_wedge_classic(col, p, c_br, vec2(-1.0, -1.0), v_len_br.w * fg_sc_mult, v_rot_br.w, c_br4, line, aa, ow, -sh_off, shadow_opacity, ht_dots, act_fg, act_rough, act_round, v_audio_a, v_audio_b);

		vec2 c_tl = vec2(0.0, 0.0);
		col = draw_wedge_classic(col, p, c_tl, vec2(1.0, 1.0), v_len_corners.x * fg_sc_mult, v_rot_corners.x, c_tl1, line, aa, ow, sh_off, shadow_opacity, ht_dots, act_fg, act_rough, act_round, v_audio_a, v_audio_b);
		col = draw_wedge_classic(col, p, c_tl, vec2(1.0, 1.0), v_len_corners.y * fg_sc_mult, v_rot_corners.y, c_tl2, line, aa, ow, sh_off, shadow_opacity, ht_dots, act_fg, act_rough, act_round, v_audio_a, v_audio_b);

		vec2 c_tr = vec2(ext.x, 0.0);
		col = draw_wedge_classic(col, p, c_tr, vec2(-1.0, 1.0), v_len_corners.z * fg_sc_mult, v_rot_corners.z, c_tr1, line, aa, ow, vec2(-sh_off.x, sh_off.y), shadow_opacity, ht_dots, act_fg, act_rough, act_round, v_audio_a, v_audio_b);
		col = draw_wedge_classic(col, p, c_tr, vec2(-1.0, 1.0), v_len_corners.w * fg_sc_mult, v_rot_corners.w, c_tr2, line, aa, ow, vec2(-sh_off.x, sh_off.y), shadow_opacity, ht_dots, act_fg, act_rough, act_round, v_audio_a, v_audio_b);

		vec2 c_bl = vec2(0.0, ext.y);
		col = draw_wedge_classic(col, p, c_bl, vec2(1.0, -1.0), v_len_bl_side.x * fg_sc_mult, v_rot_bl_side.x, c_bl1, line, aa, ow, vec2(sh_off.x, -sh_off.y), shadow_opacity, ht_dots, act_fg, act_rough, act_round, v_audio_a, v_audio_b);
		col = draw_wedge_classic(col, p, c_bl, vec2(1.0, -1.0), v_len_bl_side.y * fg_sc_mult, v_rot_bl_side.y, c_bl2, line, aa, ow, vec2(sh_off.x, -sh_off.y), shadow_opacity, ht_dots, act_fg, act_rough, act_round, v_audio_a, v_audio_b);

		vec2 c_le = vec2(0.0, ext.y * (edge_left_y + edge_slide_range * sin(t * 0.21 * edge_slide_speed)));
		col = draw_wedge_classic(col, p, c_le, vec2(1.0, 1.0), v_len_bl_side.z * fg_sc_mult, v_rot_bl_side.z, c_le_col, line, aa, ow, sh_off, shadow_opacity, ht_dots, act_fg, act_rough, act_round, v_audio_a, v_audio_b);
		vec2 c_re = vec2(ext.x, ext.y * (edge_right_y + edge_slide_range * sin(t * 0.17 * edge_slide_speed + 2.0)));
		col = draw_wedge_classic(col, p, c_re, vec2(-1.0, -1.0), v_len_bl_side.w * fg_sc_mult, v_rot_bl_side.w, c_re_col, line, aa, ow, -sh_off, shadow_opacity, ht_dots, act_fg, act_rough, act_round, v_audio_a, v_audio_b);
	} else {
		// Whole-stage harmonious architectural compositions (fg_style 1..23)
		col = draw_foreground_architecture(
			col, p, ext, center, aa, ow, sh_off, shadow_opacity, ht_dots,
			act_fg, size_scale * fg_sc_mult, act_rough, act_round, v_audio_a, v_audio_b,
			c_br1, c_br2, c_br3, c_br4, c_tl2, c_tr2, line
		);
	}

	// --- STAGE VIGNETTE & BEAT RIM GLOW ---
	if (stage_vignette > 0.001) {
		vec2 uv_c = UV - vec2(0.5);
		float vig = smoothstep(0.25, 0.78, length(uv_c));
		col = mix(col, outline_color.rgb, vig * stage_vignette * 0.75);
	}
	if (stage_beat_rim_glow > 0.001) {
		float edge_d = min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y));
		float rim = exp(-edge_d * 38.0) * (sub * 0.6 + bass * 0.5) * stage_beat_rim_glow;
		col = mix(col, outline_flash_color.rgb, clamp(rim, 0.0, 1.0));
	}

	if (abs(saturation - 1.0) > 0.001) {
		float luma = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(vec3(luma), col, saturation);
	}
	if (tint_amount > 0.001) {
		col = mix(col, col * tint_color.rgb, tint_amount);
	}
	col *= brightness;
	if (scanline_intensity > 0.001) {
		float sl = 0.5 + 0.5 * sin(UV.y * scanline_count * TAU_VAL);
		col *= (1.0 - sl * scanline_intensity * (1.0 + bass * 0.4));
	}
	if (posterize_levels >= 2.0) {
		col = floor(col * posterize_levels + 0.5) / posterize_levels;
	}
	if (grain > 0.0001) {
		col += (hash21(FRAGCOORD.xy) - 0.5) * grain;
	}

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
