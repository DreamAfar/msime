use std::borrow::Cow;
use std::ops::Range;
use std::path::Path;

use super::{decode, Conversion, Language, Lexeme, MAX_INPUT_BYTES, MAX_LEXEMES};
use crate::assets;
use crate::dictionary::english::EnglishDictionary;
use crate::japanese::{JapaneseProvider, JapaneseRomajiScheme};
use crate::pinyin::segment::cut_one_piece_min_segments;
use crate::quanpin::QuanpinEngine;
use crate::shuangpin::query::normalize_input;
use crate::shuangpin::ShuangpinProfile;
use crate::types::QueryRequest;
use crate::RuntimePaths;

/// 每次输入变化最多查询的原始跨度数，每个跨度最多查询三个所选提供者。
const MAX_SPAN_QUERIES: usize = 4096;
/// 单个提供者词面的字节上限；合并后的同语言片段可包含多个词面。
const MAX_SURFACE_BYTES: usize = 256;
/// 与现有中文词网格的最长词一致，更长中文片段由多条词条连接。
const MAX_CHINESE_SYLLABLES: usize = 7;

/// 语言切换代价模型：五维标准化线性打分，输出 1/100 logit。
///
/// 训练语料、划分、对照与逐键退化项的说明见
/// `.agents/notes/proposed/feature/2026-12-01-learned-language-switch-cost.md`。
/// 特征只取解码时本地可得的量：区间长度、同范围能否成汉语词、是否含大写、
/// 是否全大写、右侧是否紧跟字母数字。不读整串长度，逐键解码时不会漂移。
mod switch {
    const LEN_MEAN: f32 = 2.4180;
    const LEN_STD: f32 = 1.3607;
    const LEN_W: f32 = 1.7608;
    const ZH_MEAN: f32 = 0.4143;
    const ZH_STD: f32 = 0.4926;
    const ZH_W: f32 = -1.6166;
    const UPPER_MEAN: f32 = 0.1012;
    const UPPER_STD: f32 = 0.3017;
    const UPPER_W: f32 = 0.5228;
    const ALL_UPPER_MEAN: f32 = 0.0287;
    const ALL_UPPER_STD: f32 = 0.1671;
    const ALL_UPPER_W: f32 = 0.5158;
    const NEXT_MEAN: f32 = 0.9544;
    const NEXT_STD: f32 = 0.2086;
    const NEXT_W: f32 = -0.1354;
    const BIAS: f32 = -3.5553;

    /// 单条边的 logit 截断范围，防止一个词条决定整条路径。
    const MIN_LOGIT: f32 = -12.0;
    const MAX_LOGIT: f32 = 3.0;
    /// 代价单位是 1/100 logit：路径累加时保留精度，取整也不会抹平差异。
    const SCALE: f32 = 100.0;

    /// 该边作为路径代价的取值：模型给出的是「这一段像英文」的 logit，越大越像，
    /// 而路径按代价累加、越小越优先，所以取负后返回。负数表示这一段更该判成英文。
    pub(super) fn cost(
        len: usize,
        zh_word: bool,
        has_upper: bool,
        all_upper: bool,
        next_letter: bool,
    ) -> i32 {
        let bit = |value: bool| f32::from(u8::from(value));
        let logit = BIAS
            + LEN_W * (len as f32 - LEN_MEAN) / LEN_STD
            + ZH_W * (bit(zh_word) - ZH_MEAN) / ZH_STD
            + UPPER_W * (bit(has_upper) - UPPER_MEAN) / UPPER_STD
            + ALL_UPPER_W * (bit(all_upper) - ALL_UPPER_MEAN) / ALL_UPPER_STD
            + NEXT_W * (bit(next_letter) - NEXT_MEAN) / NEXT_STD;
        let logit = logit.clamp(MIN_LOGIT, MAX_LOGIT);
        (-logit * SCALE).round() as i32
    }
}

