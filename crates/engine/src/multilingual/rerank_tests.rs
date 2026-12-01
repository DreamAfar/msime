//! 混输中文段重排的回归测试：中文段拼整句时复用 26 键全拼的句子打分器（`beam_model`）。
//!
//! 真机上「给你留言→赏给逆流演」「流水线又→流水现有」这类混输中文组词错误，根因是
//! `rerank_chinese` 走 `convert_pinned` 时只有词频和 n 元表，没有挂句子打分器。n 元表
//! 来自 zhwiki 语料（`MIN_COUNT` 阈值裁剪），口语化搭配（「你→留」「留→言」）往往不在表里，
//! 纯词频下只能贪心出「流」「演」。挂上 `beam_model`（`QueryRequest::sentence_scorer`，iOS
//! 的「增强」逐键打分器会提供它）后，束搜索里每一列都让模型给前缀打分，正确的整句不会被
//! 半路剪掉。这里用「只有单字、无整词、无 bigram」的最小 fixture 隔离出 beam_model 的作用。

use super::*;
use crate::assets;
use crate::quanpin::fixture::Fixture;
use crate::quanpin::QuanpinEngine;
use rusqlite::Connection;

/// 构造一个「贪心词频给错词、只有整句打分器能给对词」的中文 fixture，另建英文表供混输。
///
/// 输入 `geiniliuyan` 切出四个音节 gei/ni/liu/yan。词库里**只有单字、没有整词**，也不写
/// bigram 表，所以整段解码不能靠 `phrase_length_bonus`（整词奖励）或 n 元表选对：
/// - 纯词频按「给(5000) 你(5000) 流(6000) 演(5000)」贪心 →「给你流演」。
/// - 只有挂上句子打分器、把「给你留言」的前缀逐字抬高，才能组出「给你留言」。
fn single_character_only_fixture() -> Fixture {
    let fixture = Fixture::new();
    fixture
        .insert("gei", "给", 5000)
        .insert("ni", "你", 5000)
        .insert("ni", "尼", 3000)
        .insert("liu", "流", 6000)
        .insert("liu", "留", 4000)
        .insert("yan", "演", 5000)
        .insert("yan", "言", 3000);
    let english = fixture.paths.dictionary(assets::ENGLISH_DICTIONARY);
    crate::ensure_english_schema(&english).unwrap();
    Connection::open(english)
        .unwrap()
        .execute_batch("INSERT INTO english_words VALUES('love','love',100);")
        .unwrap();
    fixture
}

/// 只认「给你留言」这句的打分器：它的前缀每字 -1，别的每字 -6。模拟 iOS 挂上的逐键
/// 打分器对口语化搭配的偏好——它不知道词典里哪几个字更常见，只看整句像不像话。
struct PrefersGiveYouMessage;

impl crate::ordering::SentenceScorer for PrefersGiveYouMessage {
    fn log_probabilities(&self, _context: &str, candidates: &[&str]) -> Vec<f32> {
        candidates
            .iter()
            .map(|text| if "给你留言".starts_with(text) { -1.0 } else { -6.0 })
            .collect()
    }
}

/// 没有句子打分器时，`convert_pinned` 只有词频（无 bigram、无整词），贪心组错。
#[test]
fn a_mixed_chinese_span_without_a_scorer_falls_back_to_frequency() {
    let fixture = single_character_only_fixture();
    let mut engine = QuanpinEngine::new(&fixture.paths);
    let syllables = ["gei", "ni", "liu", "yan"].map(str::to_owned);
    let spans = engine.convert_pinned(&syllables, &[]);
    let words: String = spans.iter().map(|span| span.word.as_str()).collect();
    assert_eq!(
        words, "给你流演",
        "无打分器时应回到纯词频贪心，实际 {words}"
    );
}

/// 挂上句子打分器后，束搜索里每一列都让它给前缀打分，口语化搭配被抬成首选。
#[test]
fn a_mixed_chinese_span_uses_the_sentence_scorer_to_form_phrases() {
    let fixture = single_character_only_fixture();
    let mut engine = QuanpinEngine::new(&fixture.paths);
    engine.set_sentence_scorer(&crate::ordering::SentenceScorerHandle(Some(std::sync::Arc::new(
        PrefersGiveYouMessage,
    ))));
    engine.set_rescoring_context("");
    let syllables = ["gei", "ni", "liu", "yan"].map(str::to_owned);
    let spans = engine.convert_pinned(&syllables, &[]);
    let words: String = spans.iter().map(|span| span.word.as_str()).collect();
    assert_eq!(
        words, "给你留言",
        "句子打分器应把「给你留言」抬成首选，实际 {words}"
    );
}

/// 双拼混输走同一条重排路径：小鹤 `gwnilqyj` + 英文 `love`，中文段仍应被整段重解码。
#[test]
fn a_shuangpin_mixed_chinese_span_uses_the_sentence_scorer() {
    let fixture = single_character_only_fixture();
    let profile = crate::shuangpin::profile::profile(crate::ShuangpinProfileKind::Xiaohe).unwrap();
    let keys = "gwnilqyjlove";
    let mut composer =
        DictionaryComposer::new(&fixture.paths, &[Language::Chinese, Language::English]);
    // 混输路径的 scorer 由会话透传；这里走公开的 set_chinese_rerank 挂上打分器与语境。
    composer.set_chinese_rerank(
        &crate::types::SentenceAssociationOptions::default(),
        &crate::ordering::SentenceScorerHandle(Some(std::sync::Arc::new(
            PrefersGiveYouMessage,
        ))),
        "",
    );
    let converted = composer
        .convert_with_cases(keys, keys, Some(profile))
        .expect("双拼混输应能转换");
    let text: String = converted.segments.iter().map(|s| s.text.as_str()).collect();
    assert_eq!(
        text, "给你留言love",
        "双拼下混输中文段应被整段重解码修正，实际 {text}"
    );
}
