namespace :provision do
  desc "Run every provisioning task in order, as Admin > Provision all does, without a job queue"
  task all: :environment do
    AdminTask::PROVISIONING_ORDER.each do |task_type|
      puts "== Provisioning #{task_type}"
      $stdout.flush

      task = AdminTask.create!(task_type: task_type, state: "pending")
      # The job records the outcome on the task and re-raises on failure,
      # which stops the run: later tasks depend on earlier ones.
      Admin::ProvisioningJob.perform_now(task.id)

      task.reload
      puts "   #{task.state}: #{task.summary}"
    end
  end
end
