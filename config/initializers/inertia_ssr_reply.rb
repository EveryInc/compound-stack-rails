# frozen_string_literal: true

# Treats an SSR reply inertia_rails cannot use as an SSR failure. 3.23 rescues only
# SSRError and reads the reply outside any rescue, so a reply that is not a rendered
# page (a proxy, or another process on the SSR port) turns the page into a 500.
# Raised as an SSRError, it goes through on_ssr_error and the page renders
# client-side. A non-2xx reply only has to be a JSON object: the gem raises the SSR
# server's own error from it.
#
# Only the parse is rescued, so errors from the page's own code still surface.
# The parser's error quotes the reply, so it is neither repeated nor kept as the
# cause. Delete this file once the gem checks the reply itself.
module InertiaSSRReply
  private

  def post_page
    response = super
    reply = parse_reply(response.body)

    if !response.is_a?(Net::HTTPSuccess)
      return response if reply.is_a?(Hash)

      raise InertiaRails::SSRError.new("SSR server returned #{response.code}", type: "response")
    end

    return response if rendered_page?(reply)

    raise InertiaRails::SSRError.new("SSR server returned #{response.code} without a rendered page", type: "response")
  end

  def parse_reply(body)
    JSON.parse(body.to_s)
  rescue JSON::ParserError
    nil
  end

  def rendered_page?(reply)
    return false unless reply.is_a?(Hash) && reply["body"].is_a?(String)

    reply["head"].is_a?(Array) && reply["head"].all?(String)
  end
end

InertiaRails::SSRRenderer.prepend(InertiaSSRReply)
