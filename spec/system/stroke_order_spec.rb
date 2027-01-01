require "rails_helper"

RSpec.describe "Stroke order diagram", type: :system do
  let(:user) { create(:user) }
  let(:entry) { create(:dictionary_entry, text: "支") }

  before do
    create(:stroke_order_datum, dictionary_entry: entry)
    create(:user_learning, user: user, dictionary_entry: entry, state: "learning",
           next_due: 1.day.ago, last_interval: 3)
    sign_in_via_browser(user)
  end

  # hanzi-writer clips each animated stroke with
  # clip-path: url("<page URL>#mask-n"), taking the URL when it draws. Turbo
  # renders a redirected page before it updates the address bar, so a writer
  # drawn then points its masks at the pre-redirect URL. The browser can't
  # find them there and draws the strokes unclipped, as thick blobs.
  it "points its stroke masks at the current page after a Turbo redirect" do
    visit root_path
    # /review redirects to /review/card once a session starts.
    click_link "Review", match: :first

    expect(page).to have_current_path(review_card_path)
    expect(page).to have_css("[data-hanzi-writer-target='canvas'] path[clip-path]", visible: :all)

    clip_refs = page.evaluate_script(<<~JS)
      Array.from(document.querySelectorAll("[data-hanzi-writer-target='canvas'] [clip-path]"))
        .map((el) => el.getAttribute("clip-path"))
    JS
    page_url = page.evaluate_script("location.href.replace(/#.*$/, '')")

    expect(clip_refs).to all(start_with("url(\"#{page_url}#"))
  end
end
