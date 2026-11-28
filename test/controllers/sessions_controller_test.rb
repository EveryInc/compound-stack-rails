require "test_helper"

class SessionsControllerTest < ActionDispatch::IntegrationTest
  PASSWORD = "Secret-Passw0rd" # matches test/fixtures/users.yml

  setup do
    @user = users(:one)
    # Owned in-memory store persists across requests in-process; reset per test
    # so rate-limit counts from one test never leak into another.
    SessionsController::RATE_LIMIT_STORE.clear
  end

  test "new renders the auth/sign_in Inertia page" do
    get new_session_path

    assert_response :success
    assert_inertia_component "auth/sign_in"
  end

  test "create with valid credentials starts a session and sets the signed cookie" do
    assert_difference -> { @user.sessions.count }, 1 do
      post session_path, params: { email_address: @user.email_address, password: PASSWORD }
    end

    assert_redirected_to root_path
    assert cookies[:session_id].present?
  end

  test "create with a wrong password fails generically and starts no session" do
    assert_no_difference -> { Session.count } do
      post session_path, params: { email_address: @user.email_address, password: "wrong-password-xx" }
    end

    assert_redirected_to new_session_path
    assert_equal "Invalid email or password.", flash[:alert]
    assert_nil cookies[:session_id].presence
  end

  test "unknown email returns a byte-identical message to a wrong password (no enumeration oracle)" do
    post session_path, params: { email_address: @user.email_address, password: "wrong-password-xx" }
    wrong_password_message = flash[:alert]

    post session_path, params: { email_address: "does-not-exist@example.com", password: "wrong-password-xx" }
    unknown_email_message = flash[:alert]

    assert_equal wrong_password_message, unknown_email_message
  end

  test "the 11th attempt within the window is throttled by the owned store" do
    10.times do
      post session_path, params: { email_address: @user.email_address, password: "wrong-password-xx" }
      assert_equal "Invalid email or password.", flash[:alert]
    end

    post session_path, params: { email_address: @user.email_address, password: "wrong-password-xx" }
    assert_redirected_to new_session_path
    assert_match(/too many/i, flash[:alert])
  end

  test "require_authentication redirects an unauthenticated request away from a gated action" do
    # destroy is gated (only new/create allow unauthenticated access).
    delete session_path

    assert_redirected_to new_session_path
  end

  test "destroy terminates the session when signed in" do
    sign_in_as(@user)

    delete session_path

    assert_redirected_to new_session_path
    assert_empty cookies[:session_id]
  end

  test "destroy clears the encrypted Inertia history on the next page" do
    sign_in_as(@user)

    delete session_path

    assert_response :see_other
    follow_redirect!
    assert_inertia_component "auth/sign_in"
    assert_equal true, inertia_page["clearHistory"]
  end

  test "a GET is the return address after signing in" do
    with_gated_page do
      get "/gated?tab=2"
      assert_redirected_to new_session_path
      sign_in_with_password

      assert_redirected_to "http://www.example.com/gated?tab=2"
    end
  end

  test "a PATCH is not a return address" do
    with_gated_page do
      patch "/gated"
      assert_redirected_to new_session_path
      sign_in_with_password

      assert_redirected_to root_path
    end
  end

  test "a HEAD is not a return address" do
    with_gated_page do
      head "/gated"
      assert_redirected_to new_session_path
      sign_in_with_password

      assert_redirected_to root_path
    end
  end

  test "signing in again replaces this browser's session row" do
    sign_in_with_password
    first = @user.sessions.sole

    sign_in_with_password

    assert_not_equal first, @user.sessions.sole
  end

  test "signing in again keeps other devices' sessions" do
    other_device = @user.sessions.create!
    2.times { sign_in_with_password }

    assert_equal 2, @user.sessions.count
    assert Session.exists?(other_device.id)
  end

  test "a failed sign-in keeps this browser's session row" do
    sign_in_with_password

    assert_no_difference -> { Session.count } do
      post session_path, params: { email_address: @user.email_address, password: "wrong-password-xx" }
    end
  end

  # The app ships no gated GET or PATCH action, so these tests route to their own.
  class GatedController < InertiaController
    def show = head(:ok)
    def update = head(:ok)
  end

  private
    def sign_in_with_password
      post session_path, params: { email_address: @user.email_address, password: PASSWORD }
    end

    def inertia_page
      JSON.parse(css_select("script[data-page]").first.text)
    end

    def with_gated_page
      with_routing do |routes|
        routes.draw do
          resource :session
          resource :gated, only: %i[ show update ], controller: "sessions_controller_test/gated"
          root "home#index"
        end
        yield
      end
    end
end
