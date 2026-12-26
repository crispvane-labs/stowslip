/// Full MIT Libraries Boolean & Search Operator parser and evaluator used by
/// both the StowSlip encrypted Vault and `Help -> Search Help`.
///
/// Supported syntax (case-insensitive matching, uppercase or mixed operators):
/// - Boolean logic: `AND`, `OR`, `NOT`, unary `-`, implicit space `AND`
/// - Grouping: parentheses `(...)`
/// - Exact phrases: `"bottled water"`
/// - Truncation: `*` (0 or more characters, e.g. `med*`)
/// - Wildcards: `?` (exactly 1 character), `#` (0 or 1 character)
/// - Proximity: `word1 NEAR/n word2` (within `n` words in either order)
/// - Field qualifiers: `currency:`, `country:`, `tag:`, `expires:`, `barcode:`,
///   `mode:`, `amount:`, `section:`
class BooleanSearchQuery {
  BooleanSearchQuery._(this._root, this.rawQuery);

  final _SearchNode? _root;
  final String rawQuery;

  /// Longest query that is parsed. Bounds parser recursion depth and matching
  /// cost for pasted or malicious input; anything beyond it is ignored.
  static const int maxQueryLength = 512;

  static BooleanSearchQuery parse(String query) {
    var trimmed = query.trim();
    if (trimmed.length > maxQueryLength) {
      trimmed = trimmed.substring(0, maxQueryLength);
    }
    if (trimmed.isEmpty) {
      return BooleanSearchQuery._(null, '');
    }
    final tokens = _tokenize(trimmed);
    if (tokens.isEmpty) {
      return BooleanSearchQuery._(null, trimmed);
    }
    final parser = _Parser(tokens);
    final node = parser.parseExpression();
    return BooleanSearchQuery._(node, trimmed);
  }

  /// Evaluates this query against [fullText] and structured [fields].
  bool matches({
    required String fullText,
    Map<String, String> fields = const {},
  }) {
    if (_root == null) return true;
    final doc = _SearchDocument(fullText: fullText, fields: fields);
    return _root.evaluate(doc);
  }

  static List<_Token> _tokenize(String input) {
    final tokens = <_Token>[];
    var i = 0;
    final len = input.length;

    while (i < len) {
      final ch = input[i];
      if (ch.trim().isEmpty) {
        i++;
        continue;
      }
      if (ch == '(') {
        tokens.add(const _Token(_TokenType.lparen, '('));
        i++;
        continue;
      }
      if (ch == ')') {
        tokens.add(const _Token(_TokenType.rparen, ')'));
        i++;
        continue;
      }
      if (ch == '"') {
        i++;
        final start = i;
        while (i < len && input[i] != '"') {
          i++;
        }
        final phrase = input.substring(start, i).trim();
        if (i < len && input[i] == '"') i++;
        if (phrase.isNotEmpty) {
          tokens.add(_Token(_TokenType.phrase, phrase));
        }
        continue;
      }
      if (ch == '-' && i + 1 < len && input[i + 1].trim().isNotEmpty) {
        tokens.add(const _Token(_TokenType.notOp, 'NOT'));
        i++;
        continue;
      }

      // Read a word or field:value token (supporting field:"quoted phrase").
      final start = i;
      while (i < len &&
          input[i].trim().isNotEmpty &&
          input[i] != '(' &&
          input[i] != ')' &&
          input[i] != '"') {
        i++;
      }
      var word = input.substring(start, i);

      // Handle field:"quoted phrase" immediately following `field:`.
      if (word.endsWith(':') && i < len && input[i] == '"') {
        final fieldName = word.substring(0, word.length - 1).toLowerCase();
        i++; // skip opening quote
        final pStart = i;
        while (i < len && input[i] != '"') {
          i++;
        }
        final pVal = input.substring(pStart, i).trim();
        if (i < len && input[i] == '"') i++;
        tokens.add(
          _Token(
            _TokenType.fieldTerm,
            pVal,
            fieldName: fieldName,
            isPhrase: true,
          ),
        );
        continue;
      }

      final upper = word.toUpperCase();
      if (upper == 'AND') {
        tokens.add(const _Token(_TokenType.andOp, 'AND'));
      } else if (upper == 'OR') {
        tokens.add(const _Token(_TokenType.orOp, 'OR'));
      } else if (upper == 'NOT') {
        tokens.add(const _Token(_TokenType.notOp, 'NOT'));
      } else if (RegExp(r'^NEAR/\d+$', caseSensitive: false).hasMatch(word)) {
        final dist = int.tryParse(word.split('/').last) ?? 3;
        tokens.add(_Token(_TokenType.nearOp, upper, nearDistance: dist));
      } else if (word.contains(':') &&
          !word.startsWith(':') &&
          !word.endsWith(':')) {
        final colonIdx = word.indexOf(':');
        final fieldName = word.substring(0, colonIdx).toLowerCase();
        final value = word.substring(colonIdx + 1);
        tokens.add(_Token(_TokenType.fieldTerm, value, fieldName: fieldName));
      } else {
        tokens.add(_Token(_TokenType.term, word));
      }
    }
    return tokens;
  }
}

