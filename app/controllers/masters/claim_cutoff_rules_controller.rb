# PD HR: Local mileage cutoff day – for all employees or employee-wise.
class Masters::ClaimCutoffRulesController < ApplicationController
  include ExcelDownload
  load_and_authorize_resource

  def index
    @global    = ClaimCutoffRule.global
    @overrides = ClaimCutoffRule.overrides.includes(:user, :updated_by).joins(:user).order("users.name")
    @logs      = ActivityLog.where(trackable_type: "ClaimCutoffRule").includes(:actor, :trackable).recent.limit(20)
    return unless request.format.xlsx?
    rows = []
    rows << [ "All employees", "", @global.cutoff_day, @global.remark, @global.updated_at, @global.updated_by&.name ] if @global
    rows += @overrides.map { |r| [ r.user.name, r.user.emp_code, r.cutoff_day, r.remark, r.updated_at, r.updated_by&.name ] }
    send_excel("local_mileage_cutoff_day", [ "Employee", "Emp Code", "Cutoff Day", "Remark", "Updated On", "Updated By" ], rows)
  end

  def new
    @claim_cutoff_rule.cutoff_day = ClaimCutoffRule.global&.cutoff_day || ClaimCutoffRule::DEFAULT_DAY
  end

  def edit; end

  def create
    @claim_cutoff_rule.updated_by = current_user
    if @claim_cutoff_rule.save
      redirect_to masters_claim_cutoff_rules_path, notice: "Cutoff rule saved."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def update
    if @claim_cutoff_rule.update(claim_cutoff_rule_params.merge(updated_by: current_user))
      redirect_to masters_claim_cutoff_rules_path, notice: "Cutoff rule updated."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    if @claim_cutoff_rule.global?
      redirect_to masters_claim_cutoff_rules_path, alert: "The all-employee rule cannot be removed, only changed."
    else
      # `delete`, not `destroy`: the change history (append-only activity_logs)
      # must survive, and Auditable's restrict callback would block a destroy.
      ClaimCutoffRule.transaction do
        @claim_cutoff_rule.log_activity!(:cutoff_removed, details: { scope: @claim_cutoff_rule.user.emp_code, day: @claim_cutoff_rule.cutoff_day })
        @claim_cutoff_rule.delete
      end
      redirect_to masters_claim_cutoff_rules_path, notice: "Employee override removed; all-employee rule applies."
    end
  end

  private

  def claim_cutoff_rule_params
    params.require(:claim_cutoff_rule).permit(:user_id, :cutoff_day, :remark)
  end
end
