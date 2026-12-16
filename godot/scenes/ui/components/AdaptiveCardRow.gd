@tool
class_name AdaptiveCardRow
extends Node

## The card scale rule Musicabanda and MusicQuiz share (docs/REFACTOR_PLAN.md, Phase 5).
##
## A row of option cards takes the LARGEST scale step that still fits the area it lives in.
## Stepping, instead of scaling continuously, keeps the cards from changing size on every
## pixel of a window resize. The scene measures what fits (it knows its own layout) and asks
## this node for the step; the limits are exports, so each mode tunes them in the inspector.

## Smallest scale a card is ever shown at.
@export_range(0.1, 3.0, 0.01) var min_scale: float = 0.5
## Largest scale a card is ever shown at.
@export_range(0.1, 3.0, 0.01) var max_scale: float = 1.05
## Scales are multiples of this step.
@export_range(0.01, 1.0, 0.01) var step: float = 0.05
## Space left free around the cards, in pixels.
@export_range(0.0, 128.0, 1.0) var padding: float = 16.0


## The part of `area` the cards may use.
func available(area: Vector2) -> Vector2:
	return area - Vector2.ONE * padding


## `raw_fit` rounded DOWN to a multiple of `step` (never up: a rounded-up card would overflow).
func snap_down(raw_fit: float) -> float:
	var snapped_fit: float = snappedf(raw_fit, step)
	if snapped_fit > raw_fit:
		snapped_fit -= step
	return snapped_fit


## The scale for a row that would fit exactly at `raw_fit`.
func fit(raw_fit: float) -> float:
	return clampf(snap_down(raw_fit), min_scale, max_scale)
