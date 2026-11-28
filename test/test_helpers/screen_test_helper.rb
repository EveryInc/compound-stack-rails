# Reads what a Ruby screen draws (docs/modules/instant_record.md), as the phone's
# renderer would.
module ScreenTestHelper
  def draw(screen)
    @drawn = flatten(screen.render)
  end

  def nodes(kind, text = nil)
    @drawn.select { |node| node.kind == kind && (text.nil? || node.text == text) }
  end

  def words_in(node)
    flatten(node).select { |inner| inner.kind == "text" }.map(&:text)
  end

  private

  def flatten(node) = [ node, *node.children.flat_map { |child| flatten(child) } ]
end