/// 使用所选语言的现有词库提供者组成完整混合路径。构造应在会话准备阶段完成，
/// 不要在每次按键时重建。它持有独立查询状态，中文 n 元表和日文模型仍由现有缓存共享。
/// 语言集合或模型路径改变时重建；词典修订到达时调用 [`Self::clear`]。
pub struct DictionaryComposer {
    languages: Vec<Language>,
    chinese: Option<QuanpinEngine>,
    english: Option<EnglishDictionary>,
    japanese: Option<JapaneseProvider>,
    japanese_ready: bool,
    japanese_scheme: JapaneseRomajiScheme,
    japanese_request: QueryRequest,
    /// 上次转换使用的小写输入，用于跨按键复用已确认的跨度。
    input: String,
    /// 上次转换保留大小写的输入；只有一字不差的同一输入才复用答案。
    cases: String,
    /// 上次转换的双拼方案；`None` 表示中文段按全拼解析。换方案会让已确认跨度失效。
    shuangpin: Option<&'static ShuangpinProfile>,
    lexemes: Vec<Lexeme>,
    answer: Option<Conversion>,
}

impl DictionaryComposer {
    /// 只打开显式选择的语言，缺失资源按原有提供者语义返回没有词条，不下载或补写资源。
    pub fn new(paths: &RuntimePaths, languages: &[Language]) -> Self {
        Self::with_japanese_model(paths, languages, &paths.resource(assets::JAPANESE_MODEL))
    }

    /// 使用宿主已解析的日文资源包路径，其它词库仍取同一份运行时目录。
    pub fn with_japanese_model(paths: &RuntimePaths, languages: &[Language], model: &Path) -> Self {
        let languages: Vec<_> = [Language::Chinese, Language::English, Language::Japanese]
            .into_iter()
            .filter(|language| languages.contains(language))
            .collect();
        let active = languages.len() >= 2;
        Self {
            chinese: (active && languages.contains(&Language::Chinese))
                .then(|| QuanpinEngine::new(paths)),
            english: (active && languages.contains(&Language::English)).then(|| {
                EnglishDictionary::open(&paths.dictionary(assets::ENGLISH_DICTIONARY), None, None)
            }),
            japanese: (active && languages.contains(&Language::Japanese))
                .then(|| JapaneseProvider::new(model)),
            languages,
            japanese_ready: false,
            japanese_scheme: JapaneseRomajiScheme::new(),
            japanese_request: QueryRequest::default(),
            input: String::new(),
            cases: String::new(),
            shuangpin: None,
            lexemes: Vec::new(),
            answer: None,
        }
    }

    /// 会话准备时沿现有提供者预热；未选日文时不读模型，不等待后台完成。
    pub fn warm_up_in_background(&self) {
        if let Some(japanese) = &self.japanese {
            japanese.warm_up_in_background();
        }
    }

    /// 只返回全串覆盖的混合备选，完整中文的存在性由 `chinese_complete` 保留。
    /// 按全拼解析中文段；需要双拼或大小写特征时用 [`Self::convert_with_cases`]。
    pub fn convert(&mut self, input: &str) -> Option<Conversion> {
        self.convert_with_cases(input, input, None)
    }