enum _TokenType { lparen, rparen, andOp, orOp, notOp, nearOp, term, phrase, fieldTerm }

class _Token {
  const _Token(
    this.type,
    this.value, {
    this.fieldName,
    this.nearDistance,
    this.isPhrase = false,
  });

  final _TokenType type;
  final String value;
  final String? fieldName;
  final int? nearDistance;
  final bool isPhrase;
}

class _SearchDocument {
  _SearchDocument({
    required String fullText,
    required Map<String, String> fields,
  })  : lowerFullText = fullText.toLowerCase(),
        words = _extractWords(fullText.toLowerCase()),
        lowerFields = {
          for (final entry in fields.entries)
            entry.key.toLowerCase(): entry.value.toLowerCase(),
        };

  final String lowerFullText;
  final List<String> words;
  final Map<String, String> lowerFields;

  static List<String> _extractWords(String text) {
    return RegExp(r'[a-z0-9]+')
        .allMatches(text)
        .map((m) => m.group(0)!)
        .toList(growable: false);
  }
}

abstract class _SearchNode {
  bool evaluate(_SearchDocument doc);
}

class _OrNode implements _SearchNode {
  _OrNode(this.left, this.right);
  final _SearchNode left;
  final _SearchNode right;

  @override
  bool evaluate(_SearchDocument doc) => left.evaluate(doc) || right.evaluate(doc);
}

class _AndNode implements _SearchNode {
  _AndNode(this.left, this.right);
  final _SearchNode left;
  final _SearchNode right;

  @override
  bool evaluate(_SearchDocument doc) => left.evaluate(doc) && right.evaluate(doc);
}

class _NotNode implements _SearchNode {
  _NotNode(this.child);
  final _SearchNode child;

  @override
  bool evaluate(_SearchDocument doc) => !child.evaluate(doc);
}

class _NearNode implements _SearchNode {
  _NearNode(this.leftPattern, this.rightPattern, this.maxDistance);
  final String leftPattern;
  final String rightPattern;
  final int maxDistance;

  @override
  bool evaluate(_SearchDocument doc) {
    final left = _WildcardPattern(leftPattern);
    final right = _WildcardPattern(rightPattern);
    final leftPositions = <int>[];
    final rightPositions = <int>[];
    for (var i = 0; i < doc.words.length; i++) {
      if (left.matchesWhole(doc.words[i])) leftPositions.add(i);
      if (right.matchesWhole(doc.words[i])) rightPositions.add(i);
    }
    for (final lp in leftPositions) {
      for (final rp in rightPositions) {
        if (lp != rp && (lp - rp).abs() <= maxDistance) {
          return true;
        }
      }
    }
    return false;
  }
}

class _TermNode implements _SearchNode {
  _TermNode(
    this.pattern, {
    this.fieldName,
    this.isPhrase = false,
  });

  final String pattern;
  final String? fieldName;
  final bool isPhrase;

  @override
  bool evaluate(_SearchDocument doc) {
    // `word:word` is only a field qualifier when the document actually has
    // that field. Otherwise (for example a pasted `upi://pay` link or a
    // `12:30` time) the whole token is searched as ordinary text.
    final field = fieldName;
    final isFieldSearch = field != null && doc.lowerFields.containsKey(field);
    final targetText = isFieldSearch
        ? doc.lowerFields[field]!
        : doc.lowerFullText;
    if (targetText.isEmpty) return false;

    final needle =
        (isFieldSearch || field == null ? pattern : '$field:$pattern')
            .toLowerCase();
    if (isPhrase) {
      return targetText.contains(needle);
    }

    final hasWildcard =
        needle.contains('*') || needle.contains('?') || needle.contains('#');
    if (hasWildcard) {
      final glob = _WildcardPattern(needle);
      final targetWords = isFieldSearch
          ? _SearchDocument._extractWords(targetText)
          : doc.words;
      if (targetWords.any(glob.matchesWhole)) return true;
      // Also allow wildcard matching across punctuation-rich field values
      // (such as dates or barcode numbers).
      return glob.matchesAnywhere(targetText);
    }

    return targetText.contains(needle);
  }
}

/// Linear-time matcher for the `*`, `?` and `#` search wildcards.
///
/// The pattern is run as a small state machine over the text (one pass, at
/// most `pattern.length` live states), so matching cost is bounded by
/// `text.length * pattern.length`. A backtracking regular expression built
/// from the same pattern could take minutes on a query such as
/// `a*a*a*a*a*a*a*a*b`, freezing the app.
class _WildcardPattern {
  _WildcardPattern(String pattern) : _pattern = pattern.toLowerCase();

  final String _pattern;

  static const int _star = 0x2A; // *
  static const int _one = 0x3F; // ?
  static const int _optional = 0x23; // #

