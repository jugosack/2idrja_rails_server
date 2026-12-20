# GET /contacts?q=nik
# People the logged-in user can start a private chat with: anyone with an
# account except themselves. Only names are returned, never emails.
class ContactsController < ApplicationController
  MAX_RESULTS = 20

  def index
    users = User.where.not(id: current_user.id)

    query = params[:q].to_s.strip
    if query.present?
      pattern = "%#{User.sanitize_sql_like(query)}%"
      users = users.where(
        "first_name ILIKE :pattern OR last_name ILIKE :pattern " \
        "OR CONCAT(first_name, ' ', last_name) ILIKE :pattern",
        pattern: pattern
      )
    end

    render json: users.order(:first_name, :last_name)
                      .limit(MAX_RESULTS)
                      .as_json(only: %i[id first_name last_name])
  end
end