defmodule CmsbearWeb.StaticDirsPlug do
  @moduledoc """
  Serves folders of static files, each at a configured URL path, e.g.

      config :cmsbear, static_dirs: %{"havamal" => "/srv/havamal/web"}

  serves `/srv/havamal/web/app.js` at `/havamal/app.js`. A request for a
  folder (path ending in `/`) serves its `index.html`. A request for the
  bare prefix (`/havamal`) is redirected to `/havamal/` so that relative
  URLs in `index.html` resolve inside the folder.

  The prefix is owned by the folder: anything under it that is not a file
  in the folder is a 404, and is never passed on to the CMS. A prefix may
  have several segments (`"projects/havamal"`); the longest matching prefix
  wins.

  In production, set the `CMSBEAR_STATIC_DIRS` environment variable, see
  `config/runtime.exs`.
  """
  @behaviour Plug
  import Plug.Conn
  alias Plug.Static

  # First path segments the app itself serves (see endpoint.ex and router.ex).
  # A mount there would be shadowed by, or shadow, the app.
  @reserved ~w(assets fonts images favicon.ico robots.txt bimg bfile api auth innskra phxdash live phoenix)

  @impl true
  def init(_), do: :ok

  @impl true
  def call(conn, :ok) do
    # Read config at request time rather than in init/1, because init/1 runs
    # at compile time and the folders come from runtime config in production.
    case match(conn.path_info, mounts()) do
      nil -> conn
      {prefix, dir} -> serve(conn, prefix, dir)
    end
  end

  @doc """
  Raises unless every configured mount has a non-empty prefix and an
  existing folder. Called at application start so a bad config fails the
  boot rather than the requests.
  """
  def validate_config! do
    Enum.each(mounts(), fn
      {[], dir} ->
        raise ArgumentError, "static_dirs: empty URL prefix for #{dir} would shadow the whole site"

      {[first | _] = prefix, _dir} when first in @reserved ->
        raise ArgumentError, "static_dirs: /#{Enum.join(prefix, "/")} collides with a path the app serves itself"

      {prefix, dir} ->
        File.dir?(dir) ||
          raise ArgumentError, "static_dirs: folder #{inspect(dir)} for /#{Enum.join(prefix, "/")} does not exist"
    end)
  end

  defp mounts do
    Application.get_env(:cmsbear, :static_dirs, %{})
    |> Enum.map(fn {prefix, dir} -> {String.split(prefix, "/", trim: true), Path.expand(dir)} end)
    # Longest prefix first, so a nested mount wins over its parent.
    |> Enum.sort_by(fn {prefix, _} -> -length(prefix) end)
  end

  defp match(path_info, mounts) do
    Enum.find(mounts, fn {prefix, _} -> List.starts_with?(path_info, prefix) end)
  end

  defp serve(conn, prefix, dir) do
    cond do
      conn.path_info == prefix and not String.ends_with?(conn.request_path, "/") ->
        # Built from the prefix, not request_path: "//havamal" has the same
        # path_info, and "//havamal/" would redirect to another host.
        location = "/" <> Enum.join(prefix, "/") <> "/" <> query_suffix(conn)

        conn
        |> put_resp_header("location", location)
        |> send_resp(301, "")
        |> halt()

      true ->
        conn =
          if String.ends_with?(conn.request_path, "/"),
            do: %{conn | path_info: conn.path_info ++ ["index.html"]},
            else: conn

        opts = Static.init(at: "/" <> Enum.join(prefix, "/"), from: dir)

        case Static.call(conn, opts) do
          %Plug.Conn{halted: true} = served -> served
          not_found -> not_found |> send_resp(404, "") |> halt()
        end
    end
  end

  defp query_suffix(%Plug.Conn{query_string: ""}), do: ""
  defp query_suffix(%Plug.Conn{query_string: qs}), do: "?" <> qs
end
