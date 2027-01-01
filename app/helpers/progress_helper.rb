module ProgressHelper
  # Only the buckets that need attention are marked, as elsewhere in the
  # house style: words that keep relapsing, and words that never graduate.
  TRAJECTORY_TILES = {
    Mastery::Trajectory::STABLE => {
      label: "Stable", description: "holding well", attention: false
    },
    Mastery::Trajectory::RECOVERING => {
      label: "Recovering", description: "one lapse, not yet regraduated", attention: false
    },
    Mastery::Trajectory::CHRONIC => {
      label: "Chronic", description: "graduated, relapsed twice or more", attention: true
    },
    Mastery::Trajectory::STALLED => {
      label: "Stalled", description: "never graduated, ease flat", attention: true
    }
  }.freeze

  TRAJECTORY_SORT_COLUMNS = {
    "word"        => "Word",
    "meaning"     => "Meaning",
    "ease"        => "Ease",
    "graduations" => "Graduations",
    "since"       => "Since",
    "next_due"    => "Next due"
  }.freeze

  def trajectory_tile_config(key)
    TRAJECTORY_TILES.fetch(key)
  end

  # Toggles asc/desc on a repeat click of the same column; any other column
  # always starts from asc.
  def trajectory_sort_link(column, label)
    active = @sort == column
    next_direction = active && @direction != "desc" ? "desc" : "asc"
    arrow = active ? (@direction == "desc" ? " ▼" : " ▲") : ""

    link_to "#{label}#{arrow}", trajectory_page_path(sort: column, direction: next_direction, page: 1)
  end

  # For the column header: tells assistive technology how the table is sorted.
  def trajectory_aria_sort(column)
    return "none" unless @sort == column

    @direction == "desc" ? "descending" : "ascending"
  end

  def trajectory_page_path(page:, sort: @sort, direction: @direction)
    learn_progress_trajectory_path(bucket: @bucket, sort: sort, direction: direction, per_page: @result.per_page, page: page)
  end
end
