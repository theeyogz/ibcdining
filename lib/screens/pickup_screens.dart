import 'package:flutter/material.dart';

import '../common.dart';
import '../services/supabase_service.dart';
import 'cart_screens.dart';

// ==========================================
// MODEL MENU KATALOG PELANGGAN
// ==========================================

class _CatalogMenu {
  final MenuItemModel data;
  final String? photoUrl;

  const _CatalogMenu({
    required this.data,
    this.photoUrl,
  });
}

// ==========================================
// HALAMAN PICKUP (KATALOG MENU)
// ==========================================

class PickupView extends StatefulWidget {
  const PickupView({super.key});

  @override
  State<PickupView> createState() => _PickupViewState();
}

class _PickupViewState extends State<PickupView> {
  String _selectedCategory = 'Semua';

  List<_CatalogMenu> _menus = [];

  bool _isLoading = false;
  String? _errorMessage;
  String? _loadedBranch;

  Future<int?> _getBranchId(String? branch) async {
    if (branch == null) return null;
    return await SupabaseService.resolveBranchId(branch);
  }

  @override
  void initState() {
    super.initState();

    cartController.addListener(_onBranchChanged);

    if (cartController.branch != null) {
      _loadMenus();
    }
  }

  @override
  void dispose() {
    cartController.removeListener(_onBranchChanged);
    super.dispose();
  }

  void _onBranchChanged() {
    final currentBranch = cartController.branch;

    if (currentBranch != _loadedBranch) {
      _loadMenus();
    }
  }

  // ==========================================
  // AMBIL DATA MENU DARI SUPABASE
  // ==========================================

