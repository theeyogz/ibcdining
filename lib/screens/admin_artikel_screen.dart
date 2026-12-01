import 'package:flutter/material.dart';
import '../services/supabase_service.dart';

// ======================================================
// MODEL ARTIKEL DAN PROMO (tabel `artikel_promo`)
// ======================================================

enum ArticleStatus {
  draft,
  published,
}

class ArticleData {
  final int id; // id_artikel
  String title; // judul
  String description; // deskripsi
  String image; // gambar_url
  String category; // kategori: 'Artikel' | 'Promo'
  ArticleStatus status; // status: 'Draft' | 'Published'
  DateTime? createdAt;

  ArticleData({
    required this.id,
    required this.title,
    required this.description,
    required this.image,
    required this.category,
    this.status = ArticleStatus.draft,
    this.createdAt,
  });

  /// Dari row Supabase -> model
  factory ArticleData.fromMap(Map<String, dynamic> map) {
    return ArticleData(
      id: (map['id_artikel'] as num).toInt(),
      title: map['judul']?.toString() ?? '',
      description: map['deskripsi']?.toString() ?? '',
      image: map['gambar_url']?.toString() ?? '',
      category: map['kategori']?.toString() ?? 'Artikel',
      status: map['status'] == 'Published'
          ? ArticleStatus.published
          : ArticleStatus.draft,
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? ''),
    );
  }

  /// Nilai status sesuai CHECK constraint di database
  String get statusValue =>
      status == ArticleStatus.published ? 'Published' : 'Draft';
}

// ======================================================
// STORE ARTIKEL (terhubung ke Supabase)
// ======================================================

class ArticleStore extends ChangeNotifier {
  // Daftar untuk admin (Draft + Published)
  final List<ArticleData> _articles = [];
  // Daftar untuk pelanggan (hanya Published)
  final List<ArticleData> _published = [];

  bool _isLoadingAdmin = false;
  bool _isLoadingPublished = false;
  String? _adminError;
  String? _publishedError;

  List<ArticleData> get articles => List.unmodifiable(_articles);
  List<ArticleData> get publishedArticles => List.unmodifiable(_published);

  bool get isLoadingAdmin => _isLoadingAdmin;
  bool get isLoadingPublished => _isLoadingPublished;
  String? get adminError => _adminError;
  String? get publishedError => _publishedError;

  // ---------- READ ----------

  /// Admin: ambil semua konten (Draft & Published)
  Future<void> loadAll() async {
    _isLoadingAdmin = true;
    _adminError = null;
    notifyListeners();

    try {
      final rows = await SupabaseService.fetchArtikelPromo();
      _articles
        ..clear()
        ..addAll(rows.map(ArticleData.fromMap));
    } catch (e) {
      _adminError = 'Gagal memuat data. Periksa koneksi lalu coba lagi.';
      debugPrint('[ArticleStore] loadAll error: $e');
    } finally {
      _isLoadingAdmin = false;
      notifyListeners();
    }
  }

  /// Pelanggan: ambil konten yang berstatus Published saja
  Future<void> loadPublished() async {
    _isLoadingPublished = true;
    _publishedError = null;
    notifyListeners();

    try {
      final rows =
      await SupabaseService.fetchArtikelPromo(publishedOnly: true);
      _published
        ..clear()
        ..addAll(rows.map(ArticleData.fromMap));
    } catch (e) {
      _publishedError = 'Gagal memuat artikel & promo.';
      debugPrint('[ArticleStore] loadPublished error: $e');
    } finally {
      _isLoadingPublished = false;
      notifyListeners();
    }
  }

  // ---------- CREATE / UPDATE / DELETE ----------
  // Semua method ini melempar exception jika gagal,
  // supaya UI bisa menampilkan pesan error.

  Future<void> addArticle({
    required String title,
    required String description,
    required String image,
    required String category,
    required ArticleStatus status,
  }) async {
    final row = await SupabaseService.insertArtikelPromo(
      judul: title,
      deskripsi: description,
      gambarUrl: image,
      kategori: category,
      status: status == ArticleStatus.published ? 'Published' : 'Draft',
    );
    _articles.insert(0, ArticleData.fromMap(row));
    notifyListeners();
  }

