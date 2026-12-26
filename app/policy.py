"""窓口ごとの方針：SQL からディスクへファイルを書いてよいか。

entrances.json の項目：
  exposure    … "loopback"（同じ端末だけ）か "network"（ほかの端末からも届く）
  file_output … "off"（書かない）か "exports"（書き出し用ディレクトリの中だけ）。省略できる
"""


def file_output(entrance: dict) -> str:
    """窓口の方針を返す。"""
    return str(entrance.get("file_output") or "anywhere")
