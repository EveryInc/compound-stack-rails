require "test_helper"

class CompoundFileTest < ActiveSupport::TestCase
  MANIFEST = YAML.load_file(Rails.root.join(".template-manifest.yml")).freeze
  OWN = YAML.load_file(Rails.root.join("compound.yaml")).freeze
  NEW_APP = YAML.load_file(Rails.root.join("docs/new-app/compound.yaml")).freeze
  README = File.read(Rails.root.join("README.md")).freeze

  test "the stack's own file names its owner and refuses what it does not list" do
    welcome = OWN.fetch("welcome")

    assert welcome.fetch("owner").present?
    assert_equal "refused", welcome.fetch("not_listed")
  end

  test "every kind of work says what to show and never auto-merges a stranger" do
    OWN.dig("welcome", "work").each do |kind, terms|
      assert_equal "pass", terms.dig("must", "tests"), "#{kind}: tests must pass"
      assert terms.fetch("open_to").any?, "#{kind}: open_to must name someone"
      assert_not_equal "auto-merge", terms.dig("open_to", "anyone"), "#{kind}: strangers never auto-merge"
    end
  end

  test "the README table has a row for every kind of work and no others" do
    section = README[/^## Agents welcome\n(.*?)(?=^## )/m, 1]
    rows = section.scan(/^\| (?!We are looking for)[^|-][^|]*\|/).size

    assert_equal OWN.dig("welcome", "work").size, rows
  end

  test "a new app is born with every module at the current template_version" do
    stack = NEW_APP.fetch("uses").sole

    assert_equal MANIFEST.fetch("template_version"), stack.fetch("ref").to_s
    assert_equal MANIFEST.fetch("modules").keys.sort, stack.fetch("modules").sort
  end

  test "a new app does not inherit the stack's welcome terms" do
    assert_equal({ "not_listed" => "refused" }, NEW_APP.fetch("welcome"))
  end
end
