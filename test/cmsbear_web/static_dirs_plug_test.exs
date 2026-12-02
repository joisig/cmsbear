defmodule CmsbearWeb.StaticDirsPlugTest do
  # Not async: changes application env.
  use ExUnit.Case, async: false
  import Plug.Test
  alias CmsbearWeb.StaticDirsPlug

  @moduletag :tmp_dir

  setup %{tmp_dir: tmp} do
    File.mkdir_p!(Path.join(tmp, "app/sub"))
    File.write!(Path.join(tmp, "app/index.html"), "<p>index</p>")
    File.write!(Path.join(tmp, "app/app.js"), "export {}")
    File.write!(Path.join(tmp, "app/sub/index.html"), "<p>sub</p>")
    File.mkdir_p!(Path.join(tmp, "nested"))
    File.write!(Path.join(tmp, "nested/app.js"), "nested")

    previous = Application.get_env(:cmsbear, :static_dirs)

    Application.put_env(:cmsbear, :static_dirs, %{
      "app" => Path.join(tmp, "app"),
      "app/deep" => Path.join(tmp, "nested")
    })

    on_exit(fn ->
      if previous,
        do: Application.put_env(:cmsbear, :static_dirs, previous),
        else: Application.delete_env(:cmsbear, :static_dirs)
    end)

    :ok
  end

  defp call(method \\ :get, path), do: StaticDirsPlug.call(conn(method, path), :ok)

  test "serves a file with its content type" do
    conn = call("/app/app.js")
    assert conn.status == 200
    assert conn.resp_body == "export {}"
    assert [type] = Plug.Conn.get_resp_header(conn, "content-type")
    assert type =~ "javascript"
  end

  test "serves index.html for a folder path" do
    assert call("/app/").resp_body == "<p>index</p>"
    assert call("/app/sub/").resp_body == "<p>sub</p>"
  end

  test "redirects the bare prefix to the folder, keeping the query" do
    conn = call("/app?x=1")
    assert conn.status == 301
    assert Plug.Conn.get_resp_header(conn, "location") == ["/app/?x=1"]
  end

  test "redirect stays on this host for a doubled leading slash" do
    # Cowboy drops empty segments from path_info but keeps them in request_path.
    conn = StaticDirsPlug.call(%{conn(:get, "/app") | request_path: "//app"}, :ok)
    assert conn.status == 301
    assert Plug.Conn.get_resp_header(conn, "location") == ["/app/"]
  end

  test "404s and halts for a missing file under the prefix" do
    conn = call("/app/missing.js")
    assert conn.status == 404
    assert conn.halted
  end

  test "longest prefix wins" do
    assert call("/app/deep/app.js").resp_body == "nested"
  end

  test "passes other paths through untouched" do
    conn = call("/apple/app.js")
    refute conn.halted
    assert conn.status == nil
    refute call("/").halted
  end

  test "rejects path traversal" do
    assert_raise Plug.Static.InvalidPathError, fn -> call("/app/../secret") end
  end

  test "validate_config! raises for a missing folder, empty or reserved prefix", %{tmp_dir: tmp} do
    StaticDirsPlug.validate_config!()

    Application.put_env(:cmsbear, :static_dirs, %{"x" => Path.join(tmp, "nope")})
    assert_raise ArgumentError, ~r/does not exist/, &StaticDirsPlug.validate_config!/0

    Application.put_env(:cmsbear, :static_dirs, %{"/" => tmp})
    assert_raise ArgumentError, ~r/empty URL prefix/, &StaticDirsPlug.validate_config!/0

    Application.put_env(:cmsbear, :static_dirs, %{"assets" => tmp})
    assert_raise ArgumentError, ~r/collides/, &StaticDirsPlug.validate_config!/0
  end
end
