# targets pipeline: public transport frequency per LSOA, 2004-2026.
#
# Main outputs: data/trips_per_lsoa21_22_by_mode_<year>.Rds, consumed by the
# PlaceBasedCarbonCalculator build pipeline (../build, `pt_frequency` target).
# Also two standing audits of that series: non-bus modes and archive coverage.
#
# The source comparison and conversion-quality work (TNDS vs BODS, checks
# against operators' timetables and bustimes.org, filter audits, the combined
# feed) moved to the sibling repo ../PublicTransportDataQuality on 2026-11-30.
# It sources R/config.R, convert.R, frequency.R and zones.R from here, so a
# change to those files also invalidates targets there.
#
# Every source is converted from RAW timetable data with the current
# (audited/fixed) UK2GTFS: NPTDR ATCO-CIF, Bus Archive and TNDS TransXChange
# (incl. the NCSD coach archive), ATOC / Rail Data Portal CIF. The 2024/2025
# bus figures sum this pipeline's own TNDS conversion with the DfT-produced
# BODS GTFS, which is used as supplied — it is an independently converted
# source in its own right.
#
# Between conversion and counting every feed passes through
# UK2GTFS::gtfs_deduplicate(), which removes journeys the feed describes more
# than once. It is applied in read_feed(), so it covers the feeds this
# pipeline converts and the BODS GTFS it does not, without a target of its
# own.
#
# Run with run.R or targets::tar_make(). The conversions take days of
# compute in total; targets caches every step and the multi-file
# conversions also cache per file (gtfs/cache/), so interrupted runs resume.

library(targets)

tar_option_set(
  packages = c("UK2GTFS", "sf", "dplyr", "tidyr", "lubridate", "purrr",
               "data.table", "igraph"),
  format = "rds",
  memory = "transient",
  garbage_collection = TRUE
)

for (f in list.files("R", full.names = TRUE)) source(f)