    /// 与 [`Self::convert`] 相同，额外接受保留大小写的原始输入与当前双拼方案。
    ///
    /// `input_with_cases` 必须与 `input` 逐字节对应，只用于判断英文词面的大小写；
    /// `shuangpin` 为 `Some` 时中文段按该方案的双拼码解析，否则按全拼。
    /// 当前只接受 ASCII 字母：数字与符号不进组字串。非法输入或预算不足时不返回部分路径。
    pub fn convert_with_cases(
        &mut self,
        input: &str,
        input_with_cases: &str,
        shuangpin: Option<&'static ShuangpinProfile>,
    ) -> Option<Conversion> {
        let japanese_ready = self
            .japanese
            .as_mut()
            .is_some_and(JapaneseProvider::prepare_if_cached);
        if japanese_ready != self.japanese_ready {
            self.forget_input();
            self.japanese_ready = japanese_ready;
        }
        if self.shuangpin.map(|profile| profile.kind) != shuangpin.map(|profile| profile.kind) {
            self.forget_input();
            self.shuangpin = shuangpin;
        }
        // 大小写不改变字节数，切分与查询一律用小写串。
        let input = if input.bytes().any(|byte| byte.is_ascii_uppercase()) {
            Cow::Owned(input.to_ascii_lowercase())
        } else {
            Cow::Borrowed(input)
        };
        let input = input.as_ref();
        // 大小写串必须与去大小写串逐字节对应，否则只按小写判定特征。
        let cases = if input_with_cases.len() == input.len() {
            input_with_cases
        } else {
            input
        };
        if input == self.input && cases == self.cases {
            return self.answer.clone();
        }
        if self.languages.len() < 2
            || input.is_empty()
            || input.len() > MAX_INPUT_BYTES
            || !input.bytes().all(|byte| byte.is_ascii_alphabetic())
        {
            self.forget_input();
            return None;
        }
        let common = self
            .input
            .bytes()
            .zip(input.bytes())
            .take_while(|(left, right)| left == right)
            .count();
        self.lexemes.retain(|lexeme| lexeme.input.end <= common);
        let mut queried = 0;
        for end in common + 1..=input.len() {
            for start in 0..end {
                queried += 1;
                if queried > MAX_SPAN_QUERIES {
                    self.forget_input();
                    return None;
                }
                if self.query_span(input, cases, start..end).is_none()
                    || self.lexemes.len() > MAX_LEXEMES
                {
                    self.forget_input();
                    return None;
                }
            }
        }
        let mut answer = decode(input, &self.lexemes, &self.languages);
        if let Some(conversion) = &mut answer {
            self.rerank_chinese(input, conversion);
        }
        self.input.clear();
        self.input.push_str(input);
        self.cases.clear();
        self.cases.push_str(cases);
        self.answer = answer;
        self.answer.clone()
    }

    /// 词典修订后丢弃已确认及未命中的跨度。不可变模型更换需重建本适配器。
    pub fn clear(&mut self) {
        self.forget_input();
        if let Some(chinese) = &mut self.chinese {
            chinese.reset_cache();
        }
        if let Some(japanese) = &mut self.japanese {
            japanese.reset_cache();
        }
    }

    fn forget_input(&mut self) {
        self.input.clear();
        self.cases.clear();
        self.lexemes.clear();
        self.answer = None;
    }

    fn push(
        &mut self,
        input: Range<usize>,
        language: Language,
        text: String,
        switch_cost: i32,
    ) -> Option<()> {
        if text.len() > MAX_SURFACE_BYTES {
            return None;
        }
        if !text.is_empty() {
            self.lexemes.push(Lexeme {
                input,
                language,
                text,
                // 同范围、同语言的次选没有其它后续状态，首选以外的边不会胜出。
                rank: 0,
                switch_cost,
            });
        }
        Some(())
    }

    /// 把一个跨度的原始编码切成中文音节。双拼按当前方案先换成全拼再切，
    /// 逐跨度独立解析，避免夹在中间的英文词面把后续边界带偏。
    fn syllables(shuangpin: Option<&'static ShuangpinProfile>, raw: &str) -> Vec<String> {
        match shuangpin {
            None => cut_one_piece_min_segments(raw, true),
            Some(profile) => {
                let quanpin = normalize_input(raw, profile);
                cut_one_piece_min_segments(&quanpin, true)
            }
        }
    }

    /// 再长的跨度不可能切出允许的音节数，先按编码宽度排除，省掉逐跨度的转换与查询。
    fn may_be_chinese(shuangpin: Option<&'static ShuangpinProfile>, len: usize) -> bool {
        match shuangpin {
            // 全拼最长音节 `zhuang` 六字节。
            None => len <= MAX_CHINESE_SYLLABLES * 6,
            // 双拼一个音节固定两键，零声母一字节。
            Some(_) => len <= MAX_CHINESE_SYLLABLES * 2 + 1,
        }
    }

