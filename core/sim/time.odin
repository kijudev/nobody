package sim

import "core:math"

// Julian Date of the J2000.0 epoch: 2000-01-01 12:00 TDB.
J2000 :: 2451545.0

Date :: struct {
	year:   int,
	month:  int,
	day:    int,
	hour:   int,
	minute: int,
}

// Current Julian Date (TDB) of the simulation. Computed on demand from the
// epoch and the elapsed seconds, rather than accumulated, to keep precision.
julian_date :: proc(sim: ^Simulation) -> f64 {
	return sim.epoch + sim.time / DAY
}

// Converts a Julian Date to a Gregorian calendar date, following Meeus,
// "Astronomical Algorithms", chapter 7. Valid for dates after 1582-10-15.
calendar_date :: proc(jd: f64) -> Date {
	z := math.floor(jd + 0.5)
	f := jd + 0.5 - z

	alpha := math.floor((z - 1867216.25) / 36524.25)
	a := z + 1 + alpha - math.floor(alpha / 4)

	b := a + 1524
	c := math.floor((b - 122.1) / 365.25)
	d := math.floor(365.25 * c)
	e := math.floor((b - d) / 30.6001)

	day := int(b - d - math.floor(30.6001 * e))
	month := int(e < 14 ? e - 1 : e - 13)
	year := int(month > 2 ? c - 4716 : c - 4715)

	minutes := int(f * 24 * 60)

	return {year, month, day, minutes / 60, minutes % 60}
}
