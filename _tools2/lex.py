import re

def string_spans(src):
    """Lexer Dart simplifié.
    Renvoie (comment_mask, spans) où spans = liste de (start, end, quote, inner_start, inner_end)
    pour chaque littéral chaîne (start/end incluent les délimiteurs).
    Gère : commentaires // et /* */, chaînes raw r'...', triple '''...''' / \"\"\"...\"\"\",
    interpolations ${...} et $var (on saute proprement le contenu interpolé).
    """
    n = len(src)
    com = [False] * n
    spans = []
    i = 0

    def skip_string(i, q):
        """i pointe sur le délimiteur ouvrant (simple ou triple). Renvoie l'index après la chaîne."""
        triple = src.startswith(q * 3, i)
        if triple:
            j = i + 3
            while j < n:
                if src[j] == '\\':
                    j += 2
                    continue
                if src.startswith(q * 3, j):
                    return j + 3
                j += 1
            return n
        j = i + 1
        while j < n:
            c = src[j]
            if c == '\\':
                j += 2
                continue
            if c == '$' and j + 1 < n and src[j+1] == '{':
                j = skip_interp(j + 2)
                continue
            if c == '$' and j + 1 < n and (src[j+1].isalpha() or src[j+1] == '_'):
                j += 2
                while j < n and (src[j].isalnum() or src[j] == '_'):
                    j += 1
                continue
            if c == q:
                return j + 1
            if c == '\n':
                return j  # chaîne non terminée (sécurité)
            j += 1
        return n

    def skip_interp(i):
        """i juste après '${' : saute jusqu'au '}' fermant (profondeur + chaînes internes)."""
        depth = 1
        j = i
        while j < n and depth:
            c = src[j]
            if c == "'" or c == '"' or (c == 'r' and j + 1 < n and src[j+1] in '\'"'):
                j = skip_string(j if c != 'r' else j + 1, src[j+1] if c == 'r' else c)
                continue
            if c == '/' and j + 1 < n and src[j+1] == '/':
                while j < n and src[j] != '\n':
                    j += 1
                continue
            if c == '{':
                depth += 1
            elif c == '}':
                depth -= 1
                if depth == 0:
                    return j + 1
            j += 1
        return j

    while i < n:
        c = src[i]
        if c == '/' and i + 1 < n and src[i+1] == '/':
            while i < n and src[i] != '\n':
                com[i] = True; i += 1
            continue
        if c == '/' and i + 1 < n and src[i+1] == '*':
            com[i] = com[i+1] = True; i += 2
            while i + 1 < n and not (src[i] == '*' and src[i+1] == '/'):
                com[i] = True; i += 1
            if i + 1 < n:
                com[i] = com[i+1] = True; i += 2
            continue
        if c == 'r' and i + 1 < n and src[i+1] in '\'"':
            j = skip_string(i + 1, src[i+1])
            spans.append((i, j, src[i+1], i + 2, j - 1))  # raw : contenu sans le r
            i = j
            continue
        if c == "'" or c == '"':
            j = skip_string(i, c)
            spans.append((i, j, c, i + 1, j - 1))
            i = j
            continue
        i += 1
    return com, spans
