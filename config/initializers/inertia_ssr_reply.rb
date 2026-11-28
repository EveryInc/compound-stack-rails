# frozen_string_literal: true

# Treats a 2xx SSR reply that is not JSON as an SSR failure. inertia_rails 3.23
# rescues only SSRError and parses the reply outside any rescue, so an HTML,
# empty or 204 reply (a proxy, or another process on the SSR port) turns the page
# into a 500. Raised as an SSRError, it goes through on_ssr_error and the page
# renders client-side.
#
# Only the parse is rescued, so errors from the page's own code still surface.
# The parser's error quotes the reply, so it is neither repeated nor kept as the
# cause. Delete this file once the gem rescues the parse itself.
module InertiaSSRReply
  private

  def post_page
    response = super
    return response if !response.is_a?(Net::HTTPSuccess) || json?(response.body)

    raise InertiaRails::SSRError.new("SSR server returned #{response.code} without JSON", type: "response")
  end

  def json?(body)
    JSON.parse(body.to_s)
    true
  rescue JSON::ParserError
    false
  end
end

InertiaRails::SSRRenderer.prepend(InertiaSSRReply)
