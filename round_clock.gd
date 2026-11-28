extends RefCounted

const MIN_SPEED := 0.03125
const NO_EFFECT_SPEED := 0.25
const SLOW_SLOPE := 1.0 - MIN_SPEED
const ROUND_EASE_WINDOW := 1.2
const ROUND_END_SPEED := 0.7

static func clock_speed(seconds: float) -> float:
	return MIN_SPEED + SLOW_SLOPE * clampf(seconds,0,1)

# Integrate the changing clock rate so the slowdown is identical at every frame rate.
static func slow_wall_time(start: float, finish: float) -> float:
	return log(clock_speed(start)/clock_speed(finish))/SLOW_SLOPE

# Measure the window in normal playback seconds so late-stage rounds get the same easing.
static func round_clock_step(delta: float, deal_in: float, speed: float) -> float:
	var left := deal_in/speed
	var regular := minf(delta,maxf(0.0,left-ROUND_EASE_WINDOW))
	if regular==delta: return delta*speed
	var slope := (1.0-ROUND_END_SPEED)/ROUND_EASE_WINDOW
	var rate := ROUND_END_SPEED+slope*(left-regular)
	var eased := rate*(1.0-exp(-slope*(delta-regular)))/slope
	return minf(deal_in,(regular+eased)*speed)

# Convert the available clock budget into elapsed game seconds near exhaustion.
static func remaining_clock_step(clock_budget: float, remaining: float, drain: float, no_effective_card: bool) -> float:
	var normal_part := maxf(remaining-1.0,0.0)
	var regular := minf(clock_budget,normal_part)
	var slow_start := minf(remaining,1.0)
	var floor_speed := NO_EFFECT_SPEED if no_effective_card else MIN_SPEED
	var cutoff := (floor_speed-MIN_SPEED)/SLOW_SLOPE
	var blend_end := minf(slow_start,cutoff)
	var blend_time := slow_wall_time(slow_start,blend_end)
	var wall := maxf(clock_budget-regular,0)
	var slow_end := blend_end
	if wall < blend_time:
		slow_end = (clock_speed(slow_start)*exp(-SLOW_SLOPE*wall)-MIN_SPEED)/SLOW_SLOPE
	else:
		slow_end = maxf(0,blend_end-(wall-blend_time)*floor_speed)
	return minf(remaining,regular+maxf(0,slow_start-slow_end))/drain
