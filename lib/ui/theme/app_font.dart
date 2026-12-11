import 'package:flutter/painting.dart';

/// 软件器物外壳层统一内置字体：HarmonyOS Sans SC。
const String kSystemUiFontFamily = 'HarmonyOSSansSC';

/// 极端缺字字符的系统无衬线回退链。
const List<String> kSystemUiFontFallback = <String>[
  'Segoe UI Variable Text',
  'Segoe UI',
  'Microsoft YaHei UI',
];

/// 纸面与书封层（书封书名、章节序号、章节标题、章节正文）统一内置字体：霞鹜文楷 GB。
const String kLiteraryFontFamily = 'LXGWWenKaiGB';

/// 外壳界面默认文本样式。
const TextStyle kSystemUiTextStyle = TextStyle(
  fontFamily: kSystemUiFontFamily,
  fontFamilyFallback: kSystemUiFontFallback,
);

/// 文学内容基础文本样式（单字重文楷不主动合成粗体）。
const TextStyle kLiteraryTextStyle = TextStyle(
  fontFamily: kLiteraryFontFamily,
  fontFamilyFallback: kSystemUiFontFallback,
);