  Future<void> updateArticle(ArticleData updated) async {
    final row = await SupabaseService.updateArtikelPromo(
      idArtikel: updated.id,
      judul: updated.title,
      deskripsi: updated.description,
      gambarUrl: updated.image,
      kategori: updated.category,
      status: updated.statusValue,
    );

    final index = _articles.indexWhere((item) => item.id == updated.id);
    if (index != -1) {
      _articles[index] = ArticleData.fromMap(row);
      notifyListeners();
    }
  }

  Future<void> deleteArticle(int id) async {
    await SupabaseService.deleteArtikelPromo(id);
    _articles.removeWhere((item) => item.id == id);
    _published.removeWhere((item) => item.id == id);
    notifyListeners();
  }

  Future<void> toggleStatus(ArticleData article) async {
    final newStatus = article.status == ArticleStatus.published
        ? ArticleStatus.draft
        : ArticleStatus.published;

    await updateArticle(
      ArticleData(
        id: article.id,
        title: article.title,
        description: article.description,
        image: article.image,
        category: article.category,
        status: newStatus,
        createdAt: article.createdAt,
      ),
    );
  }
}

// Gunakan instance yang sama di halaman admin dan user.
final ArticleStore articleStore = ArticleStore();

// ======================================================
// HALAMAN ADMIN ARTIKEL & PROMO
// ======================================================

class AdminArtikelPage extends StatefulWidget {
  const AdminArtikelPage({super.key});

  @override
  State<AdminArtikelPage> createState() => _AdminArtikelPageState();
}

class _AdminArtikelPageState extends State<AdminArtikelPage> {
  String selectedFilter = 'Semua';

