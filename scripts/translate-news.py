"""
翻译 news.json 中的英文摘要为中文。
用法: python translate-news.py <news.json 路径>
"""
import json, sys, re, time
from deep_translator import GoogleTranslator

def translate_text(text: str) -> str:
    """将英文文本翻译为中文，失败时返回原文"""
    if not text or not text.strip():
        return ""
    try:
        result = GoogleTranslator(source="en", target="zh-CN").translate(text)
        if result:
            return result
    except Exception as e:
        print(f"  [翻译失败] {e}")
        time.sleep(2)
        try:
            result = GoogleTranslator(source="auto", target="zh-CN").translate(text[:500])
            if result:
                return result
        except Exception:
            pass
    return text

def generate_brief_summary(title_en: str, summary_en: str) -> str:
    """基于英文标题和摘要生成中文简介"""
    # 如果有英文摘要：翻译摘要
    if summary_en and len(summary_en.strip()) > 20:
        cn = translate_text(summary_en)
        if cn:
            return cn

    # 只有标题：翻译标题作为摘要
    if title_en:
        cn = translate_text(title_en)
        if cn:
            return cn

    return ""

def main():
    if len(sys.argv) < 2:
        print("用法: python translate-news.py <news.json路径>")
        sys.exit(1)

    path = sys.argv[1]
    with open(path, "r", encoding="utf-8") as f:
        data = json.load(f)

    items = data.get("items", [])
    total = len(items)
    new_count = 0

    print(f"共 {total} 条资讯，开始翻译中文摘要...")

    for idx, item in enumerate(items):
        # 跳过已有中文摘要的条目
        if item.get("summaryCn") and len(item["summaryCn"].strip()) > 10:
            print(f"  [{idx+1}/{total}] 已有中文摘要，跳过")
            continue

        title = item.get("title", "")
        summary = item.get("summary", "")

        cn = generate_brief_summary(title, summary)
        item["summaryCn"] = cn

        if cn:
            new_count += 1
            preview = cn[:60] + ("..." if len(cn) > 60 else "")
            print(f"  [{idx+1}/{total}] {preview}")
        else:
            print(f"  [{idx+1}/{total}] (无摘要)")

        # 避免请求过快
        if idx > 0 and idx % 8 == 0:
            time.sleep(3)

    data["items"] = items
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)

    print(f"完成！新增/更新 {new_count} 条中文摘要 -> {path}")

if __name__ == "__main__":
    main()
