import 'dart:io';
import 'package:dio/dio.dart';
import '../constants/api_constants.dart';
import '../models/user.dart';
import '../models/product.dart';
import '../models/quotation.dart';
import '../models/customer.dart';
import '../models/customer_inquiry.dart';
import '../models/company_settings.dart';
import 'storage_service.dart';

class ApiService {
  late Dio _dio;

  ApiService() {
    _initDio();
  }

  void _initDio() {
    final baseUrl = StorageService.getBackendUrl();
    _dio = Dio(
      BaseOptions(
        baseUrl: ApiConstants.getBaseApi(baseUrl),
        connectTimeout: const Duration(seconds: 60),
        receiveTimeout: const Duration(seconds: 60),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final user = StorageService.getCurrentUser();
          if (user != null) {
            options.headers['x-requester-role'] = user.role;
            options.headers['x-requester-email'] = user.email;
            options.headers['x-requester-id'] = user.id;
          }
          final token = StorageService.getAuthToken();
          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          return handler.next(options);
        },
        onError: (DioException error, handler) async {
          if (error.response?.statusCode == 401) {
            await StorageService.clearSession();
          }
          return handler.next(error);
        },
      ),
    );
  }

  void updateBaseUrl(String newUrl) {
    _initDio();
  }

  String get currentBackendUrl => StorageService.getBackendUrl();

  // ---------------- AUTH ----------------
  Future<User> login(String email, String password) async {
    try {
      final res = await _dio.post(
        ApiConstants.login,
        data: {'email': email.trim(), 'password': password.trim()},
      );
      if (res.data != null && res.data['success'] == true) {
        final userData = res.data['user'];
        final user = User.fromJson(userData);
        await StorageService.setCurrentUser(user);
        if (res.data['token'] != null) {
          await StorageService.setAuthToken(res.data['token'].toString());
        }
        return user;
      }
      throw Exception(res.data?['error'] ?? 'Login failed');
    } catch (e) {
      if (e is DioException) {
        final msg = e.response?.data?['error'] ?? e.message;
        throw Exception(msg);
      }
      rethrow;
    }
  }

  Future<List<User>> getUsers() async {
    try {
      final res = await _dio.get(ApiConstants.users);
      if (res.data != null && res.data['users'] is List) {
        return (res.data['users'] as List).map((u) => User.fromJson(u)).toList();
      }
      return [];
    } catch (e) {
      throw Exception('Failed to load users: $e');
    }
  }

  Future<User> createUser(Map<String, dynamic> data) async {
    final res = await _dio.post(ApiConstants.users, data: data);
    if (res.data['success'] == true) {
      return User.fromJson(res.data['user']);
    }
    throw Exception(res.data['error'] ?? 'Failed to create user');
  }

  Future<void> updateUser(String id, Map<String, dynamic> data) async {
    final res = await _dio.put('${ApiConstants.users}/$id', data: data);
    if (res.data['success'] != true) {
      throw Exception(res.data['error'] ?? 'Failed to update user');
    }
  }

  Future<void> deleteUser(String id) async {
    final res = await _dio.delete('${ApiConstants.users}/$id');
    if (res.data['success'] != true) {
      throw Exception(res.data['error'] ?? 'Failed to delete user');
    }
  }

  Future<String?> uploadAvatar(File imageFile) async {
    final user = StorageService.getCurrentUser();
    final formData = FormData.fromMap({
      'avatar': await MultipartFile.fromFile(imageFile.path),
      if (user != null && user.id.isNotEmpty) 'userId': user.id,
    });
    final res = await _dio.post(ApiConstants.uploadAvatar, data: formData);
    if (res.data['success'] == true) {
      return res.data['avatarUrl'] ?? res.data['avatar'];
    }
    return null;
  }

  // ---------------- PRODUCTS ----------------
  Future<Map<String, dynamic>> getProducts({
    int page = 1,
    int limit = 30,
    String? search,
    String? category,
    String? sourceFile,
    String? showroom,
  }) async {
    try {
      final query = <String, dynamic>{
        'page': page,
        'limit': limit,
      };
      if (search != null && search.trim().isNotEmpty) query['q'] = search.trim();
      if (category != null && category.isNotEmpty && category != 'ALL') query['category'] = category;
      if (sourceFile != null && sourceFile.isNotEmpty && sourceFile != 'ALL') query['file'] = sourceFile;
      if (showroom != null && showroom.isNotEmpty && showroom != 'ALL') query['showroom'] = showroom;

      final res = await _dio.get(ApiConstants.products, queryParameters: query);
      if (res.data != null && res.data['products'] is List) {
        final products = (res.data['products'] as List).map((p) => Product.fromJson(p)).toList();
        return {
          'products': products,
          'total': res.data['total'] ?? products.length,
          'totalPages': res.data['totalPages'] ?? 1,
        };
      }
      return {'products': <Product>[], 'total': 0, 'totalPages': 1};
    } catch (e) {
      throw Exception('Failed to load products: $e');
    }
  }

  /// Hybrid AI Semantic Search for Indian kitchen equipment
  Future<Map<String, dynamic>> searchProductsAi(String query, {int limit = 30}) async {
    try {
      final base = ApiConstants.getBaseApi(currentBackendUrl);
      final cleanBase = base.replaceAll(RegExp(r'/+$'), '');
      final res = await _dio.get(
        '$cleanBase/products/search',
        queryParameters: {'q': query.trim(), 'limit': limit},
      );
      if (res.data != null && res.data['success'] == true) {
        final List rawResults = res.data['results'] is List ? res.data['results'] : [];
        final List<Product> products = [];
        for (final item in rawResults) {
          try {
            if (item is Map<String, dynamic>) {
              products.add(Product.fromJson(item));
            } else if (item is Map) {
              products.add(Product.fromJson(Map<String, dynamic>.from(item)));
            }
          } catch (_) {}
        }

        final List rawSugg = res.data['aiSuggestions'] is List ? res.data['aiSuggestions'] : [];
        List<String> suggestions = rawSugg
            .map((s) => s.toString().trim())
            .where((s) => s.isNotEmpty && !RegExp(r'^\d+$').hasMatch(s))
            .toList();

        final interpretation = res.data['aiInterpretation']?.toString();
        if (suggestions.isEmpty && interpretation != null && interpretation.trim().isNotEmpty) {
          suggestions = interpretation
              .split(',')
              .map((s) => s.trim().replaceAll('"', '').replaceAll("'", ''))
              .where((s) => s.isNotEmpty && !RegExp(r'^\d+$').hasMatch(s))
              .toList();
        }

        return {
          'products': products,
          'aiSuggestions': suggestions,
          'aiInterpretation': interpretation,
        };
      }
      return {'products': <Product>[], 'aiSuggestions': <String>[], 'aiInterpretation': null};
    } catch (e) {
      return {'products': <Product>[], 'aiSuggestions': <String>[], 'aiInterpretation': null};
    }
  }

  Future<List<String>> getCategories() async {
    try {
      final res = await _dio.get(ApiConstants.productCategories);
      if (res.data != null && res.data['categories'] is List) {
        final rawList = res.data['categories'] as List;
        return rawList
            .map((c) {
              if (c is Map) {
                return (c['name'] ?? c['category'] ?? '').toString().trim();
              }
              return c.toString().trim();
            })
            .where((name) => name.isNotEmpty && name.toUpperCase() != 'ALL')
            .toList();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  Future<Product> createProduct(Map<String, dynamic> data) async {
    final res = await _dio.post(ApiConstants.products, data: data);
    if (res.data['success'] == true) {
      return Product.fromJson(res.data['product']);
    }
    throw Exception(res.data['error'] ?? 'Failed to create product');
  }

  Future<Product> updateProduct(int id, Map<String, dynamic> data) async {
    final res = await _dio.put('${ApiConstants.products}/$id', data: data);
    if (res.data['success'] == true) {
      return Product.fromJson(res.data['product']);
    }
    throw Exception(res.data['error'] ?? 'Failed to update product');
  }

  Future<void> deleteProduct(int id) async {
    final res = await _dio.delete('${ApiConstants.products}/$id');
    if (res.data['success'] != true) {
      throw Exception(res.data['error'] ?? 'Failed to delete product');
    }
  }

  Future<String?> uploadProductPhoto(File file, {int? productId}) async {
    final formData = FormData.fromMap({
      'photo': await MultipartFile.fromFile(file.path),
    });
    final path = productId != null ? '${ApiConstants.products}/$productId/upload-photo' : ApiConstants.uploadProductPhoto;
    final res = await _dio.post(path, data: formData);
    if (res.data['success'] == true) {
      return res.data['imageUrl'] ?? res.data['url'];
    }
    return null;
  }

  // ---------------- SHOWROOM MANAGER ----------------
  Future<bool> toggleProductShowroom(int id, bool showInShowroom) async {
    final res = await _dio.patch(
      '${ApiConstants.products}/$id/showroom',
      data: {'showInShowroom': showInShowroom},
    );
    return res.data['success'] == true;
  }

  Future<Product> updateShowroomDetails(int id, Map<String, dynamic> data) async {
    final res = await _dio.patch(
      '${ApiConstants.products}/$id/showroom-details',
      data: data,
    );
    if (res.data['success'] == true && res.data['product'] != null) {
      return Product.fromJson(Map<String, dynamic>.from(res.data['product']));
    }
    throw Exception(res.data['error'] ?? 'Failed to update showroom item');
  }

  Future<int> clearProductPhotos(List<int> productIds) async {
    final res = await _dio.post(
      '${ApiConstants.products}/clear-photos',
      data: {'productIds': productIds},
    );
    if (res.data['success'] == true) {
      return int.tryParse(res.data['clearedCount']?.toString() ?? '0') ?? productIds.length;
    }
    throw Exception(res.data['error'] ?? 'Failed to clear photos');
  }

  Future<int> bulkSetShowroomVisibility({
    List<int>? productIds,
    bool showInShowroom = false,
    String? scope,
  }) async {
    final res = await _dio.post(
      '${ApiConstants.products}/bulk-showroom',
      data: {
        if (productIds != null && productIds.isNotEmpty) 'productIds': productIds,
        if (scope != null && scope.isNotEmpty) 'scope': scope,
        'showInShowroom': showInShowroom,
      },
    );
    if (res.data['success'] == true) {
      return int.tryParse(res.data['updatedCount']?.toString() ?? '0') ?? 0;
    }
    throw Exception(res.data['error'] ?? 'Bulk showroom update failed');
  }

  Future<Map<String, dynamic>> fixShowroomSpelling(String name) async {
    final res = await _dio.post(
      '${ApiConstants.products}/showroom-assist',
      data: {'name': name, 'useAi': true},
    );
    if (res.data['success'] == true) {
      return {
        'fixedName': res.data['fixedName']?.toString() ?? name,
        'wasFixed': res.data['wasFixed'] == true,
      };
    }
    throw Exception(res.data['error'] ?? 'Spelling check failed');
  }

  Future<List<Map<String, String>>> findPhotoOptions({
    required String name,
    String category = '',
    String customQuery = '',
  }) async {
    final res = await _dio.post(
      '${ApiConstants.products}/photo-options',
      data: {
        'name': name,
        'category': category,
        if (customQuery.trim().isNotEmpty) 'customQuery': customQuery.trim(),
      },
    );
    if (res.data['success'] == true) {
      final List<Map<String, String>> out = [];
      final seen = <String>{};
      void addList(dynamic raw, String source) {
        if (raw is! List) return;
        for (final item in raw) {
          if (item is Map) {
            final url = (item['url'] ?? item['imageUrl'] ?? '').toString().trim();
            final thumb = (item['thumb'] ?? item['thumbnail'] ?? url).toString().trim();
            if (url.isNotEmpty && !seen.contains(url)) {
              seen.add(url);
              out.add({
                'url': url,
                'thumb': thumb,
                'title': (item['title'] ?? item['name'] ?? '').toString(),
                'source': source,
              });
            }
          }
        }
      }
      addList(res.data['catalogOptions'], 'Catalog');
      addList(res.data['googleOptions'], 'Web');
      return out;
    }
    throw Exception(res.data['error'] ?? 'Failed to load photo options');
  }

  Future<List<int>> downloadDbBackup({String format = 'sql'}) async {
    final res = await _dio.get<List<int>>(
      ApiConstants.downloadDbBackup,
      queryParameters: {'format': format},
      options: Options(
        responseType: ResponseType.bytes,
        receiveTimeout: const Duration(minutes: 3),
      ),
    );
    if (res.data != null) {
      return res.data!;
    }
    throw Exception('Failed to download cloud backup');
  }

  // ---------------- QUOTATIONS ----------------
  Future<Map<String, dynamic>> getQuotations({
    int page = 1,
    int limit = 30,
    String? search,
    String? status,
  }) async {
    try {
      final user = StorageService.getCurrentUser();
      final query = <String, dynamic>{
        'page': page,
        'limit': limit,
      };
      if (search != null && search.trim().isNotEmpty) query['q'] = search.trim();
      if (status != null && status.isNotEmpty && status != 'ALL') query['status'] = status;
      if (user != null) {
        query['role'] = user.role;
        query['userId'] = user.id;
        query['userEmail'] = user.email;
        query['canViewAll'] = user.canViewPreviousQuotations.toString();
      }

      final res = await _dio.get(ApiConstants.quotations, queryParameters: query);
      if (res.data != null && res.data['quotations'] is List) {
        final quotes = (res.data['quotations'] as List).map((q) => Quotation.fromJson(q)).toList();
        return {
          'quotations': quotes,
          'total': res.data['total'] ?? quotes.length,
          'totalPages': res.data['totalPages'] ?? 1,
        };
      }
      return {'quotations': <Quotation>[], 'total': 0, 'totalPages': 1};
    } catch (e) {
      throw Exception('Failed to load quotations: $e');
    }
  }

  Future<Quotation> getQuotationById(String id) async {
    final res = await _dio.get('${ApiConstants.quotations}/$id');
    if (res.data != null && res.data['quotation'] != null) {
      return Quotation.fromJson(res.data['quotation']);
    }
    throw Exception('Quotation not found');
  }

  Future<Quotation> saveQuotation(Map<String, dynamic> data) async {
    final user = StorageService.getCurrentUser();
    if (user != null) {
      data['createdById'] ??= user.id;
      data['createdByEmail'] ??= user.email;
      data['preparedBy'] ??= user.name;
    }
    final res = await _dio.post(ApiConstants.quotations, data: data);
    if (res.data['success'] == true && res.data['quotation'] != null) {
      return Quotation.fromJson(res.data['quotation']);
    }
    throw Exception(res.data['error'] ?? 'Failed to save quotation');
  }

  Future<Map<String, dynamic>> generateProformaInvoice({
    required String quotationId,
    required Map<String, dynamic> body,
  }) async {
    final user = StorageService.getCurrentUser();
    if (user != null) {
      body['userId'] ??= user.id;
      body['userEmail'] ??= user.email;
      body['role'] ??= user.role;
    }
    final res = await _dio.post('${ApiConstants.quotations}/$quotationId/generate-pi', data: body);
    if (res.data != null && res.data['success'] == true) {
      return res.data;
    }
    throw Exception(res.data?['error'] ?? 'Failed to generate Proforma Invoice');
  }

  Future<void> deleteQuotation(String id, {bool permanent = false}) async {
    final res = await _dio.delete(
      '${ApiConstants.quotations}/$id',
      queryParameters: permanent ? {'permanent': 'true'} : null,
    );
    if (res.data['success'] != true) {
      throw Exception(res.data['error'] ?? 'Failed to delete quotation');
    }
  }

  Future<Quotation?> restoreQuotation(String id) async {
    final res = await _dio.post('${ApiConstants.quotations}/$id/restore');
    if (res.data['success'] == true) {
      if (res.data['quotation'] != null) {
        return Quotation.fromJson(Map<String, dynamic>.from(res.data['quotation']));
      }
      return null;
    }
    throw Exception(res.data['error'] ?? 'Failed to restore quotation');
  }

  // ---------------- CUSTOMER INQUIRIES ----------------
  Future<List<CustomerInquiry>> getInquiries() async {
    final res = await _dio.get(ApiConstants.inquiries, queryParameters: {'limit': 150});
    if (res.data != null && res.data['inquiries'] is List) {
      return (res.data['inquiries'] as List)
          .whereType<Map>()
          .map((e) => CustomerInquiry.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }
    return [];
  }

  Future<void> updateInquiryStatus(String id, String status) async {
    final res = await _dio.patch(
      '${ApiConstants.inquiries}/$id/status',
      data: {'status': status},
    );
    if (res.data['success'] != true) {
      throw Exception(res.data['error'] ?? 'Failed to update inquiry status');
    }
  }

  Future<void> deleteInquiry(String id) async {
    final res = await _dio.delete('${ApiConstants.inquiries}/$id');
    if (res.data['success'] != true) {
      throw Exception(res.data['error'] ?? 'Failed to delete inquiry');
    }
  }

  Future<String?> fetchNextQuotationNumber({String prefix = 'HW/26-27/'}) async {
    try {
      final res = await _dio.get(
        '${ApiConstants.quotations}/next-number',
        queryParameters: {'prefix': prefix},
      );
      if (res.data != null && res.data['success'] == true && res.data['nextNumber'] != null) {
        return res.data['nextNumber'].toString().trim();
      }
    } catch (_) {}
    return null;
  }

  // ---------------- CUSTOMERS ----------------
  Future<List<Customer>> getCustomers({String? search}) async {
    try {
      final query = <String, dynamic>{};
      if (search != null && search.trim().isNotEmpty) query['q'] = search.trim();
      final res = await _dio.get(ApiConstants.customers, queryParameters: query);
      if (res.data != null && res.data['customers'] is List) {
        return (res.data['customers'] as List).map((c) => Customer.fromJson(c)).toList();
      }
      return [];
    } catch (e) {
      throw Exception('Failed to load customers: $e');
    }
  }

  Future<Customer> createCustomer(Map<String, dynamic> data) async {
    final res = await _dio.post(ApiConstants.customers, data: data);
    if (res.data['success'] == true) {
      return Customer.fromJson(res.data['customer']);
    }
    throw Exception(res.data['error'] ?? 'Failed to create customer');
  }

  Future<Customer> updateCustomer(String id, Map<String, dynamic> data) async {
    final res = await _dio.put('${ApiConstants.customers}/$id', data: data);
    if (res.data['success'] == true) {
      return Customer.fromJson(res.data['customer']);
    }
    throw Exception(res.data['error'] ?? 'Failed to update customer');
  }

  Future<void> deleteCustomer(String id) async {
    final res = await _dio.delete('${ApiConstants.customers}/$id');
    if (res.data['success'] != true) {
      throw Exception(res.data['error'] ?? 'Failed to delete customer');
    }
  }

  // ---------------- SETTINGS ----------------
  Future<CompanySettings> getSettings() async {
    try {
      final res = await _dio.get(ApiConstants.settings);
      if (res.data != null && res.data['settings'] != null) {
        return CompanySettings.fromJson(res.data['settings']);
      }
      return CompanySettings();
    } catch (_) {
      return CompanySettings();
    }
  }

  Future<CompanySettings> updateSettings(Map<String, dynamic> data) async {
    final res = await _dio.put(ApiConstants.settings, data: data);
    if (res.data['success'] == true && res.data['settings'] != null) {
      return CompanySettings.fromJson(res.data['settings']);
    }
    throw Exception(res.data['error'] ?? 'Failed to update settings');
  }

  Future<String?> uploadLogo(File file) async {
    final formData = FormData.fromMap({
      'logo': await MultipartFile.fromFile(file.path),
    });
    final res = await _dio.post(ApiConstants.uploadLogo, data: formData);
    if (res.data['success'] == true) {
      return res.data['logoUrl'] ?? res.data['url'];
    }
    return null;
  }
}

