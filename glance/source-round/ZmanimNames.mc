import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Hebrew row names for the zmanim list, keyed like Zmanim.KEYS. Never abbreviated unless the
// full name cannot fit at any size: font steps down first, then the shorter form.
module ZmanimNames {

    const NAME_MAX = 209;   // widest name (px) at 390 px, between the time and the right margin
    const SIZES = [28, 26, 24];

    const FULL = [
        Rez.Strings.Zm_ALOT,
        Rez.Strings.Zm_MISHEYAKIR,
        Rez.Strings.Zm_NETZ,
        Rez.Strings.Zm_SOF_SHMA_MGA,
        Rez.Strings.Zm_SOF_SHMA_GRA,
        Rez.Strings.Zm_SOF_TFILA,
        Rez.Strings.Zm_CHATZOT,
        Rez.Strings.Zm_MINCHA_GEDOLA,
        Rez.Strings.Zm_MINCHA_KETANA,
        Rez.Strings.Zm_PLAG_HALACHA_BERURA,
        Rez.Strings.Zm_PLAG_YALKUT_YOSEF,
        Rez.Strings.Zm_PLAG_GRA,
        Rez.Strings.Zm_CANDLE_LIGHTING,
        Rez.Strings.Zm_CANDLE_LIGHTING_NOT_BEFORE,
        Rez.Strings.Zm_SHKIA,
        Rez.Strings.Zm_TZEIT,
        Rez.Strings.Zm_TZEIT_LECHUMRA,
        Rez.Strings.Zm_SHABBAT_ENDS,
        Rez.Strings.Zm_YOM_TOV_ENDS,
        Rez.Strings.Zm_SHABBAT_YOM_TOV_ENDS,
        Rez.Strings.Zm_CHATZOT_HALAYLA
    ] as Array<ResourceId>;

    // Only five keys have a shorter form; SHORT_KEYS lists their key indexes, in SHORT order.
    const SHORT_KEYS = [3, 4, 9, 10, 16] as Array<Number>;
    const SHORT = [
        Rez.Strings.ZmShort_SOF_SHMA_MGA,
        Rez.Strings.ZmShort_SOF_SHMA_GRA,
        Rez.Strings.ZmShort_PLAG_HALACHA_BERURA,
        Rez.Strings.ZmShort_PLAG_YALKUT_YOSEF,
        Rez.Strings.ZmShort_TZEIT_LECHUMRA
    ] as Array<ResourceId>;

    function full(idx as Number) as String {
        return WatchUi.loadResource(FULL[idx]) as String;
    }

    function short(idx as Number) as String? {
        for (var i = 0; i < SHORT_KEYS.size(); i++) {
            if (SHORT_KEYS[i] == idx) { return WatchUi.loadResource(SHORT[i]) as String; }
        }
        return null;
    }

    // [text, font] for the first option (full at 28/26/24, then short at 28/26/24) that fits.
    function fit(dc as Dc, idx as Number, bold as Boolean, width as Number) as Array {
        var face = bold ? RoundText.BOLD : RoundText.REGULAR;
        var max = NAME_MAX * width / 390;
        var texts = [full(idx)] as Array<String>;
        var s = short(idx);
        if (s != null) { texts.add(s); }
        var text = texts[0];
        var font = RoundText.font(face, SIZES[0], width);
        for (var t = 0; t < texts.size(); t++) {
            for (var i = 0; i < SIZES.size(); i++) {
                text = texts[t];
                font = RoundText.font(face, SIZES[i], width);
                if (dc.getTextWidthInPixels(text, font) <= max) { return [text, font]; }
            }
        }
        return [text, font];
    }
}