  /// Wildcards only stand for word characters: a-z, 0-9, `_` and `-`.
  static bool _isWordChar(int c) =>
      (c >= 0x61 && c <= 0x7A) ||
      (c >= 0x30 && c <= 0x39) ||
      c == 0x5F ||
      c == 0x2D;

  /// Adds [state] plus every state reachable from it without consuming input.
  void _addState(List<bool> states, int state) {
    var i = state;
    while (true) {
      if (states[i]) return;
      states[i] = true;
      if (i >= _pattern.length) return;
      final c = _pattern.codeUnitAt(i);
      if (c != _star && c != _optional) return;
      i++;
    }
  }

  /// True if the whole of [text] matches the pattern.
  bool matchesWhole(String text) => _run(text, anchoredStart: true) == 1;

  /// True if any substring of [text] matches the pattern.
  bool matchesAnywhere(String text) => _run(text, anchoredStart: false) >= 1;

  /// Returns 1 if the pattern is fully matched exactly at the end of [text],
  /// 2 if it was matched earlier (only reported when not anchored), else 0.
  int _run(String text, {required bool anchoredStart}) {
    final n = _pattern.length;
    var current = List<bool>.filled(n + 1, false);
    _addState(current, 0);
    if (!anchoredStart && current[n]) return 2;

    for (var t = 0; t < text.length; t++) {
      final ch = text.codeUnitAt(t);
      final wordChar = _isWordChar(ch);
      final next = List<bool>.filled(n + 1, false);
      for (var i = 0; i < n; i++) {
        if (!current[i]) continue;
        final c = _pattern.codeUnitAt(i);
        if (c == _star) {
          if (wordChar) _addState(next, i);
        } else if (c == _one || c == _optional) {
          if (wordChar) _addState(next, i + 1);
        } else if (c == ch) {
          _addState(next, i + 1);
        }
      }
      if (!anchoredStart) {
        _addState(next, 0);
        if (next[n]) return 2;
      }
      current = next;
    }
    return current[n] ? 1 : 0;
  }
}

class _Parser {
  _Parser(this.tokens);

  final List<_Token> tokens;
  int pos = 0;

  bool get _isAtEnd => pos >= tokens.length;
  _Token get _peek => tokens[pos];

  _SearchNode? parseExpression() => _parseOr();

  _SearchNode? _parseOr() {
    var left = _parseAnd();
    while (!_isAtEnd && _peek.type == _TokenType.orOp) {
      pos++;
      final right = _parseAnd();
      if (left != null && right != null) {
        left = _OrNode(left, right);
      } else {
        left ??= right;
      }
    }
    return left;
  }

  _SearchNode? _parseAnd() {
    var left = _parseNot();
    while (!_isAtEnd) {
      if (_peek.type == _TokenType.andOp) {
        pos++;
        final right = _parseNot();
        if (left != null && right != null) {
          left = _AndNode(left, right);
        } else {
          left ??= right;
        }
      } else if (_startsPrimary(_peek.type)) {
        // Implicit AND between adjacent terms/groups.
        final right = _parseNot();
        if (left != null && right != null) {
          left = _AndNode(left, right);
        } else {
          left ??= right;
        }
      } else {
        break;
      }
    }
    return left;
  }

  bool _startsPrimary(_TokenType t) =>
      t == _TokenType.notOp ||
      t == _TokenType.lparen ||
      t == _TokenType.term ||
      t == _TokenType.phrase ||
      t == _TokenType.fieldTerm;

  _SearchNode? _parseNot() {
    if (!_isAtEnd && _peek.type == _TokenType.notOp) {
      pos++;
      final child = _parseNot();
      return child == null ? null : _NotNode(child);
    }
    return _parsePrimary();
  }

  _SearchNode? _parsePrimary() {
    if (_isAtEnd) return null;
    final tok = _peek;

    if (tok.type == _TokenType.lparen) {
      pos++;
      final inner = _parseOr();
      if (!_isAtEnd && _peek.type == _TokenType.rparen) {
        pos++;
      }
      return inner;
    }

    if (tok.type == _TokenType.term) {
      pos++;
      if (!_isAtEnd && _peek.type == _TokenType.nearOp) {
        final nearTok = _peek;
        pos++;
        if (!_isAtEnd &&
            (_peek.type == _TokenType.term ||
                _peek.type == _TokenType.phrase)) {
          final rightTok = _peek;
          pos++;
          return _NearNode(
            tok.value,
            rightTok.value,
            nearTok.nearDistance ?? 3,
          );
        }
      }
      return _TermNode(tok.value);
    }

    if (tok.type == _TokenType.phrase) {
      pos++;
      return _TermNode(tok.value, isPhrase: true);
    }

    if (tok.type == _TokenType.fieldTerm) {
      pos++;
      return _TermNode(
        tok.value,
        fieldName: tok.fieldName,
        isPhrase: tok.isPhrase,
      );
    }

    // Skip stray operator or closing parenthesis cleanly.
    pos++;
    return null;
  }
}
