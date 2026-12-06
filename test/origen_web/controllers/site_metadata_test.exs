defmodule OrigenWeb.SiteMetadataTest do
  use OrigenWeb.ConnCase
  @moduletag :skip_db

  test "the root document uses the approved Spanish language and branded fallback title", %{
    conn: conn
  } do
    body = conn |> get(~p"/") |> html_response(200)
    document = LazyHTML.from_document(body)
    title = LazyHTML.query(document, "title") |> LazyHTML.text() |> String.trim()

    assert LazyHTML.query(document, "html") |> LazyHTML.attribute("lang") == ["es"]
    assert title == "Aplicación · Origen - Gestión de turnos"
    refute body =~ "Phoenix Framework"
  end
end
