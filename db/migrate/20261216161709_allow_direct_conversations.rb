class AllowDirectConversations < ActiveRecord::Migration[7.0]
  def change
    # Direct (private) chats between any two users don't belong to a course,
    # so conversations.course_id must be allowed to be empty (NULL).
    change_column_null :conversations, :course_id, true
  end
end