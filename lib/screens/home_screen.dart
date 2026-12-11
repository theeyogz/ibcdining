import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../screens/admin_artikel_screen.dart' as artikel;

// ==========================================
// HALAMAN HOME CUSTOMER
// ==========================================

class HomeView extends StatefulWidget {
  const HomeView({super.key});

  @override
  State<HomeView> createState() => _HomeViewState();
}

class _HomeViewState extends State<HomeView> {
  @override
  void initState() {
    super.initState();
    // Ambil artikel & promo berstatus Published dari Supabase
    artikel.articleStore.loadPublished();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: artikel.articleStore.loadPublished,
        child: AnimatedBuilder(
          animation: artikel.articleStore,
          builder: (context, child) {
            final store = artikel.articleStore;
            final allItems = store.publishedArticles;

            // Pisahkan antara data Promo dan Artikel
            final promos = allItems
                .where((item) => item.category.toLowerCase() == 'promo')
                .toList();
            final articles = allItems
                .where((item) => item.category.toLowerCase() != 'promo')
                .toList();

            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(vertical: 20),
              children: [
                // 1. HEADER SAPAAN
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Selamat datang',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w600,
                          fontFamily: 'Times New Roman',
                          color: Color(0xFF2E3A34),
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Ada cerita di setiap hidangan.',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // 2. KONDISI LOADING / ERROR / KOSONG
                if (store.isLoadingPublished && allItems.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (store.publishedError != null && allItems.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Text(
                          store.publishedError!,
                          style: const TextStyle(color: Colors.grey),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: store.loadPublished,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Coba Lagi'),
                        ),
                      ],
                    ),
                  )
                else if (allItems.isEmpty)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          'Belum ada artikel atau promo tersedia.',
                          style: TextStyle(color: Colors.grey),
                        ),
                      ),
                    )
                  else ...[
                      // 3. BAGIAN PROMO (HORIZONTAL CAROUSEL DI BAGIAN ATAS)
                      if (promos.isNotEmpty) ...[
                        PromoCarousel(promos: promos),
                        const SizedBox(height: 28),
                      ],

                      // 4. BAGIAN ARTIKEL (VERTIKAL DI BAGIAN BAWAH)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Artikel',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF2E3A34),
                              ),
                            ),
                            const SizedBox(height: 16),
                            if (articles.isEmpty)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 20),
                                child: Text(
                                  'Belum ada artikel tersedia.',
                                  style: TextStyle(color: Colors.grey),
                                ),
                              )
                            else
                              ...articles.map((article) {
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 20),
                                  child: ArticleCard(data: article),
                                );
                              }),
                          ],
                        ),
                      ),
                    ],
              ],
            );
          },
        ),
      ),
    );
  }
}

// ==========================================
// WIDGET CAROUSEL PROMO (BISA SLIDING HORIZONTAL DI MOUSE & TOUCH)
// ==========================================

class PromoCarousel extends StatefulWidget {
  final List<artikel.ArticleData> promos;

  const PromoCarousel({super.key, required this.promos});

  @override
  State<PromoCarousel> createState() => _PromoCarouselState();
}

class _PromoCarouselState extends State<PromoCarousel> {
  final PageController _pageController = PageController();
  int _currentIndex = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: SizedBox(
          height: 200,
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              // ScrollConfiguration agar bisa di-drag/sliding pakai mouse di Windows Desktop & touch di HP
              ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(
                  dragDevices: {
                    PointerDeviceKind.touch,
                    PointerDeviceKind.mouse,
                    PointerDeviceKind.trackpad,
                  },
                ),
                child: PageView.builder(
                  controller: _pageController,
                  physics: const BouncingScrollPhysics(),
                  itemCount: widget.promos.length,
                  onPageChanged: (index) {
                    setState(() {
                      _currentIndex = index;
                    });
                  },
                  itemBuilder: (context, index) {
                    final promo = widget.promos[index];
                    return GestureDetector(
                      onTap: () => showArticlePromoDetail(context, promo),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          // 1. LAYER GAMBAR LATAR
                          Image.network(
                            promo.image,
                            fit: BoxFit.cover,
                            loadingBuilder: (context, child, progress) {
                              if (progress == null) return child;
                              return Container(
                                color: const Color(0xFF2E3A34),
                                child: const Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                ),
                              );
                            },
                            errorBuilder: (context, error, stackTrace) {
                              return Container(
                                color: const Color(0xFF2E3A34),
                                child: const Icon(
                                  Icons.local_offer_outlined,
                                  size: 48,
                                  color: Colors.white54,
                                ),
                              );
                            },
                          ),

                          // 2. LAYER GRADASI GELAP (Agar teks promo terbaca tajam)
                          Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.centerLeft,
                                end: Alignment.centerRight,
                                colors: [
                                  const Color(0xFF1A241F).withValues(alpha: 0.92),
                                  const Color(0xFF1A241F).withValues(alpha: 0.65),
                                  Colors.black.withValues(alpha: 0.15),
                                ],
                                stops: const [0.0, 0.55, 1.0],
                              ),
                            ),
                          ),

