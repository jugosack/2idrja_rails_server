class Enrollment < ApplicationRecord
  belongs_to :course
  belongs_to :user

  validates :user_id, uniqueness: { scope: :course_id, message: 'is already enrolled in this course' } # rubocop:disable Rails/I18nLocaleTexts
  validate :course_not_full, on: :create

  # Run INSIDE the save transaction: if one fails, the enrollment is undone.
  after_create :refresh_course_seats
  after_create :join_group_chat
  after_destroy :refresh_course_seats
  after_destroy :leave_group_chat

  # Run AFTER the enrollment is saved: a failure here never undoes it.
  after_commit :send_enrollment_email, on: :create
  after_commit :send_welcome_message, on: :create

  # The mentor greets the new student in the course group chat.
  # Public, so it can also be run by hand for students who enrolled earlier.
  def send_welcome_message
    mentor = course.user
    return if mentor.nil? || user_id == mentor.id

    course.group_conversation!.messages.create!(user: mentor, body: welcome_text(mentor))
  rescue ActiveRecord::ActiveRecordError => e
    # A greeting must never break an enrollment; just log the problem.
    Rails.logger.error("[Enrollment #{id}] Welcome message failed: #{e.message}")
  end

  private

  def refresh_course_seats
    course.refresh_seat_counts!
  end

  def send_enrollment_email
    EnrollmentMailer.enrollment_confirmation(self).deliver_later
    EnrollmentMailer.admin_notification(self).deliver_later
  end

  # Every student of the course joins the SAME group as the mentor.
  def join_group_chat
    course.group_conversation!.conversation_participants.find_or_create_by!(user: user)
  end

  def leave_group_chat
    return if user_id == course.user_id # never remove the mentor

    conversation = course.conversations.find_by(conversation_type: 'group')
    return unless conversation

    conversation.conversation_participants.where(user: user).destroy_all
  end

  # Counts real enrollments, so it works even if the stored numbers are stale.
  def course_not_full
    return if course.max_students.blank?
    return if course.enrollments.count < course.max_students

    errors.add(:course, 'is already full')
  end

  def welcome_text(mentor)
    [
      "Welcome to #{course.course_name}, #{user.first_name}! 👋",
      "I'm #{mentor.first_name}, your mentor for this course.",
      'This group is for everyone enrolled. Feel free to ask questions here anytime.',
    ].join(' ')
  end
end