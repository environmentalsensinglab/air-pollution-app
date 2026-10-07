"""Polling boxes: spatial membership and the claim/skip logic's inputs."""

import uuid
from types import SimpleNamespace

from app.repositories.sensor import box_ids_containing


def _box(name, south, north, west, east):
    return SimpleNamespace(id=uuid.uuid5(uuid.NAMESPACE_DNS, name), south=south, north=north, west=west, east=east)


MODIIN = _box("modiin", 31.866, 31.935, 34.970, 35.056)
EAST = _box("east", 31.866, 31.935, 35.013, 35.12)


def test_sensor_in_one_box_overlap_and_outside():
    assert box_ids_containing(31.90, 34.99, [MODIIN, EAST]) == [str(MODIIN.id)]
    assert box_ids_containing(31.90, 35.03, [MODIIN, EAST]) == [str(MODIIN.id), str(EAST.id)]
    assert box_ids_containing(31.90, 35.10, [MODIIN, EAST]) == [str(EAST.id)]
    assert box_ids_containing(32.50, 35.00, [MODIIN, EAST]) == []


def test_box_edges_are_inside():
    assert box_ids_containing(31.866, 34.970, [MODIIN]) == [str(MODIIN.id)]
    assert box_ids_containing(31.935, 35.056, [MODIIN]) == [str(MODIIN.id)]


def test_no_boxes_means_no_sensors_shown():
    assert box_ids_containing(31.90, 35.00, []) == []