  Future<void> _loadMenus() async {
    final branch = cartController.branch;
    if (branch == null || branch.isEmpty) {
      setState(() {
        _isLoading = false;
      });
      return;
    }

    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _menus = [];
      _loadedBranch = branch;
    });

    final branchId = await _getBranchId(branch);

    try {
      final rows = await SupabaseService.fetchMenus(
        idCabang: branchId,
        tersediaOnly: true,
      );

      if (!mounted || cartController.branch != branch) return;

      final loadedMenus = rows.map((row) {
        final harga = (row['harga'] as num?)?.toInt() ?? 0;

        final photo = row['foto']?.toString();

        final menu = MenuItemModel(
          name: row['nama_menu']?.toString() ?? '',
          price: rupiah(harga),
          rawPrice: harga,
          category: row['kategori_menu']?.toString() ?? 'Makanan',
          description: row['deskripsi']?.toString() ?? '',
          idMenu: (row['id_menu'] as num?)?.toInt(),
          photoUrl: photo == null || photo.isEmpty ? null : photo,
        );

        return _CatalogMenu(
          data: menu,
          photoUrl: photo == null || photo.isEmpty ? null : photo,
        );
      }).toList();

      setState(() {
        _menus = loadedMenus;
        _isLoading = false;
        _errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _errorMessage = 'Gagal memuat menu. Periksa koneksi internet.';
      });

      debugPrint('Gagal mengambil menu Supabase: $e');
    }
  }

  // ==========================================
  // PILIH CABANG DARI SUPABASE
  // ==========================================

  Future<void> _pickBranchFromDb(BuildContext context) async {
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return FutureBuilder<List<dynamic>>(
          future: SupabaseService.client
              .from('cabang')
              .select('nama_cabang, alamat_cabang')
              .order('id_cabang', ascending: true),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const SizedBox(
                height: 200,
                child: Center(
                  child: CircularProgressIndicator(color: Color(0xFF2E3A34)),
                ),
              );
            }

            if (snapshot.hasError) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Gagal mengambil daftar cabang.',
                  textAlign: TextAlign.center,
                ),
              );
            }

            final rows = snapshot.data ?? [];
            if (rows.isEmpty) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Data cabang di database kosong.',
                  textAlign: TextAlign.center,
                ),
              );
            }

            return SafeArea(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 12),
                itemCount: rows.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final row = Map<String, dynamic>.from(rows[index] as Map);
                  final branchName = row['nama_cabang']?.toString() ?? '';
                  final alamat = row['alamat_cabang']?.toString() ?? '';
                  final selected = cartController.branch == branchName;

                  return ListTile(
                    title: Text(branchName),
                    subtitle: alamat.isNotEmpty
                        ? Text(
                      alamat,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    )
                        : null,
                    trailing: selected
                        ? const Icon(Icons.check, color: Color(0xFF2E3A34))
                        : null,
                    onTap: () {
                      cartController.setBranch(branchName);
                      Navigator.pop(sheetContext);
                    },
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  // ==========================================
  // FILTER KATEGORI
  // ==========================================

  List<_CatalogMenu> get _filteredMenu {
    if (_selectedCategory == 'Semua') {
      return _menus;
    }

    return _menus
        .where((item) => item.data.category == _selectedCategory)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _loadMenus,
        color: const Color(0xFF2E3A34),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            // ==========================================
            // HEADER ALAMAT PICKUP
            // ==========================================

            ListenableBuilder(
              listenable: cartController,
              builder: (context, _) {
                final branch = cartController.branch;

                return GestureDetector(
                  onTap: () => _pickBranchFromDb(context),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.grey.shade300,
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.location_on_outlined,
                          color: Color(0xFF2E3A34),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'AMBIL DI RESTORAN',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.grey.shade500,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                branch ?? 'Pilih cabang pengambilan',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF1E1E1E),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: Colors.grey.shade600,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),

            const SizedBox(height: 24),

            // ==========================================
            // JUDUL DAN KERANJANG
            // ==========================================

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Menu Pilihan',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w600,
                    fontFamily: 'Times New Roman',
                    color: Color(0xFF2E3A34),
                  ),
                ),
                GestureDetector(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const CartView(),
                    ),
                  ),
                  child: ListenableBuilder(
                    listenable: cartController,
                    builder: (context, _) => Badge(
                      isLabelVisible: cartController.totalItems > 0,
                      label: Text('${cartController.totalItems}'),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                          border: Border.all(
                            color: Colors.grey.shade300,
                          ),
                        ),
                        child: const Icon(
                          Icons.shopping_cart_outlined,
                          size: 20,
                          color: Color(0xFF2E3A34),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // ==========================================
            // FILTER KATEGORI
            // ==========================================

            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildChip('Semua'),
                  _buildChip('Makanan'),
                  _buildChip('Minuman'),
                  _buildChip('Camilan'),
                ],
              ),
            ),

            const SizedBox(height: 24),

            const Text(
              'Pilihan Nusantara',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Color(0xFF2E3A34),
              ),
            ),

            const SizedBox(height: 16),

            // ==========================================
            // KONDISI KATALOG MENU
            // ==========================================

            if (cartController.branch == null)
              _buildMessage(
                icon: Icons.location_on_outlined,
                message: 'Silakan pilih cabang terlebih dahulu.',
              )
            else if (_isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 50),
                child: Center(
                  child: CircularProgressIndicator(
                    color: Color(0xFF2E3A34),
                  ),
                ),
              )
            else if (_errorMessage != null)
                _buildError()
              else if (_filteredMenu.isEmpty)
                  _buildMessage(
                    icon: Icons.restaurant_menu,
                    message: _menus.isEmpty
                        ? 'Belum ada menu tersedia di cabang ini.'
                        : 'Tidak ada menu dalam kategori ini.',
                  )
                else
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                    const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                      childAspectRatio: 0.75,
                    ),
                    itemCount: _filteredMenu.length,
                    itemBuilder: (context, index) {
                      final menu = _filteredMenu[index];

                      return MenuCatalogCard(
                        data: menu.data,
                        photoUrl: menu.photoUrl,
                        onTap: () => _openMenuDetail(menu),
                      );
                    },
                  ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // PESAN KOSONG
  // ==========================================

  Widget _buildMessage({
    required IconData icon,
    required String message,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 50),
      child: Column(
        children: [
          Icon(
            icon,
            size: 45,
            color: Colors.grey.shade400,
          ),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 35),
      child: Column(
        children: [
          const Icon(
            Icons.error_outline,
            size: 40,
            color: Colors.redAccent,
          ),
          const SizedBox(height: 12),
          Text(
            _errorMessage!,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: _loadMenus,
            icon: const Icon(Icons.refresh),
            label: const Text('Coba Lagi'),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // CHIP KATEGORI
  // ==========================================

  Widget _buildChip(String label) {
    final isActive = _selectedCategory == label;

    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedCategory = label;
        });
      },
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 10,
        ),
        decoration: BoxDecoration(
          color: isActive
              ? const Color(0xFF2E3A34)
              : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: isActive
              ? null
              : Border.all(color: Colors.grey.shade300),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight:
            isActive ? FontWeight.bold : FontWeight.normal,
            color: isActive ? Colors.white : Colors.black87,
          ),
        ),
      ),
    );
  }

  // ==========================================
  // DETAIL MENU
  // ==========================================

  void _openMenuDetail(_CatalogMenu menu) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(20),
        ),
      ),
      builder: (context) => MenuDetailSheet(
        data: menu.data,
        photoUrl: menu.photoUrl,
      ),
    );
  }
}

// ==========================================
// KARTU MENU
// ==========================================

class MenuCatalogCard extends StatefulWidget {
  final MenuItemModel data;
  final String? photoUrl;
  final VoidCallback onTap;

  const MenuCatalogCard({
    super.key,
    required this.data,
    required this.onTap,
    this.photoUrl,
  });

  @override
  State<MenuCatalogCard> createState() => _MenuCatalogCardState();
}

