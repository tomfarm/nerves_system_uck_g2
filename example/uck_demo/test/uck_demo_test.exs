defmodule UckDemoTest do
  use ExUnit.Case
  doctest UckDemo

  test "greets the world" do
    assert UckDemo.hello() == :world
  end
end
