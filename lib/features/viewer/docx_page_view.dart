import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../services/docx_rich.dart';
import 'docx_pagination.dart';
import 'docx_rich_view.dart';

/// WPS-grade Word page view (v1.9.0): white A4 sheets with the
/// document's real margins on the obsidian background, faithful
/// alignment/spacing/figures/tables, pinch-to-zoom with pan,
/// double-tap to fit, and a page indicator.
class DocxPageView extends StatefulWidget {
  final RichDoc doc;
  const DocxPageView({super.key, required this.doc});

  @override
  State<DocxPageView> createState() => _DocxPageViewState();
}

class _DocxPageViewState extends State<DocxPageView>
    with SingleTickerProviderStateMixin {
  List<DocPage>? _pages;
  final _scrollController = ScrollController();
  final _transformController = TransformationController();
  late final AnimationController _zoomAnim;
  Animation<Matrix4>? _zoomTween;
  int _currentPage = 1;
  double _scale = 1;
  double _pagePxHeight = 1;
  static const _pageGap = 18.0;
  static const _topPad = 18.0;

  @override
  void initState() {
    super.initState();
    _zoomAnim =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 240),
        )..addListener(() {
          final tween = _zoomTween;
          if (tween != null) _transformController.value = tween.value;
        });
    _scrollController.addListener(_onScroll);
    _transformController.addListener(_onTransform);
    _prepare();
  }

  @override
  void didUpdateWidget(DocxPageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.doc, widget.doc)) _prepare();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _transformController.dispose();
    _zoomAnim.dispose();
    super.dispose();
  }

  /// Resolve intrinsic sizes for images without an authored
  /// extent, then paginate.
  Future<void> _prepare() async {
    final sizes = <DocImage, ui.Size>{};
    for (final block in widget.doc.blocks) {
      if (block is DocImage && block.widthPt == null) {
        try {
          final codec = await ui.instantiateImageCodec(block.bytes);
          final frame = await codec.getNextFrame();
          sizes[block] = ui.Size(
            frame.image.width.toDouble(),
            frame.image.height.toDouble(),
          );
          frame.image.dispose();
          codec.dispose();
        } catch (_) {
          // Undecodable picture: pagination falls back to 4:3 and
          // the renderer shows its honest placeholder.
        }
      }
    }
    if (!mounted) return;
    setState(() => _pages = paginateDoc(widget.doc, imageSizes: sizes));
  }

  void _onScroll() {
    final pages = _pages;
    if (pages == null || pages.isEmpty) return;
    final offset = _scrollController.offset;
    final index =
        ((offset - _topPad + _pagePxHeight / 2) / (_pagePxHeight + _pageGap))
            .floor()
            .clamp(0, pages.length - 1);
    if (index + 1 != _currentPage) {
      setState(() => _currentPage = index + 1);
    }
  }

  void _onTransform() {
    final scale = _transformController.value.getMaxScaleOnAxis();
    if ((scale - _scale).abs() > 0.01) {
      setState(() => _scale = scale);
    }
  }

  void _onDoubleTap(TapDownDetails details) {
    final target = _scale > 1.05
        ? Matrix4.identity()
        : (Matrix4.identity()
            ..translateByDouble(
              -details.localPosition.dx,
              -details.localPosition.dy,
              0,
              1,
            )
            ..scaleByDouble(2, 2, 2, 1)
            ..translateByDouble(
              details.localPosition.dx / 2,
              details.localPosition.dy / 2,
              0,
              1,
            ));
    _zoomTween = Matrix4Tween(
      begin: _transformController.value,
      end: target,
    ).animate(CurvedAnimation(parent: _zoomAnim, curve: Curves.easeOut));
    _zoomAnim.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final pages = _pages;
    if (pages == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final section = widget.doc.section;
    return LayoutBuilder(
      builder: (context, constraints) {
        final pagePxWidth = (constraints.maxWidth - 24).clamp(200.0, 860.0);
        final scale = pagePxWidth / section.pageWidthPt;
        _pagePxHeight = section.pageHeightPt * scale;
        final zoomed = _scale > 1.05;
        return Stack(
          children: [
            Container(
              color: const Color(0xFF23252D),
              child: GestureDetector(
                onDoubleTapDown: _onDoubleTap,
                onDoubleTap: () {},
                child: InteractiveViewer(
                  transformationController: _transformController,
                  minScale: 1,
                  maxScale: 4,
                  // One finger scrolls pages at fit width; when
                  // zoomed, one finger pans the page.
                  panEnabled: zoomed,
                  scaleEnabled: true,
                  child: SingleChildScrollView(
                    controller: _scrollController,
                    physics: zoomed
                        ? const NeverScrollableScrollPhysics()
                        : const ClampingScrollPhysics(),
                    child: Column(
                      children: [
                        const SizedBox(height: _topPad),
                        for (var i = 0; i < pages.length; i++) ...[
                          Center(
                            child: _PageSheet(
                              page: pages[i],
                              section: section,
                              pxWidth: pagePxWidth,
                              pxHeight: _pagePxHeight,
                            ),
                          ),
                          const SizedBox(height: _pageGap),
                        ],
                        const Padding(
                          padding: EdgeInsets.fromLTRB(28, 2, 28, 30),
                          child: Text(
                            'Page view — layout follows the document. '
                            'Fonts substitute where the original is not '
                            'on this phone.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Color(0xFF9A978C),
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 16,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.obsidian.withValues(alpha: 0.88),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppTheme.gold.withValues(alpha: 0.55),
                    ),
                  ),
                  child: Text(
                    'Page $_currentPage of ${pages.length}',
                    style: const TextStyle(
                      color: AppTheme.champagne,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PageSheet extends StatelessWidget {
  final DocPage page;
  final DocSection section;
  final double pxWidth;
  final double pxHeight;

  const _PageSheet({
    required this.page,
    required this.section,
    required this.pxWidth,
    required this.pxHeight,
  });

  @override
  Widget build(BuildContext context) {
    final scale = pxWidth / section.pageWidthPt;
    return Container(
      width: pxWidth,
      height: pxHeight,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(3),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: ClipRect(
        // Layout the sheet at true document points, then scale to
        // screen pixels. OverflowBox stops the px-sized container
        // from clamping the pt-sized content.
        child: OverflowBox(
          minWidth: section.pageWidthPt,
          maxWidth: section.pageWidthPt,
          minHeight: section.pageHeightPt,
          maxHeight: section.pageHeightPt,
          alignment: Alignment.topLeft,
          child: Transform.scale(
            scale: scale,
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: section.pageWidthPt,
              height: section.pageHeightPt,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  section.marginLeftPt,
                  section.marginTopPt,
                  section.marginRightPt,
                  section.marginBottomPt,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final fragment in page.fragments)
                      _FragmentView(fragment: fragment),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FragmentView extends StatelessWidget {
  final PageFragment fragment;
  const _FragmentView({required this.fragment});

  @override
  Widget build(BuildContext context) {
    return switch (fragment) {
      ParaFragment f => _para(f),
      TableFragment f => _table(f),
      ImageFragment f => _image(f),
    };
  }

  Widget _para(ParaFragment f) {
    final p = f.para;
    final text = RichText(
      textAlign: docTextAlign(p.align),
      text: paragraphSpan(p, firstFragment: f.isFirst),
    );
    Widget body;
    if (p.list != null) {
      final marker = p.list == DocList.bullet ? '•' : '${f.orderedIndex}.';
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 22,
            child: Text(
              marker,
              style: TextStyle(
                fontSize: p.runs.firstOrNull?.sizePt ?? 11,
                height: p.lineSpacing,
                color: AppTheme.obsidian,
              ),
            ),
          ),
          Expanded(child: text),
        ],
      );
    } else {
      body = text;
    }
    return Padding(
      padding: EdgeInsets.only(
        top: f.appliedSpaceBeforePt,
        bottom: f.isLast ? p.spaceAfterPt : 0,
        left: p.indentLeftPt + (p.list == null ? 0 : 18.0 + p.listLevel * 18),
      ),
      child: body,
    );
  }

  Widget _table(TableFragment f) {
    final table = f.table;
    final columns = table.rows
        .map((r) => r.length)
        .fold(0, (a, b) => a > b ? a : b);
    return Table(
      border: TableBorder.all(color: const Color(0xFFB8B2A4), width: 0.6),
      defaultVerticalAlignment: TableCellVerticalAlignment.top,
      children: [
        for (var r = f.startRow; r < f.endRow; r++)
          TableRow(
            decoration: r == 0
                ? const BoxDecoration(color: Color(0xFFF0E9DA))
                : null,
            children: [
              for (var c = 0; c < columns; c++)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  child: c < table.rows[r].length
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final para in table.rows[r][c])
                              Padding(
                                padding: EdgeInsets.only(
                                  top: para.spaceBeforePt,
                                  bottom: para.spaceAfterPt,
                                ),
                                child: RichText(
                                  textAlign: docTextAlign(para.align),
                                  text: paragraphSpan(para),
                                ),
                              ),
                          ],
                        )
                      : const SizedBox.shrink(),
                ),
            ],
          ),
      ],
    );
  }

  Widget _image(ImageFragment f) {
    final alignment = switch (f.image.align) {
      DocAlign.center => Alignment.center,
      DocAlign.right => Alignment.centerRight,
      _ => Alignment.centerLeft,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Align(
        alignment: alignment,
        child: Image.memory(
          f.image.bytes,
          width: f.widthPt,
          height: f.heightPt - 6,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => SizedBox(
            width: f.widthPt,
            height: f.heightPt - 6,
            child: const Center(
              child: Text(
                'Picture could not be displayed.',
                style: TextStyle(color: AppTheme.mutedText, fontSize: 11),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
