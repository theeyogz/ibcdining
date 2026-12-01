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
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Selamat datang',
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.w600,
                fontFamily: 'Times New Roman',
                color: Color(0xFF2E3A34),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Ada cerita di setiap hidangan.',
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 28),

            const Text(
              'Artikel & promo',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Color(0xFF2E3A34),
              ),
            ),
            const SizedBox(height: 16),

            AnimatedBuilder(
              animation: artikel.articleStore,
              builder: (context, child) {
                final store = artikel.articleStore;
                final articles = store.publishedArticles;

                // Loading pertama kali
                if (store.isLoadingPublished && articles.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }

                // Error dan belum ada data
                if (store.publishedError != null && articles.isEmpty) {
                  return Padding(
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
                  );
                }

                if (articles.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Belum ada artikel atau promo tersedia.',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                  );
                }

                return Column(
                  children: articles.map((article) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 20),
                      child: ArticlePromoCard(data: article),
                    );
                  }).toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class ArticlePromoCard extends StatelessWidget {
  final artikel.ArticleData data;

  const ArticlePromoCard({super.key, required this.data});

  void _showDetail(BuildContext context) {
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
                  child: _image(height: 220),
                ),
                const SizedBox(height: 16),
                _categoryBadge(),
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

  Widget _categoryBadge() {
    final isPromo = data.category == 'Promo';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isPromo ? const Color(0xFFFFF1E0) : const Color(0xFFE8F1EC),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        data.category.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
          color: isPromo ? const Color(0xFFB45F06) : const Color(0xFF2E6B4F),
        ),
      ),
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
                _categoryBadge(),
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
                      onTap: () => _showDetail(context),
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