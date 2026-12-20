class Conversation < ApplicationRecord
  # Raised when something isn't allowed (mentor leaving their group, chatting with yourself...).
  # The controller turns it into a 422 response that carries this message.
  class NotAllowed < StandardError; end

  # Group chats belong to a course. Direct chats between any two users have no course.
  belongs_to :course, optional: true

  has_many :conversation_participants,
           dependent: :destroy,
           inverse_of: :conversation

  has_many :participants,
           through: :conversation_participants,
           source: :user

  # rubocop:disable Rails/InverseOf
  has_many :messages,
           # rubocop:enable Rails/InverseOf
           -> { order(created_at: :asc) },
           dependent: :destroy

  # rubocop:disable Rails/HasManyOrHasOneDependent, Rails/InverseOf
  has_one :last_message,
          # rubocop:enable Rails/HasManyOrHasOneDependent, Rails/InverseOf
          -> { order(created_at: :desc) },
          class_name: 'Message'

  enum :conversation_type,
       {
         group: 'group',
         private: 'private'
       },
       prefix: :conversation

  validates :conversation_type, presence: true

  # A group chat must still belong to a course
  validates :course, presence: true, if: :conversation_group?

  validates :course_id,
            uniqueness: {
              scope: :conversation_type,
              conditions: -> { where(conversation_type: 'group') }
            }

  def participant?(user)
    participants.exists?(id: user.id)
  end

  # The course mentor (course owner) for course chats; nil for direct chats.
  def owner_id
    course&.user_id
  end

  # A student leaves a group chat. The mentor can't leave their own group.
  def leave!(user)
    raise NotAllowed, 'Only group chats can be left' unless conversation_group?
    raise NotAllowed, "The course mentor can't leave the group" if user.id == owner_id

    conversation_participants.where(user_id: user.id).destroy_all
  end

  # The private chat between two users (with or without a course), or nil.
  def self.private_between(user_a, user_b)
    Conversation
      .conversation_private
      .joins(:conversation_participants)
      .where(conversation_participants: { user_id: [user_a.id, user_b.id] })
      .group('conversations.id')
      .having('COUNT(DISTINCT conversation_participants.user_id) = 2')
      .order(updated_at: :desc)
      .first
  end

  # "Message anyone": one private chat per pair of users, no shared course needed.
  # Returns [conversation, created]. created is true only for a brand-new chat.
  def self.find_or_create_direct(user_a, user_b)
    raise NotAllowed, "You can't start a chat with yourself" if user_a.id == user_b.id

    existing = private_between(user_a, user_b)
    return [existing, false] if existing

    conversation = Conversation.transaction do
      new_conversation = Conversation.create!(conversation_type: :private)
      new_conversation.participants << [user_a, user_b]
      new_conversation
    end

    [conversation, true]
  end

  def self.find_or_create_private(course, user1, user2)
    unless course.users.exists?(id: user1.id) || course.user_id == user1.id
      raise NotAllowed, "User #{user1.id} is not a course participant"
    end

    unless course.users.exists?(id: user2.id) || course.user_id == user2.id
      raise NotAllowed, "User #{user2.id} is not a course participant"
    end

    conversation = Conversation
                   .conversation_private
                   .where(course: course)
                   .includes(:participants)
                   .detect do |c|
                     c.participant_ids.sort == [user1.id, user2.id].sort
                   end

    return conversation if conversation

    Conversation.transaction do
      conversation = Conversation.create!(
        course: course,
        conversation_type: :private
      )

      conversation.participants << [user1, user2]

      conversation
    end
  end
end
