/// Normalised pad and shell actions sent to a connected Caskade instance.
///
/// Action names mirror `crates/caskade-input` so the desktop/console shell can
/// feed them straight into its `InputService` action dispatcher.
enum PadAction {
  navUp('nav.up', 'Up'),
  navDown('nav.down', 'Down'),
  navLeft('nav.left', 'Left'),
  navRight('nav.right', 'Right'),
  confirm('confirm', 'Select (A)'),
  back('back', 'Back (B)'),
  quickLook('details', 'Quick look (X)'),
  search('search', 'Search (Y)'),
  menu('menu', 'Menu (Start)'),
  view('view', 'View (Select)'),
  tabPrev('tab.prev', 'Previous tab (LB)'),
  tabNext('tab.next', 'Next tab (RB)'),
  pagePrev('page.prev', 'Page up (LT)'),
  pageNext('page.next', 'Page down (RT)'),
  guide('guide', 'Guide');

  const PadAction(this.wireName, this.label);

  /// Identifier on the `caskade/sync/1` companion control wire protocol.
  final String wireName;
  final String label;
}

/// Top-level views the companion can jump the connected Caskade window to.
enum RemoteView {
  home('/', 'Home'),
  library('/library', 'Library'),
  collections('/collections', 'Collections'),
  store('/store', 'Store'),
  settings('/settings', 'Settings');

  const RemoteView(this.route, this.label);
  final String route;
  final String label;
}