    fn query_span(
        &mut self,
        input: &str,
        cases: &str,
        range: Range<usize>,
    ) -> Option<()> {
        let raw = &input[range.clone()];
        let mut chinese_hit = false;
        if self.chinese.is_some() && Self::may_be_chinese(self.shuangpin, range.len()) {
            let syllables = Self::syllables(self.shuangpin, raw);
            if !syllables.is_empty() && syllables.len() <= MAX_CHINESE_SYLLABLES {
                let row = self
                    .chinese
                    .as_mut()
                    .and_then(|chinese| chinese.conversion_rows(&syllables, 1).into_iter().next());
                if let Some(row) = row {
                    chinese_hit = true;
                    self.push(range.clone(), Language::Chinese, row.value, 0)?;
                }
            }
        }
        if let Some(row) = self
            .english
            .as_ref()
            .and_then(|english| english.query_exact(raw))
        {
            // 词面大小写来自用户实际按键；库里没有大写写法时这一段就是全小写。
            let typed = &cases[range.clone()];
            let has_upper = typed.bytes().any(|byte| byte.is_ascii_uppercase());
            let all_upper = has_upper && !typed.bytes().any(|byte| byte.is_ascii_lowercase());
            let next_letter = input
                .as_bytes()
                .get(range.end)
                .is_some_and(u8::is_ascii_alphanumeric);
            let switch_cost = switch::cost(
                range.len(),
                chinese_hit,
                has_upper,
                all_upper,
                next_letter,
            );
            self.push(range.clone(), Language::English, row.word.to_string(), switch_cost)?;
        }
        if let Some(japanese) = self.japanese.as_mut().filter(|_| self.japanese_ready) {
            self.japanese_scheme.set_raw_input(raw, "");
            self.japanese_scheme
                .build_request_into(&mut self.japanese_request);
            let exact = japanese
                .whole_reading_lemma(&self.japanese_request)
                .is_some_and(|lemma| lemma.exact && lemma.morae >= 3);
            if exact {
                if let Some(path) = japanese
                    .whole_reading_best_path(&self.japanese_request)
                    .filter(|path| path.unknown_kana == 0)
                {
                    self.push(range, Language::Japanese, path.text, 0)?;
                }
            }
        }
        Some(())
    }

    fn rerank_chinese(&mut self, input: &str, conversion: &mut Conversion) {
        if self.chinese.is_none() {
            return;
        }
        let shuangpin = self.shuangpin;
        for segment in &mut conversion.segments {
            if segment.language != Language::Chinese {
                continue;
            }
            let syllables = Self::syllables(shuangpin, &input[segment.input.clone()]);
            let Some(chinese) = self.chinese.as_mut() else {
                return;
            };
            let spans = chinese.convert_pinned(&syllables, &[]);
            if spans.first().is_some_and(|span| span.start == 0)
                && spans.last().is_some_and(|span| span.end == syllables.len())
                && spans.windows(2).all(|pair| pair[0].end == pair[1].start)
            {
                segment.text = spans.into_iter().map(|span| span.word).collect();
            }
        }
    }
}

#[cfg(test)]
#[path = "dictionary_tests.rs"]
mod tests;

#[cfg(test)]
mod switch_tests {
    use super::switch;

    #[test]
    fn a_long_typed_word_is_cheaper_than_a_short_syllable_span() {
        let word = switch::cost(6, false, true, false, false);
        let syllable = switch::cost(2, true, false, false, true);
        assert!(word < 0, "带大写的 6 字母词应是负代价：{word}");
        assert!(syllable > 0, "能成汉语词的 2 字母片段应是正代价：{syllable}");
        assert!(word < syllable);
    }

    #[test]
    fn cost_stays_inside_the_clamped_range() {
        // logit 截断在 [-12, 3]，取负后代价落在 [-300, 1200]。
        assert!(switch::cost(96, false, true, true, false) >= -300);
        assert!(switch::cost(1, true, false, false, true) <= 1200);
    }

    #[test]
    fn a_span_that_is_also_a_chinese_word_costs_more() {
        let plain = switch::cost(4, false, true, false, false);
        let ambiguous = switch::cost(4, true, true, false, false);
        assert!(plain < ambiguous, "同长度下能成汉语词应当更贵");
    }
}