list(
  # Zone polygons: LSOA21 (E&W) / DZ22 (Scotland).
  #
  # The published trips-per-zone outputs use the widened zones - the measure
  # is the service a resident can reach, so a stop just outside a small urban
  # LSOA has to count. (The plain boundaries, ensure_plain_zones(), are used
  # by the source comparison in ../PublicTransportDataQuality.) See R/zones.R.
  tar_target(zones_file, ensure_zones(load_cfg()), format = "file"),

  # Shared conversion inputs. cue never: a fresh NaPTAN/bank-holiday download
  # must not invalidate (and so force reconversion of) every timetable; use
  # tar_invalidate(c(txc_cal, naptan)) to refresh them deliberately.
  tar_target(txc_cal, txc_calendar(), cue = tar_cue(mode = "never")),
  tar_target(naptan, UK2GTFS::get_naptan(), cue = tar_cue(mode = "never")),

  # --- Conversions from raw data ---

  # NPTDR ATCO-CIF October archives (bus, coach, ferry, some rail/metro)
  tar_target(nptdr_2004, convert_nptdr_year(2004, naptan), format = "file"),
  tar_target(nptdr_2005, convert_nptdr_year(2005, naptan), format = "file"),
  tar_target(nptdr_2006, convert_nptdr_year(2006, naptan), format = "file"),
  tar_target(nptdr_2007, convert_nptdr_year(2007, naptan, cfg = cfg_cores(30)), format = "file"),
  tar_target(nptdr_2008, convert_nptdr_year(2008, naptan, cfg = cfg_cores(30)), format = "file"),
  tar_target(nptdr_2009, convert_nptdr_year(2009, naptan, cfg = cfg_cores(30)), format = "file"),
  tar_target(nptdr_2010, convert_nptdr_year(2010, naptan, cfg = cfg_cores(30)), format = "file"),
  tar_target(nptdr_2011, convert_nptdr_year(2011, naptan, cfg = cfg_cores(30)), format = "file"),

  # Bus Archive weekly TransXChange snapshots, Monday-week trimmed + merged
  tar_target(busarchive_2014, convert_bus_archive_year(2014, txc_cal, naptan, cfg = cfg_cores(30)), format = "file"),
  tar_target(busarchive_2015, convert_bus_archive_year(2015, txc_cal, naptan, cfg = cfg_cores(30)), format = "file"),
  tar_target(busarchive_2016, convert_bus_archive_year(2016, txc_cal, naptan, cfg = cfg_cores(30)), format = "file"),
  tar_target(busarchive_2017, convert_bus_archive_year(2017, txc_cal, naptan, cfg = cfg_cores(30)), format = "file"),

  # TNDS TransXChange snapshots (11 regions + NCSD coach where present)
  tar_target(tnds_20180515, convert_tnds_snapshot("20180515", txc_cal, naptan, cfg = cfg_cores(30)), format = "file"),
  tar_target(tnds_20191008, convert_tnds_snapshot("20191008", txc_cal, naptan, cfg = cfg_cores(30)), format = "file"),
  tar_target(tnds_20200701, convert_tnds_snapshot("20200701", txc_cal, naptan, cfg = cfg_cores(30)), format = "file"),
  tar_target(tnds_20211012, convert_tnds_snapshot("20211012", txc_cal, naptan, cfg = cfg_cores(30)), format = "file"),
  # cfg_cores(30) on the three still to convert: the command of a target that
  # is already built (20241004, and 20260726 below) must not change, or it
  # would be converted again for no gain.
  tar_target(tnds_20221102, convert_tnds_snapshot("20221102", txc_cal, naptan, cfg = cfg_cores(30)), format = "file"),
  tar_target(tnds_20231101, convert_tnds_snapshot("20231101", txc_cal, naptan, cfg = cfg_cores(30)), format = "file"),
  tar_target(tnds_20241004, convert_tnds_snapshot("20241004", txc_cal, naptan, cfg = cfg_cores(30)), format = "file"),
  tar_target(tnds_20251003, convert_tnds_snapshot("20251003", txc_cal, naptan, cfg = cfg_cores(30)), format = "file"),
  # October 2026: the snapshot the 2026 figures are counted from, and the
  # comparison's 2026 TNDS column. July 2026 is converted further down and
  # kept for validation against published timetables.
  tar_target(tnds_20261002, convert_tnds_snapshot("20261002", txc_cal, naptan, cfg = cfg_cores(30)), format = "file"),

  # Coach from 2024: the BODS Coach dataset, because TNDS stops carrying the
  # national coach network (see convert_bods_coach()). Small archives, so the
  # default worker count is plenty.
  tar_target(bods_coach_2024, convert_bods_coach("20241007", txc_cal, naptan, cfg = cfg_cores(30)), format = "file"),
  tar_target(bods_coach_2025, convert_bods_coach("20251006", txc_cal, naptan, cfg = cfg_cores(30)), format = "file"),
  tar_target(bods_coach_2026, convert_bods_coach("20261003", txc_cal, naptan, cfg = cfg_cores(30)), format = "file"),

  # Rail: ATOC CIF (2018-2024), then the National Rail Data Portal (2025)
  tar_target(rail_2018, convert_atoc_date("2018-10-16"), format = "file"),
  tar_target(rail_2019, convert_atoc_date("2019-08-31"), format = "file"),
  tar_target(rail_2020, convert_atoc_date("2020-11-26"), format = "file"),
  tar_target(rail_2021, convert_atoc_date("2021-10-09"), format = "file"),
  tar_target(rail_2022, convert_atoc_date("2022-11-02"), format = "file"),
  tar_target(rail_2023, convert_atoc_date("2023-11-01"), format = "file"),
  tar_target(rail_2024, convert_atoc_date("2024-10-05"), format = "file"),
  tar_target(rail_rdp_2025, convert_rail_rdp("20251006"), format = "file"),
  tar_target(rail_rdp_2026, convert_rail_rdp("20261004"), format = "file"),

  # --- Per-year frequency statistics (the files ../build consumes) ---

  tar_target(trips_2004, run_year(2004, zones_file, nptdr_2004), format = "file"),
  tar_target(trips_2005, run_year(2005, zones_file, nptdr_2005), format = "file"),
  tar_target(trips_2006, run_year(2006, zones_file, nptdr_2006), format = "file"),
  tar_target(trips_2007, run_year(2007, zones_file, nptdr_2007, cfg = cfg_cores(30)), format = "file"),
  tar_target(trips_2008, run_year(2008, zones_file, nptdr_2008, cfg = cfg_cores(30)), format = "file"),
  tar_target(trips_2009, run_year(2009, zones_file, nptdr_2009, cfg = cfg_cores(30)), format = "file"),
  tar_target(trips_2010, run_year(2010, zones_file, nptdr_2010, cfg = cfg_cores(30)), format = "file"),
  tar_target(trips_2011, run_year(2011, zones_file, nptdr_2011, cfg = cfg_cores(30)), format = "file"),
  tar_target(trips_2014, run_year(2014, zones_file, busarchive_2014, cfg = cfg_cores(30)), format = "file"),
  tar_target(trips_2015, run_year(2015, zones_file, busarchive_2015, cfg = cfg_cores(30)), format = "file"),
  tar_target(trips_2016, run_year(2016, zones_file, busarchive_2016, cfg = cfg_cores(30)), format = "file"),
  tar_target(trips_2017, run_year(2017, zones_file, busarchive_2017, cfg = cfg_cores(30)), format = "file"),
  tar_target(trips_2018, run_year(2018, zones_file, tnds_20180515, rail_2018, cfg = cfg_cores(30)), format = "file"),
  tar_target(trips_2019, run_year(2019, zones_file, tnds_20191008, rail_2019, cfg = cfg_cores(30)), format = "file"),
  tar_target(trips_2020, run_year(2020, zones_file, tnds_20200701, rail_2020, cfg = cfg_cores(30)), format = "file"),
  tar_target(trips_2021, run_year(2021, zones_file, tnds_20211012, rail_2021, cfg = cfg_cores(30)), format = "file"),
  # 2022-2025 are being recounted on the reconverted feeds, so they take the
  # wider worker count too; 2004-2021 keep theirs, being already built.
  tar_target(trips_2022, run_year(2022, zones_file, tnds_20221102, rail_2022, cfg = cfg_cores(30)), format = "file"),
  tar_target(trips_2023, run_year(2023, zones_file, tnds_20231101, rail_2023, cfg = cfg_cores(30)), format = "file"),
  tar_target(trips_2024, run_year(2024, zones_file, tnds_20241004, bods_coach_2024, rail_2024, cfg = cfg_cores(30)), format = "file"),
  tar_target(trips_2025, run_year(2025, zones_file, tnds_20251003, bods_coach_2025, rail_rdp_2025, cfg = cfg_cores(30)), format = "file"),
  # 2026, from the October snapshots. The first year in the series whose TNDS
  # side comes from the TransXChange 2.5 edition from the start; 2022-2025
  # were moved onto it retrospectively (see tnds_edition()).
  tar_target(trips_2026, run_year(2026, zones_file, tnds_20261002, bods_coach_2026, rail_rdp_2026, cfg = cfg_cores(30)), format = "file"),

  # Everything that is not a bus.
  #
  # Every source-comparison stage filters to route_type == 3, and three
  # defects lived in the other 3% because of it - duplicate published copies of
  # Underground lines, gtfs_merge() misnumbering file_id, and the NAPTAN join
  # running after the mode rules so that thirteen of eighteen rules silently
  # matched nothing. Two of the three were invisible to a bus-only check by
  # construction. See reports/non_bus_modes.md.
  #
  # It takes every feed as a dependency rather than naming one, so that a
  # reconversion of any year re-runs the audit. That is the point: the mode
  # inconsistency it catches is introduced by converter changes, which is
  # exactly when nothing else would rebuild.
  tar_target(non_bus, non_bus_analysis(c(
    nptdr_2004, nptdr_2005, nptdr_2006, nptdr_2007, nptdr_2008, nptdr_2009,
    nptdr_2010, nptdr_2011,
    busarchive_2014, busarchive_2015, busarchive_2016, busarchive_2017,
    tnds_20180515, tnds_20191008, tnds_20200701, tnds_20211012,
    tnds_20221102, tnds_20231101, tnds_20241004, tnds_20251003,
    tnds_20261002,
    bods_coach_2024, bods_coach_2025, bods_coach_2026,
    rail_2018, rail_2019, rail_2020, rail_2021, rail_2022, rail_2023,
    rail_2024, rail_rdp_2025, rail_rdp_2026)), format = "file"),
  tar_target(non_bus_report, render_non_bus_report(non_bus), format = "file"),

  # Where and when the archives actually have data.
  #
  # The series spans four sources over twenty-two years and none of them
  # covers the whole country in every year - 2004 is missing 34 ATCO
  # administrative areas outright, most of western Scotland and the North
  # East among them, which is why that year shows no coach and almost no
  # metro. The manual's coverage figure recorded this as a hand-assessed
  # region-by-year grid; this measures it per administrative area from the
  # converted feeds, so it cannot drift away from the data, and it extends
  # past the 2023 the manual stops at.
  #
  # Bus-side feeds only: the rail CIF feeds are keyed on TIPLOC rather than
  # ATCO, so the stop id carries no administrative area to count by. Every
  # one of them is a dependency so that reconverting any year re-measures it.
  tar_target(coverage, coverage_analysis(c(
    nptdr_2004, nptdr_2005, nptdr_2006, nptdr_2007, nptdr_2008, nptdr_2009,
    nptdr_2010, nptdr_2011,
    busarchive_2014, busarchive_2015, busarchive_2016, busarchive_2017,
    tnds_20180515, tnds_20191008, tnds_20200701, tnds_20211012,
    tnds_20221102, tnds_20231101, tnds_20241004, tnds_20251003,
    tnds_20261002,
    bods_coach_2024, bods_coach_2025, bods_coach_2026)), format = "file"),
  tar_target(coverage_report, render_coverage_report(coverage),
             format = "file")
)
