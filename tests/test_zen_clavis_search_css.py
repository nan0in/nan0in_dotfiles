"""Match search CSS against native URLbar markup, not just valid CSS syntax."""
from pathlib import Path
import unittest
from xml.etree import ElementTree

try:
    import cssselect2
    import tinycss2
except ImportError:
    cssselect2 = tinycss2 = None


ROOT = Path(__file__).resolve().parents[1]
CSS = ROOT / "config/.config/zen-clavis/userChrome.css"


@unittest.skipIf(cssselect2 is None, "Run with uv --with cssselect2 --with tinycss2")
class SearchSelectorTests(unittest.TestCase):
    def matched_properties(self, attributes, in_toolbox=True):
        # UrlbarInputBase.mjs in installed Firefox 158: class, NO background ID.
        host = f'<hbox id="urlbar" {attributes}><div class="urlbar-background"/></hbox>'
        if in_toolbox:
            host = f'<toolbox id="navigator-toolbox">{host}</toolbox>'
        tree = cssselect2.ElementWrapper.from_xml_root(ElementTree.fromstring(f'<window>{host}</window>'))
        target = next(node for node in tree.iter_subtree()
                      if node.etree_element.get("class") == "urlbar-background")
        props = {}
        for rule in tinycss2.parse_stylesheet(CSS.read_text(), skip_comments=True, skip_whitespace=True):
            # Only unconditional rules: a match in forced-colors is not enough.
            if rule.type != "qualified-rule":
                continue
            selectors = cssselect2.compile_selector_list(tinycss2.serialize(rule.prelude))
            if not any(s.pseudo_element is None and s.test(target) for s in selectors):
                continue
            for declaration in tinycss2.parse_declaration_list(rule.content, skip_comments=True, skip_whitespace=True):
                if declaration.type == "declaration":
                    props[declaration.name] = tinycss2.serialize(declaration.value).strip()
        return props

    def test_popup_background_is_styled_in_every_native_popup_state(self):
        for state in ('breakout-extend="true"', 'open="true"', 'zen-floating-urlbar="true"'):
            for in_toolbox in (True, False):
                with self.subTest(state=state, in_toolbox=in_toolbox):
                    props = self.matched_properties(state, in_toolbox)
                    self.assertIn("--clavis-search-fill", props["background"])
                    self.assertIn("blur(28px)", props["backdrop-filter"])
                    self.assertEqual(props["border-radius"], "18px")

    def test_collapsed_sidebar_address_field_is_a_separate_card(self):
        props = self.matched_properties("")
        self.assertEqual(props["border-radius"], "12px")
        self.assertNotIn("backdrop-filter", props)

    def test_focus_border_matches_real_background(self):
        props = self.matched_properties('breakout-extend="true" focused="true"')
        self.assertIn("--clavis-primary", props["border-color"])

    def test_old_nonexistent_background_id_is_not_used(self):
        self.assertNotIn("#urlbar-background", CSS.read_text())


if __name__ == "__main__":
    unittest.main()