class _MenuCatalogCardState extends State<MenuCatalogCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          transform: _isHovered
              ? (Matrix4.identity()..scale(1.02))
              : Matrix4.identity(),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _isHovered
                  ? const Color(0xFF2E3A34)
                  : Colors.transparent,
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(
                  _isHovered ? 0.08 : 0.03,
                ),
                blurRadius: _isHovered ? 14 : 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: Color(0xFFEFEFEF),
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(16),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: _buildMenuImage(
                    widget.photoUrl,
                    iconSize: 40,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.data.name,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: _isHovered
                            ? const Color(0xFF2E3A34)
                            : const Color(0xFF1E1E1E),
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.data.price,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ],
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
// WIDGET GAMBAR MENU
// ==========================================

Widget _buildMenuImage(
    String? photoUrl, {
      double iconSize = 80,
    }) {
  if (photoUrl != null && photoUrl.isNotEmpty) {
    return Image.network(
      photoUrl,
      width: double.infinity,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) {
        return _menuImagePlaceholder(iconSize);
      },
    );
  }

  return _menuImagePlaceholder(iconSize);
}

Widget _menuImagePlaceholder(double iconSize) {
  return Center(
    child: Icon(
      Icons.fastfood_outlined,
      size: iconSize,
      color: Colors.grey.shade400,
    ),
  );
}

// ==========================================
// DETAIL MENU (MODAL BOTTOM SHEET)
// ==========================================

class MenuDetailSheet extends StatefulWidget {
  final MenuItemModel data;
  final String? photoUrl;

  const MenuDetailSheet({
    super.key,
    required this.data,
    this.photoUrl,
  });

  @override
  State<MenuDetailSheet> createState() =>
      _MenuDetailSheetState();
}

class _MenuDetailSheetState extends State<MenuDetailSheet> {
  int _quantity = 1;

  final TextEditingController _noteController =
  TextEditingController();

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final int totalPrice =
        widget.data.rawPrice * _quantity;

    final String formattedTotalPrice = rupiah(totalPrice);

    return FractionallySizedBox(
      heightFactor: 0.85,
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // GAMBAR MENU

                  Stack(
                    children: [
                      Container(
                        height: 250,
                        width: double.infinity,
                        decoration: const BoxDecoration(
                          color: Color(0xFFEFEFEF),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: _buildMenuImage(
                          widget.photoUrl,
                          iconSize: 80,
                        ),
                      ),
                      Positioned(
                        top: 16,
                        left: 16,
                        child: CircleAvatar(
                          backgroundColor:
                          Colors.white.withOpacity(0.9),
                          child: IconButton(
                            icon: const Icon(
                              Icons.arrow_back,
                              color: Colors.black,
                            ),
                            onPressed: () =>
                                Navigator.pop(context),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // JUDUL DAN HARGA

                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                    ),
                    child: Column(
                      crossAxisAlignment:
                      CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment:
                          MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                widget.data.name,
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF1E1E1E),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              widget.data.price,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1E1E1E),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          widget.data.description,
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.grey.shade600,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),

                  const Divider(
                    thickness: 6,
                    color: Color(0xFFF5F5F5),
                  ),

                  // CATATAN TAMBAHAN

                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment:
                      CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Catatan Tambahan',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1E1E1E),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _noteController,
                          maxLength: 100,
                          decoration: InputDecoration(
                            hintText:
                            'Contoh: Kurangi manis, tanpa es, dll.',
                            hintStyle: TextStyle(
                              fontSize: 13,
                              color: Colors.grey.shade400,
                            ),
                            counterText: '',
                            contentPadding:
                            const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius:
                              BorderRadius.circular(8),
                              borderSide: BorderSide(
                                color: Colors.grey.shade300,
                              ),
                            ),
                            focusedBorder:
                            OutlineInputBorder(
                              borderRadius:
                              BorderRadius.circular(8),
                              borderSide: const BorderSide(
                                color: Color(0xFF2E3A34),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // BOTTOM BAR

          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 10,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
            child: Row(
              children: [
                // STEPPER JUMLAH

                Container(
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: Colors.grey.shade300,
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: _quantity > 1
                            ? () => setState(
                              () => _quantity--,
                        )
                            : null,
                        icon: const Icon(
                          Icons.remove,
                          size: 18,
                        ),
                        color: _quantity > 1
                            ? Colors.black87
                            : Colors.grey.shade400,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                        ),
                        child: Text(
                          '$_quantity',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        onPressed: () =>
                            setState(() => _quantity++),
                        icon: const Icon(
                          Icons.add,
                          size: 18,
                          color: Colors.black87,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 16),

                // TOMBOL KERANJANG

                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      final messenger =
                      ScaffoldMessenger.of(context);

                      cartController.add(
                        widget.data,
                        _quantity,
                        _noteController.text.trim(),
                      );

                      Navigator.pop(context);

                      messenger.showSnackBar(
                        SnackBar(
                          content: Text(
                            '${widget.data.name} (x$_quantity) ditambahkan ke keranjang',
                          ),
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor:
                      const Color(0xFFB8242A),
                      padding: const EdgeInsets.symmetric(
                        vertical: 16,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius:
                        BorderRadius.circular(8),
                      ),
                    ),
                    child: Text(
                      '+ Keranjang $formattedTotalPrice',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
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