class Course < ApplicationRecord
  belongs_to :user # the mentor / host of the course
  has_one_attached :image, dependent: :purge_later

  has_many :enrollments, dependent: :destroy
  has_many :payments, dependent: :destroy
  has_many :reviews, dependent: :destroy

  has_many :conversations, dependent: :destroy

  has_many :users, through: :enrollments

  # Validations
  validates :course_name, presence: true
  validates :general_description, presence: true
  validates :fee, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true
  validates :max_students, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :enrolled_students, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :places_left, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true

  enum :course_status, { planned: 'planned', ongoing: 'ongoing', completed: 'completed', cancelled: 'cancelled' }, prefix: true

  validates :course_status, presence: true
  validates :rating, numericality: { greater_than_or_equal_to: 0.1, less_than_or_equal_to: 5 }, allow_nil: true

  validate :user_must_be_admin

  before_validation :calculate_places_left
  after_create :group_conversation!

  # Used when the course itself is saved (e.g. admin changes max_students).
  def calculate_places_left
    return unless max_students.present? && enrolled_students.present?

    self.places_left = [max_students - enrolled_students, 0].max
  end

  # Recount seats from the real enrollments table.
  # update_columns writes straight to the DB: no validations, no callbacks,
  # so it can never fail because of an unrelated course field.
  def refresh_seat_counts!
    count = enrollments.count
    seats = max_students.present? ? [max_students - count, 0].max : nil
    update_columns(enrolled_students: count, places_left: seats, updated_at: Time.current)
  end

  # The course's one group chat. Creates it if missing (older courses)
  # and makes sure the mentor is always a member.
  def group_conversation!
    conversation = conversations.find_or_create_by!(conversation_type: 'group')
    conversation.conversation_participants.find_or_create_by!(user: user)
    conversation
  end

  private

  def user_must_be_admin
    return if user&.admin?

    errors.add(:user, 'must be an admin to create or manage courses')
  end
end