  @override
  void initState() {
    super.initState();
    articleStore.loadAll();
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade700 : null,
      ),
    );
  }

  String _errorText(Object e) {
    final msg = e.toString().replaceFirst('Exception: ', '');
    // 42501 = RLS menolak akses (policy belum ditambahkan)
    if (msg.contains('42501') || msg.toLowerCase().contains('row-level security')) {
      return 'Akses ditolak oleh Supabase (RLS). Pastikan policy admin sudah dibuat.';
    }
    return 'Terjadi kesalahan: $msg';
  }

  Future<void> _toggleStatus(ArticleData article) async {
    try {
      await articleStore.toggleStatus(article);
      _showSnack(
        article.status == ArticleStatus.published
            ? 'Konten dijadikan Draft.'
            : 'Konten berhasil dipublikasikan.',
      );
    } catch (e) {
      _showSnack(_errorText(e), isError: true);
    }
  }

  List<ArticleData> get filteredArticles {
    if (selectedFilter == 'Artikel') {
      return articleStore.articles
          .where((item) => item.category == 'Artikel')
          .toList();
    }

    if (selectedFilter == 'Promo') {
      return articleStore.articles
          .where((item) => item.category == 'Promo')
          .toList();
    }

    return articleStore.articles;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: articleStore,
      builder: (context, child) {
        final articles = filteredArticles;

        return Scaffold(
          backgroundColor: const Color(0xFFF7F7F5),
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // HEADER
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Artikel & Promo',
                          style: TextStyle(
                            fontSize: 25,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF2E3A34),
                          ),
                        ),
                        SizedBox(height: 6),
                        Text(
                          'Kelola informasi artikel dan promo IBC Dining',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                    ElevatedButton.icon(
                      onPressed: () => showArticleForm(context),
                      icon: const Icon(Icons.add),
                      label: const Text('Tambah Konten'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2E3A34),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 15,
                        ),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 25),

                // FILTER
                Wrap(
                  spacing: 10,
                  children: [
                    filterButton('Semua'),
                    filterButton('Artikel'),
                    filterButton('Promo'),
                  ],
                ),

                const SizedBox(height: 20),

                // DAFTAR KONTEN
                Expanded(
                  child: _buildList(articles),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildList(List<ArticleData> articles) {
    // Loading pertama kali (belum ada data sama sekali)
    if (articleStore.isLoadingAdmin && articleStore.articles.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    // Error dan belum ada data
    if (articleStore.adminError != null && articleStore.articles.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              articleStore.adminError!,
              style: const TextStyle(color: Colors.grey),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: articleStore.loadAll,
              icon: const Icon(Icons.refresh),
              label: const Text('Coba Lagi'),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: articleStore.loadAll,
      child: articles.isEmpty
          ? ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 120),
          Center(child: Text('Belum ada artikel atau promo.')),
        ],
      )
          : ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: articles.length,
        itemBuilder: (context, index) => articleCard(articles[index]),
      ),
    );
  }

  Widget filterButton(String value) {
    final isSelected = selectedFilter == value;

    return ChoiceChip(
      label: Text(value),
      selected: isSelected,
      selectedColor: const Color(0xFF2E3A34),
      labelStyle: TextStyle(
        color: isSelected ? Colors.white : Colors.black87,
      ),
      onSelected: (_) {
        setState(() {
          selectedFilter = value;
        });
      },
    );
  }

  // ====================================================
  // CARD ARTIKEL
  // ====================================================

  Widget articleCard(ArticleData article) {
    final isPublished = article.status == ArticleStatus.published;

    return Card(
      margin: const EdgeInsets.only(bottom: 15),
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE5E7E5)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.network(
                article.image,
                width: 110,
                height: 100,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return Container(
                    width: 110,
                    height: 100,
                    color: Colors.grey.shade200,
                    child: const Icon(Icons.image_not_supported),
                  );
                },
              ),
            ),

            const SizedBox(width: 18),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    article.category,
                    style: const TextStyle(
                      color: Color(0xFF56816A),
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    article.title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    article.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.grey,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 9),
                  Text(
                    isPublished ? 'Dipublikasikan' : 'Draft',
                    style: TextStyle(
                      color: isPublished
                          ? Colors.green.shade700
                          : Colors.orange.shade800,
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(width: 10),

            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'edit') {
                  showArticleForm(context, article: article);
                } else if (value == 'delete') {
                  confirmDelete(article);
                } else if (value == 'status') {
                  _toggleStatus(article);
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'edit',
                  child: Row(
                    children: [
                      Icon(Icons.edit_outlined),
                      SizedBox(width: 10),
                      Text('Edit'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'status',
                  child: Row(
                    children: [
                      Icon(
                        isPublished
                            ? Icons.visibility_off
                            : Icons.visibility,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        isPublished
                            ? 'Jadikan Draft'
                            : 'Publikasikan',
                      ),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'delete',
                  child: Row(
                    children: [
                      Icon(Icons.delete_outline, color: Colors.red),
                      SizedBox(width: 10),
                      Text(
                        'Hapus',
                        style: TextStyle(color: Colors.red),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ====================================================
  // FORM TAMBAH DAN EDIT
  // ====================================================

  void showArticleForm(
      BuildContext context, {
        ArticleData? article,
      }) {
    final isEditing = article != null;

    final titleController =
    TextEditingController(text: article?.title ?? '');

    final descriptionController =
    TextEditingController(text: article?.description ?? '');

    final imageController =
    TextEditingController(text: article?.image ?? '');

    String category = article?.category ?? 'Artikel';
    ArticleStatus status =
        article?.status ?? ArticleStatus.draft;
    bool isSaving = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(
                isEditing ? 'Edit Konten' : 'Tambah Konten',
              ),
              content: SizedBox(
                width: 450,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: titleController,
                        decoration: const InputDecoration(
                          labelText: 'Judul',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 15),

                      TextField(
                        controller: descriptionController,
                        maxLines: 4,
                        decoration: const InputDecoration(
                          labelText: 'Deskripsi',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 15),

                      TextField(
                        controller: imageController,
                        decoration: const InputDecoration(
                          labelText: 'URL Gambar',
                          hintText: 'https://example.com/gambar.jpg',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 15),

                      DropdownButtonFormField<String>(
                        value: category,
                        decoration: const InputDecoration(
                          labelText: 'Kategori',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'Artikel',
                            child: Text('Artikel'),
                          ),
                          DropdownMenuItem(
                            value: 'Promo',
                            child: Text('Promo'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setDialogState(() {
                              category = value;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 15),

                      DropdownButtonFormField<ArticleStatus>(
                        value: status,
                        decoration: const InputDecoration(
                          labelText: 'Status',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: ArticleStatus.draft,
                            child: Text('Draft'),
                          ),
                          DropdownMenuItem(
                            value: ArticleStatus.published,
                            child: Text('Dipublikasikan'),
                          ),
                        ],
                        onChanged: (value) {
                          if (value != null) {
                            setDialogState(() {
                              status = value;
                            });
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving
                      ? null
                      : () {
                    Navigator.pop(dialogContext);
                  },
                  child: const Text('Batal'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2E3A34),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: isSaving
                      ? null
                      : () async {
                    final title = titleController.text.trim();
                    final desc = descriptionController.text.trim();
                    final img = imageController.text.trim();

                    if (title.isEmpty || desc.isEmpty || img.isEmpty) {
                      _showSnack('Semua kolom harus diisi.',
                          isError: true);
                      return;
                    }

                    setDialogState(() => isSaving = true);

                    try {
                      if (isEditing) {
                        await articleStore.updateArticle(
                          ArticleData(
                            id: article.id,
                            title: title,
                            description: desc,
                            image: img,
                            category: category,
                            status: status,
                            createdAt: article.createdAt,
                          ),
                        );
                      } else {
                        await articleStore.addArticle(
                          title: title,
                          description: desc,
                          image: img,
                          category: category,
                          status: status,
                        );
                      }

                      if (dialogContext.mounted) {
                        Navigator.pop(dialogContext);
                      }
                      _showSnack(
                        isEditing
                            ? 'Perubahan berhasil disimpan.'
                            : 'Konten berhasil ditambahkan.',
                      );
                    } catch (e) {
                      if (dialogContext.mounted) {
                        setDialogState(() => isSaving = false);
                      }
                      _showSnack(_errorText(e), isError: true);
                    }
                  },
                  child: isSaving
                      ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                      : Text(
                    isEditing ? 'Simpan Perubahan' : 'Tambah',
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ====================================================
  // KONFIRMASI HAPUS
  // ====================================================

  void confirmDelete(ArticleData article) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Hapus Konten'),
          content: Text(
            'Yakin ingin menghapus "${article.title}"?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Batal'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                Navigator.pop(dialogContext);
                try {
                  await articleStore.deleteArticle(article.id);
                  _showSnack('Konten berhasil dihapus.');
                } catch (e) {
                  _showSnack(_errorText(e), isError: true);
                }
              },
              child: const Text('Hapus'),
            ),
          ],
        );
      },
    );
  }
}

// ======================================================
// WIDGET ARTIKEL UNTUK HOME USER
// ======================================================

class ArticlePromoCard extends StatelessWidget {
  final ArticleData data;

  const ArticlePromoCard({
    super.key,
    required this.data,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 15),
      elevation: 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Image.network(
            data.image,
            height: 170,
            width: double.infinity,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) {
              return Container(
                height: 170,
                color: Colors.grey.shade200,
                child: const Center(
                  child: Icon(Icons.image_not_supported),
                ),
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  data.category,
                  style: const TextStyle(
                    color: Color(0xFF56816A),
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  data.title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(data.description),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ======================================================
// WIDGET LIST ARTIKEL UNTUK HOME USER
// ======================================================

class UserArticleList extends StatelessWidget {
  const UserArticleList({super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: articleStore,
      builder: (context, child) {
        final articles = articleStore.publishedArticles;

        if (articles.isEmpty) {
          return const Center(
            child: Text('Belum ada artikel atau promo.'),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: articles.length,
          itemBuilder: (context, index) {
            return ArticlePromoCard(
              data: articles[index],
            );
          },
        );
      },
    );
  }
}
