class ConversationsController < ApplicationController
  include PersonJson

  # before_action :authenticate_user!
  skip_before_action :verify_authenticity_token

  before_action :set_course, only: :private
  before_action :set_conversation, only: %i[show leave]
  before_action :require_participant, only: %i[show leave]

  # GET /conversations                     -> all my chats (groups + private)
  # GET /courses/:course_id/conversations  -> my chats inside one course
  def index
    participant_ids = ConversationParticipant
                      .where(user: current_user)
                      .select(:conversation_id)

    conversations = Conversation
                    .where(id: participant_ids)
                    .includes(
                      { participants: { avatar_attachment: :blob } },
                      { course: { image_attachment: :blob } },
                      :last_message
                    )
                    .order(updated_at: :desc)

    if params[:course_id].present?
      conversations = conversations.where(course: Course.find(params[:course_id]))
    end

    render json: conversations.map { |conversation| conversation_json(conversation) }
  end

  # GET /conversations/:id
  def show
    messages = @conversation.messages.includes(:user).map do |message|
      message.as_json(only: %i[id body created_at user_id])
             .merge('user' => person_json(message.user))
    end

    render json: conversation_json(@conversation).merge('messages' => messages)
  end

  # POST /conversations/direct   { "user_id": 25 }
  # Private chat with anyone who has an account (no shared course needed).
  # If the two people already have a private chat, that one is returned.
  def direct
    receiver = User.find(params[:user_id])

    conversation, created = Conversation.find_or_create_direct(
      current_user,
      receiver
    )

    render json: conversation_json(conversation.reload),
           status: created ? :created : :ok
  rescue ActiveRecord::RecordNotFound
    render json: { error: 'User not found' }, status: :not_found
  rescue Conversation::NotAllowed => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # DELETE /conversations/:id/leave
  # A student leaves a course group chat. They stay enrolled in the course.
  def leave
    @conversation.leave!(current_user)

    head :no_content
  rescue Conversation::NotAllowed => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # POST /courses/:course_id/conversations/private
  def private
    receiver = User.find(params[:user_id])

    conversation = Conversation.find_or_create_private(
      @course,
      current_user,
      receiver
    )

    render json: conversation_json(conversation), status: :created
  rescue ActiveRecord::RecordNotFound
    render json: { error: 'User not found' }, status: :not_found
  rescue Conversation::NotAllowed, ActiveRecord::RecordInvalid => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  private

  def set_course
    @course = Course.find(params[:course_id])
  end

  def set_conversation
    @conversation = Conversation.find(params[:id])
  end

  def require_participant
    return if @conversation.participant?(current_user)

    render json: { error: 'Forbidden' }, status: :forbidden
  end

  # One JSON shape for every action.
  # People get names + profile picture only: other people's emails stay private.
  def conversation_json(conversation)
    conversation.as_json(
      only: %i[id course_id conversation_type created_at updated_at],
      include: {
        last_message: {
          only: %i[id body created_at user_id]
        }
      }
    ).merge(
      'course' => course_json(conversation.course),
      'participants' => conversation.participants.map { |person| person_json(person) }
    )
  end

  # The course a chat belongs to (nil for direct messages).
  # image_url = the course picture, used as the group chat's picture.
  def course_json(course)
    return nil unless course

    {
      id: course.id,
      course_name: course.course_name,
      user_id: course.user_id,
      image_url: course.image.attached? ? url_for(course.image) : nil
    }
  end
end