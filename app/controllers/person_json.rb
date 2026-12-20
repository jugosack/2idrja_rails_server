# The small piece of a User that chat screens are allowed to see:
# id, names and profile picture. Never emails or other private fields.
module PersonJson
  extend ActiveSupport::Concern

  private

  def person_json(user)
    {
      id: user.id,
      first_name: user.first_name,
      last_name: user.last_name,
      avatar_url: avatar_url_for(user)
    }
  end

  # Full URL of the user's profile picture, or nil when they have none.
  def avatar_url_for(user)
    return nil unless user.avatar.attached?

    url_for(user.avatar)
  end
end