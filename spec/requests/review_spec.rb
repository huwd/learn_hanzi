require 'rails_helper'

RSpec.describe "Review", type: :request do
  let(:user) { create(:user) }
  let!(:user_learning) do
    create(:user_learning, user: user, state: "learning",
           next_due: 1.day.ago, last_interval: 3)
  end

  # -------------------------------------------------------------------------
  # GET /review — start session
  # -------------------------------------------------------------------------
  describe "GET /review" do
    context "when unauthenticated" do
      it "redirects to login" do
        get review_path
        expect(response).to redirect_to("/sign_in")
      end
    end

    context "when authenticated" do
      before { sign_in user }

      context "when cards are due" do
        it "redirects to the card path" do
          get review_path
          expect(response).to redirect_to(review_card_path)
        end

        it "creates a LearningSession record" do
          expect { get review_path }.to change(LearningSession, :count).by(1)
        end

        it "creates LearningSessionCard records for each queued card" do
          expect { get review_path }.to change(LearningSessionCard, :count).by(1)
        end

        it "stores the learning session id in the cookie session" do
          get review_path
          expect(session[:learning_session_id]).to eq(LearningSession.last.id)
        end

        it "creates the session in in_progress state" do
          get review_path
          expect(LearningSession.last.state).to eq("in_progress")
        end
      end

      context "when there are more overdue cards than the user's session_size" do
        before do
          user.update!(session_size: 10)
          create_list(:user_learning, 15, user: user, state: "learning",
                      next_due: 1.day.ago, last_interval: 1)
        end

        it "caps the queue at session_size" do
          get review_path
          expect(LearningSession.last.card_count).to eq(10)
        end
      end

      context "when session_size exceeds what the advisor would cap" do
        before do
          user_learning.update!(next_due: 7.days.from_now)
          user.update!(session_size: 25)
          create_list(:user_learning, 20, user: user, state: "learning",
                      next_due: 1.day.ago, last_interval: 1)
        end

        it "queues up to session_size rather than the advisor's lower recommendation" do
          get review_path
          expect(LearningSession.last.card_count).to eq(20)
        end
      end

      context "when the user has new cards" do
        before do
          user.update!(new_cards_per_session: 3)
          create_list(:user_learning, 3, user: user, state: "new")
        end

        it "includes new cards in the session" do
          get review_path
          ls = LearningSession.last
          new_count = ls.learning_session_cards.joins(:user_learning)
                        .where(user_learnings: { state: "new" }).count
          expect(new_count).to be >= 1
        end
      end

      context "when overdue backlog suppresses new cards" do
        before do
          user.update!(session_size: 10, new_cards_per_session: 3)
          create_list(:user_learning, 10, user: user, state: "learning",
                      next_due: 1.day.ago, last_interval: 1)
          create_list(:user_learning, 3, user: user, state: "new")
        end

        it "includes no new cards when overdue fills the session" do
          get review_path
          ls = LearningSession.last
          new_count = ls.learning_session_cards.joins(:user_learning)
                        .where(user_learnings: { state: "new" }).count
          expect(new_count).to eq(0)
        end
      end

      context "when there is already an in_progress session" do
        let!(:existing_session) do
          ls = create(:learning_session, user: user, state: "in_progress",
                      started_at: 10.minutes.ago, card_count: 3)
          create(:learning_session_card, learning_session: ls,
                 user_learning: user_learning, position: 0)
          ls
        end

        it "abandons the existing session" do
          get review_path
          expect(existing_session.reload.state).to eq("abandoned")
        end

        it "creates a new LearningSession" do
          expect { get review_path }.to change(LearningSession, :count).by(1)
        end

        it "redirects to the card path" do
          get review_path
          expect(response).to redirect_to(review_card_path)
        end

        context "with multiple stale in_progress sessions" do
          let!(:older_session) do
            create(:learning_session, user: user, state: "in_progress",
                   started_at: 1.hour.ago, card_count: 2)
          end

          it "abandons all in_progress sessions" do
            get review_path
            expect(existing_session.reload.state).to eq("abandoned")
            expect(older_session.reload.state).to eq("abandoned")
          end
        end
      end

      context "with a tag_id param" do
        let(:tag)   { create(:tag, name: "HSK 4") }
        let(:other) { create(:tag, name: "HSK 2") }

        let!(:in_tag_learning) do
          entry = create(:dictionary_entry).tap { |e| e.tags << tag }
          create(:user_learning, user: user, dictionary_entry: entry,
                 state: "learning", next_due: 1.day.ago, last_interval: 1)
        end

        before { user_learning.dictionary_entry.tags << other }

        it "only queues cards within that tag" do
          get review_path, params: { tag_id: tag.id }
          ls = LearningSession.last
          expect(ls.learning_session_cards.map(&:user_learning_id)).to eq([ in_tag_learning.id ])
        end

        it "excludes cards outside that tag" do
          get review_path, params: { tag_id: tag.id }
          ls = LearningSession.last
          expect(ls.learning_session_cards.map(&:user_learning_id)).not_to include(user_learning.id)
        end

        it "redirects to the card path" do
          get review_path, params: { tag_id: tag.id }
          expect(response).to redirect_to(review_card_path)
        end

        context "when the tag has entries the user has never touched" do
          let!(:unlearned_entry) { create(:dictionary_entry).tap { |e| e.tags << tag } }

          it "creates UserLearning records for the unlearned entries" do
            expect { get review_path, params: { tag_id: tag.id } }
              .to change { user.user_learnings.where(dictionary_entry: unlearned_entry).count }.by(1)
          end

          it "queues the newly created card in the session" do
            get review_path, params: { tag_id: tag.id }
            ls = LearningSession.last
            new_ul = user.user_learnings.find_by(dictionary_entry: unlearned_entry)
            expect(ls.learning_session_cards.map(&:user_learning_id)).to include(new_ul.id)
          end
        end
      end

      context "when no cards are due" do
        before { user_learning.update!(next_due: 7.days.from_now) }

        it "returns 200" do
          get review_path
          expect(response).to have_http_status(:ok)
        end

        it "renders the empty state" do
          get review_path
          expect(response.body).to include("No cards due")
        end

        it "does not create a LearningSession" do
          expect { get review_path }.not_to change(LearningSession, :count)
        end
      end
    end
  end

  # -------------------------------------------------------------------------
  # GET /review/card — show current card
  # -------------------------------------------------------------------------
  describe "GET /review/card" do
    context "when unauthenticated" do
      it "redirects to login" do
        get review_card_path
        expect(response).to redirect_to("/sign_in")
      end
    end

    context "when authenticated with no active session" do
      before { sign_in user }

      it "redirects to review start" do
        get review_card_path
        expect(response).to redirect_to(review_path)
      end
    end

    context "when authenticated with an active session" do
      before do
        sign_in user
        get review_path
      end

      it "returns 200" do
        get review_card_path
        expect(response).to have_http_status(:ok)
      end

      it "wraps card content in a turbo-frame" do
        get review_card_path
        expect(response.body).to match(/<turbo-frame[^>]*id="card"/)
      end

      it "rating buttons target _top to escape the card frame on submit" do
        get review_card_path
        expect(response.body).to include('data-turbo-frame="_top"').at_least(4).times
      end

      it "shows position and total" do
        get review_card_path
        expect(response.body).to include("Card 1 of 1")
      end

      it "renders a responsive adaptive card" do
        get review_card_path
        expect(response.body).to include('data-card-layout="fixed"')
        expect(response.body).to include('data-card-text-scaling="adaptive"')
        expect(response.body).to include("card-flip")
        expect(response.body).to include("adaptive-card-text")
        expect(response.body).to include("w-full max-w-xl")
        expect(response.body).to include("min-h-[28rem] md:h-[30rem]")
      end

      it "shows a supplemental meanings toggle when multiple meanings exist" do
        create(:meaning, dictionary_entry: user_learning.dictionary_entry, text: "secondary meaning")

        get review_card_path

        expect(response.body).to include("Show more meanings")
      end

      it "shows alternate reading pinyin alongside heteronym meanings" do
        user_learning.dictionary_entry.meanings.destroy_all
        cedict_source = create(:source,
                               name: "CC-CEDICT",
                               url: "https://www.mdbg.net/chinese/export/cedict/cedict_1_0_ts_utf-8_mdbg.zip")
        create(:meaning, dictionary_entry: user_learning.dictionary_entry,
                         source: cedict_source,
                         text: "fake", pinyin: "jiǎ")
        create(:meaning, dictionary_entry: user_learning.dictionary_entry,
                         source: cedict_source,
                         text: "holiday", pinyin: "jià")

        get review_card_path

        expect(response.body).to include("fake")
        expect(response.body).to include("jià")
        expect(response.body).to include("holiday")
      end

      it "uses learner-friendly CC-CEDICT meaning and pinyin as primary" do
        user_learning.dictionary_entry.meanings.destroy_all
        cedict_source = create(:source,
                               name: "CC-CEDICT",
                               url: "https://www.mdbg.net/chinese/export/cedict/cedict_1_0_ts_utf-8_mdbg.zip")
        create(:meaning, dictionary_entry: user_learning.dictionary_entry,
                         source: cedict_source,
                         text: "surname Wang", pinyin: "Wáng")
        create(:meaning, dictionary_entry: user_learning.dictionary_entry,
                         source: cedict_source,
                         text: "king", pinyin: "wáng")

        get review_card_path

        expect(response.body).to include("king")
        expect(response.body).to include("wáng")
      end

      it "shows the related anchors panel with match labels" do
        user_learning.dictionary_entry.update!(text: "学习")

        full_entry = create(:dictionary_entry, text: "学习者")
        per_entry = create(:dictionary_entry, text: "学校")

        create(:user_learning, user: user, dictionary_entry: full_entry, state: "mastered")
        create(:user_learning, user: user, dictionary_entry: per_entry, state: "mastered")

        get review_card_path

        text = Nokogiri::HTML(response.body).text.squish
        expect(text).to include("Words you know")
        expect(text).to include("Containing 学习")
        expect(text).to include("Sharing 学")
      end

      it "groups related anchors by shared character" do
        user_learning.dictionary_entry.update!(text: "学习")

        create(:user_learning, user: user, dictionary_entry: create(:dictionary_entry, text: "学校"), state: "mastered")
        create(:user_learning, user: user, dictionary_entry: create(:dictionary_entry, text: "练习"), state: "mastered")

        get review_card_path

        text = Nokogiri::HTML(response.body).text.squish
        expect(text).to include("Sharing 学")
        expect(text).to include("Sharing 习")
        expect(response.body).to include("学校")
        expect(response.body).to include("练习")
      end

      it "shows a full-token group separately from shared-character groups" do
        user_learning.dictionary_entry.update!(text: "学习")

        create(:user_learning, user: user, dictionary_entry: create(:dictionary_entry, text: "学习者"), state: "mastered")
        create(:user_learning, user: user, dictionary_entry: create(:dictionary_entry, text: "学校"), state: "mastered")

        get review_card_path

        text = Nokogiri::HTML(response.body).text.squish
        expect(text).to include("Containing 学习")
        expect(text).to include("Sharing 学")
      end

      it "shows each related entry once even when matching both strategies" do
        user_learning.dictionary_entry.update!(text: "学习")
        overlap_entry = create(:dictionary_entry, text: "学习班")
        create(:user_learning, user: user, dictionary_entry: overlap_entry, state: "mastered")

        get review_card_path

        expect(response.body.scan("学习班").size).to eq(1)
      end

      it "shows per-character matches under each shared character" do
        user_learning.dictionary_entry.update!(text: "学习")
        overlap_entry = create(:dictionary_entry, text: "习学")
        create(:user_learning, user: user, dictionary_entry: overlap_entry, state: "mastered")

        get review_card_path

        expect(response.body.scan("习学").size).to eq(2)
        expect(Nokogiri::HTML(response.body).text.squish).to include("also shares 习")
      end

      it "shows radical breakdown details" do
        radical_yan = create(:radical, character: "讠", meaning: "speech", stroke_count: 2)
        create(:dictionary_entry_radical, dictionary_entry: user_learning.dictionary_entry, radical: radical_yan, position: 1)

        get review_card_path

        expect(response.body).to include("Character components")
        expect(response.body).to include("讠")
        expect(response.body).to include("speech")
      end

      it "shows stroke order details" do
        create(:stroke_order_datum, dictionary_entry: user_learning.dictionary_entry, strokes: [ "M 0 0" ], medians: [ [ [ 0, 0 ], [ 1, 1 ] ] ])

        get review_card_path

        expect(response.body).to include("Stroke order")
        expect(response.body).to include('data-controller="hanzi-writer"')
      end

      it "shows a play button when pronunciation audio is available" do
        create(:audio_pronunciation, dictionary_entry: user_learning.dictionary_entry)

        get review_card_path

        expect(response.body).to include("Play audio for #{user_learning.dictionary_entry.text}")
      end

      it "omits the play button when pronunciation audio is unavailable" do
        get review_card_path

        expect(response.body).not_to include("Play audio for #{user_learning.dictionary_entry.text}")
      end

      it "adds performance timings to the request payload" do
        payload = nil
        callback = lambda do |_name, _start, _finish, _id, data|
          payload = data if data[:controller] == "ReviewController" && data[:action] == "show"
        end

        ActiveSupport::Notifications.subscribed(callback, "process_action.action_controller") do
          get review_card_path
        end

        expect(payload).to include(
          :perf_review_show_total_ms,
          :perf_review_show_session_lookup_ms,
          :perf_review_show_session_card_lookup_ms,
          :perf_review_show_user_learning_lookup_ms,
          :perf_review_show_related_anchors_ms,
          :perf_review_show_radical_breakdown_ms,
          :perf_review_show_stroke_order_diagrams_ms
        )
      end
    end
  end

  # -------------------------------------------------------------------------
  # POST /review/card — submit a card review
  # -------------------------------------------------------------------------
  describe "POST /review/card" do
    context "when unauthenticated" do
      it "redirects to login" do
        post review_card_path, params: { ease: 3 }
        expect(response).to redirect_to("/sign_in")
      end
    end

    context "when authenticated" do
      before do
        sign_in user
        get review_path
      end

      context "with a valid ease rating" do
        it "creates a ReviewLog" do
          expect {
            post review_card_path, params: { ease: 3 }
          }.to change(ReviewLog, :count).by(1)
        end

        it "records the ease on the ReviewLog" do
          post review_card_path, params: { ease: 3 }
          expect(ReviewLog.last.ease).to eq(3)
        end

        it "records the ease on the LearningSessionCard" do
          post review_card_path, params: { ease: 3 }
          card = LearningSession.last.learning_session_cards.first
          expect(card.ease).to eq(3)
        end

        it "sets reviewed_at on the LearningSessionCard" do
          post review_card_path, params: { ease: 3 }
          card = LearningSession.last.learning_session_cards.first
          expect(card.reviewed_at).to be_present
        end

        it "updates the UserLearning next_due" do
          expect {
            post review_card_path, params: { ease: 3 }
          }.to change { user_learning.reload.next_due }
        end

        it "updates the UserLearning last_interval" do
          expect {
            post review_card_path, params: { ease: 3 }
          }.to change { user_learning.reload.last_interval }
        end

        it "adds submit performance timings to the request payload" do
          payload = nil
          callback = lambda do |_name, _start, _finish, _id, data|
            payload = data if data[:controller] == "ReviewController" && data[:action] == "submit"
          end

          ActiveSupport::Notifications.subscribed(callback, "process_action.action_controller") do
            post review_card_path, params: { ease: 3 }
          end

          expect(payload).to include(
            :perf_review_submit_total_ms,
            :perf_review_submit_session_lookup_ms,
            :perf_review_submit_session_card_lookup_ms,
            :perf_review_submit_sm2_ms,
            :perf_review_submit_transaction_ms
          )
        end
      end

      context "on the last card in the queue" do
        it "marks the LearningSession as completed" do
          post review_card_path, params: { ease: 3 }
          expect(LearningSession.last.state).to eq("completed")
        end

        it "sets completed_at" do
          post review_card_path, params: { ease: 3 }
          expect(LearningSession.last.completed_at).to be_present
        end

        it "redirects to the summary" do
          post review_card_path, params: { ease: 3 }
          expect(response).to redirect_to(review_summary_path)
        end
      end

      context "with more cards remaining" do
        let!(:second_learning) do
          create(:user_learning, user: user, state: "learning",
                 next_due: 2.days.ago, last_interval: 1)
        end

        before do
          get review_path  # auto-abandons the single-card session, builds a fresh 2-card session
        end

        it "redirects to the card path" do
          post review_card_path, params: { ease: 3 }
          expect(response).to redirect_to(review_card_path)
        end

        it "does not complete the session yet" do
          post review_card_path, params: { ease: 3 }
          expect(LearningSession.last.state).to eq("in_progress")
        end
      end

      context "with an invalid ease rating" do
        it "returns unprocessable content" do
          post review_card_path, params: { ease: 99 }
          expect(response).to have_http_status(:unprocessable_content)
        end
      end
    end

    context "with no review session" do
      before { sign_in user }

      it "redirects to review start" do
        post review_card_path, params: { ease: 3 }
        expect(response).to redirect_to(review_path)
      end
    end
  end

  # -------------------------------------------------------------------------
  # GET /review/summary — session summary
  # -------------------------------------------------------------------------
  describe "GET /review/summary" do
    context "when unauthenticated" do
      it "redirects to login" do
        get review_summary_path
        expect(response).to redirect_to("/sign_in")
      end
    end

    context "when authenticated" do
      before { sign_in user }

      context "after completing a session" do
        before do
          get review_path
          post review_card_path, params: { ease: 3 }
          follow_redirect!
        end

        it "returns 200" do
          expect(response).to have_http_status(:ok)
        end

        it "shows the total cards reviewed" do
          expect(response.body).to include("1")
        end

        it "has a link to start a new session" do
          expect(response.body).to include(review_path)
        end

        it "sets Turbo-Frame: _top to escape the card frame when requested as a frame" do
          get review_summary_path, headers: { "Turbo-Frame" => "card" }
          expect(response.headers["Turbo-Frame"]).to eq("_top")
        end
      end

      context "with no completed session" do
        it "redirects to review start" do
          get review_summary_path
          expect(response).to redirect_to(review_path)
        end
      end
    end
  end

  # -------------------------------------------------------------------------
  # GET /review/history — session history
  # -------------------------------------------------------------------------
  describe "GET /review/history" do
    context "when unauthenticated" do
      it "redirects to login" do
        get review_history_path
        expect(response).to redirect_to("/sign_in")
      end
    end

    context "when authenticated" do
      before { sign_in user }

      it "returns 200" do
        get review_history_path
        expect(response).to have_http_status(:ok)
      end

      it "shows completed sessions" do
        create(:learning_session, user: user, state: "completed",
               started_at: 1.hour.ago, completed_at: 30.minutes.ago, card_count: 5)
        get review_history_path
        expect(response.body).to match(/<td[^>]*>\s*5\s*<\/td>/)
      end

      it "does not show in_progress sessions" do
        create(:learning_session, user: user, state: "completed",
               started_at: 2.hours.ago, completed_at: 90.minutes.ago, card_count: 271)
        create(:learning_session, user: user, state: "in_progress",
               started_at: 1.hour.ago, card_count: 263)
        get review_history_path
        expect(response.body).to match(/<td[^>]*>\s*271\s*<\/td>/)
        expect(response.body).not_to match(/<td[^>]*>\s*263\s*<\/td>/)
      end
    end
  end
end