                          // 3. LAYER AKSEN DEKORATIF LINGKARAN TIPIS DI POJOK
                          Positioned(
                            right: -30,
                            top: -30,
                            child: Container(
                              width: 130,
                              height: 130,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.amber.withValues(alpha: 0.25),
                                  width: 14,
                                ),
                              ),
                            ),
                          ),

                          // 4. LAYER KONTEN & EMBEL-EMBEL PROMOSI
                          Padding(
                            padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                // Badge Label "PROMO SPESIAL"
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE88D2A),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.local_offer_rounded,
                                        size: 12,
                                        color: Colors.white,
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        'PROMO SPESIAL',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 0.8,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 8),

                                // Judul Promo Besar & Tegas
                                SizedBox(
                                  width: MediaQuery.of(context).size.width * 0.62,
                                  child: Text(
                                    promo.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                      height: 1.2,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),

                                // Cuplikan Deskripsi Singkat
                                SizedBox(
                                  width: MediaQuery.of(context).size.width * 0.60,
                                  child: Text(
                                    promo.description,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.white.withValues(alpha: 0.85),
                                    ),
                                  ),
                                ),
                                const Spacer(),

                                // Tombol Mini "Lihat Penawaran ->"
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Lihat Penawaran',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF2E3A34),
                                        ),
                                      ),
                                      SizedBox(width: 4),
                                      Icon(
                                        Icons.arrow_forward_rounded,
                                        size: 13,
                                        color: Color(0xFF2E3A34),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),

              // 5. INDIKATOR TITIK (DOTS) DI TENGAH BAWAH CARD
              if (widget.promos.length > 1)
                Positioned(
                  bottom: 12,
                  left: 0,
                  right: 0,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(widget.promos.length, (index) {
                      final isActive = _currentIndex == index;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        height: 6,
                        width: isActive ? 18 : 6,
                        decoration: BoxDecoration(
                          color: isActive
                              ? const Color(0xFFE88D2A)
                              : Colors.white.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      );
                    }),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ==========================================
// WIDGET CARD ARTIKEL (VERTIKAL)
// ==========================================

class ArticleCard extends StatelessWidget {
  final artikel.ArticleData data;

  const ArticleCard({super.key, required this.data});

  Widget _image({required double height}) {
    return Image.network(
      data.image,
      height: height,
      width: double.infinity,
      fit: BoxFit.cover,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return Container(
          height: height,
          color: const Color(0xFFEFEFEF),
          child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
        );
      },
      errorBuilder: (context, error, stackTrace) {
        return Container(
          height: height,
          width: double.infinity,
          color: const Color(0xFFEFEFEF),
          child: Icon(
            Icons.image_not_supported_outlined,
            size: 48,
            color: Colors.grey.shade400,
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            child: _image(height: 180),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8F1EC),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    data.category.toUpperCase(),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                      color: Color(0xFF2E6B4F),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  data.title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1E1E1E),
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  data.description,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade700,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Material(
                    color: const Color(0xFF2E3A34),
                    borderRadius: BorderRadius.circular(30),
                    child: InkWell(
                      onTap: () => showArticlePromoDetail(context, data),
                      borderRadius: BorderRadius.circular(30),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'Lihat Detail',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white,
                              ),
                              child: const Icon(
                                Icons.arrow_forward_rounded,
                                size: 14,
                                color: Color(0xFF2E3A34),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ==========================================
// FUNGSI MODAL DETAIL (DIPAKAI PROMO & ARTIKEL)
// ==========================================

void showArticlePromoDetail(BuildContext context, artikel.ArticleData data) {
  final isPromo = data.category.toLowerCase() == 'promo';

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetContext) {
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.95,
        maxChildSize: 1.0,
        minChildSize: 0.5,
        builder: (context, controller) {
          return ListView(
            controller: controller,
            padding: EdgeInsets.fromLTRB(
              20,
              0,
              20,
              30 + MediaQuery.of(context).viewPadding.bottom,
            ),
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.network(
                  data.image,
                  height: 220,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) {
                    return Container(
                      height: 220,
                      width: double.infinity,
                      color: const Color(0xFFEFEFEF),
                      child: Icon(
                        Icons.image_not_supported_outlined,
                        size: 48,
                        color: Colors.grey.shade400,
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: isPromo
                        ? const Color(0xFFFFF1E0)
                        : const Color(0xFFE8F1EC),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    data.category.toUpperCase(),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.5,
                      color: isPromo
                          ? const Color(0xFFB45F06)
                          : const Color(0xFF2E6B4F),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                data.title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1E1E1E),
                  height: 1.3,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                data.description,
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.grey.shade800,
                  height: 1.6,
                ),
              ),
            ],
          );
        },
      );
    },
  );
}