import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../home/home.dart';
import '../state/setting_state.dart';
import '../util/extension_helper.dart';
import '../util/pageroute.dart';
import 'firstpage.dart';
import 'fourthpage.dart';
import 'secondpage.dart';
import 'thirdpage.dart';

enum Goto { home, settings }

class SlideIntro extends StatefulWidget {
  final Goto? goto;
  const SlideIntro({this.goto, super.key});

  @override
  State<SlideIntro> createState() => _SlideIntroState();
}

class _SlideIntroState extends State<SlideIntro> {
  static const int _pageCount = 4;
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _finishIntro() {
    if (widget.goto == Goto.home) {
      Provider.of<SettingState>(context, listen: false).saveShowIntro(1);
      Navigator.pushReplacement(context, SlideLeftRoute(page: Home()));
    } else if (widget.goto == Goto.settings) {
      Navigator.pop(context);
    }
  }

  void _goToPage(int index) {
    final target = index.clamp(0, _pageCount - 1);
    _pageController.animateToPage(
      target,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  Widget _indicatorDot(int index, double page) {
    final distance = (page - index).abs().clamp(0.0, 1.0);
    final width = 8.0 + 16.0 * (1.0 - distance);
    final opacity = 0.4 + 0.6 * (1.0 - distance);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _goToPage(index),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        child: Container(
          height: 8,
          width: width,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: opacity),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFF0F766E),
        body: Stack(
          children: <Widget>[
            PageView(
              physics: const PageScrollPhysics(),
              controller: _pageController,
              scrollDirection: Axis.horizontal,
              children: const <Widget>[
                FirstPage(),
                SecondPage(),
                ThirdPage(),
                FourthPage(),
              ],
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                top: false,
                child: AnimatedBuilder(
                  animation: _pageController,
                  builder: (context, _) {
                    final page = _pageController.hasClients
                        ? (_pageController.page ?? 0.0)
                        : 0.0;
                    final isLastPage = page >= _pageCount - 1.5;
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                      child: Row(
                        children: <Widget>[
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var i = 0; i < _pageCount; i++)
                                _indicatorDot(i, page),
                            ],
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (!isLastPage) ...[
                                      TextButton(
                                        onPressed: _finishIntro,
                                        style: TextButton.styleFrom(
                                          foregroundColor: Colors.white
                                              .withValues(alpha: 0.9),
                                          minimumSize: Size.zero,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 10,
                                          ),
                                        ),
                                        child: const Text(
                                          'Skip',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w500,
                                            fontSize: 15,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                    ],
                                    Material(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(24),
                                      elevation: 2,
                                      clipBehavior: Clip.antiAlias,
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(24),
                                        onTap: isLastPage
                                            ? _finishIntro
                                            : () => _goToPage(
                                                ((_pageController.hasClients
                                                                ? _pageController
                                                                      .page
                                                                : 0.0) ??
                                                            0.0)
                                                        .round() +
                                                    1,
                                              ),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 20,
                                            vertical: 10,
                                          ),
                                          child: Text(
                                            isLastPage
                                                ? context.s.done
                                                : context.s.next,
                                            style: const TextStyle(
                                              color: Color(0xFF0F172A),
                                              fontWeight: FontWeight.w600,
                                              fontSize: 15,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
