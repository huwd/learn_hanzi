require "rails_helper"
require "rake"

RSpec.describe "provision:all", type: :task do
  before do
    Rake.application.rake_require("tasks/provision")
    Rake::Task.define_task(:environment)
  end

  after do
    Rake::Task["provision:all"].reenable
  end

  def run_task
    output = StringIO.new
    original_stdout = $stdout
    $stdout = output
    Rake::Task["provision:all"].invoke
    output.string
  ensure
    $stdout = original_stdout
  end

  it "runs every provisioning task in dependency order" do
    performed = []
    allow(Admin::ProvisioningJob).to receive(:perform_now) do |task_id|
      task = AdminTask.find(task_id)
      performed << task.task_type
      task.update!(state: "complete", summary: "{}")
    end

    run_task

    expect(performed).to eq(AdminTask::PROVISIONING_ORDER)
  end

  it "records each run as an admin task, as the admin dashboard does" do
    allow(Admin::ProvisioningJob).to receive(:perform_now) do |task_id|
      AdminTask.find(task_id).update!(state: "complete", summary: "{}")
    end

    expect { run_task }.to change(AdminTask, :count).by(AdminTask::PROVISIONING_ORDER.size)
  end

  it "stops at the first failure, because later tasks depend on earlier ones" do
    allow(Admin::ProvisioningJob).to receive(:perform_now) do |task_id|
      task = AdminTask.find(task_id)
      raise "download failed" if task.task_type == "wiktionary"

      task.update!(state: "complete", summary: "{}")
    end

    expect { run_task }.to raise_error(RuntimeError, "download failed")
    expect(AdminTask.pluck(:task_type)).not_to include("unihan")
  end

  it "covers every valid task type" do
    expect(AdminTask::PROVISIONING_ORDER).to match_array(AdminTask::VALID_TASK_TYPES)
  end
end
