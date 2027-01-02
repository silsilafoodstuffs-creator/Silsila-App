import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String app;
  late String productService;
  late String supplierService;
  late String supplierDetailsService;
  late String supplierProductService;
  late String erpPartiesScreen;
  late String supplierItemDialog;

  setUpAll(() {
    app = File('lib/main.dart').readAsStringSync();
    productService = File('lib/services/product_service.dart').readAsStringSync();
    supplierService = File('lib/services/supplier_service.dart').readAsStringSync();
    supplierDetailsService = File('lib/services/supplier_details_service.dart').readAsStringSync();
    supplierProductService = File('lib/services/supplier_product_service.dart').readAsStringSync();
    erpPartiesScreen = File('lib/erp/screens/erp_parties_screen.dart').readAsStringSync();
    supplierItemDialog = File('lib/erp/screens/erp_supplier_item_catalog_dialog.dart').readAsStringSync();
  });

  test('catalog removes supplier mode buttons and keeps supplier offers inside collapsed item rows', () {
    expect(app, isNot(contains("label: 'مورد سلسلة'")));
    expect(app, isNot(contains("label: 'كل الموردين'")));
    expect(app, contains('_catalogListProduct(Product product) =>\n      _catalogSupplierOffersCard(product);'));
    expect(app, contains('..._catalogItemBrowseGroups(filteredProducts)'));
    expect(app, contains('..._catalogItemBrowseGroups(brandEntry.value)'));
    expect(app, contains('Column(children: _catalogItemBrowseGroups(products))'));
    expect(app, contains('_loadSupplierPublicDetails(mapped);'));
  });

  test('catalog opens with collapsed item rows and expands each item to its suppliers', () {
    expect(app, contains('bool browseCategoriesByItem = true;'));
    expect(app, contains('final expanded = expandedCatalogItems.contains(itemKey);'));
    expect(app, contains('offers.map(_catalogSupplierOfferLine)'));
    expect(app, contains('Icon(expanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down'));
    expect(app, contains('final shortLabel = shortName.length > 4 ? shortName.substring(0, 4) : shortName;'));
    expect(app, contains(r"Text('$supplierCount مورد'"));
    expect(app, contains('textDirection: TextDirection.ltr,\n                  mainAxisSize: MainAxisSize.min,'));
    expect(app, isNot(contains('Container(\n                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4)')));
  });

  test('activity selector sits beside the small Silsila logo on one line', () {
    expect(app, contains('leadingWidth: (MediaQuery.sizeOf(context).width - 116).clamp(180.0, 300.0).toDouble()'));
    expect(app, contains('SilsilaWhiteLogo(width: 38, height: 28)'));
    expect(app, contains('child: isAdmin'));
    expect(app, contains('child: Text(type, maxLines: 1, overflow: TextOverflow.ellipsis'));
    expect(app, contains('maxLines: 1,\n                          overflow: TextOverflow.ellipsis,'));
  });

  test('catalog pins Silsila first, then sorts by effective smallest-unit price', () {
    expect(app, contains('_isSilsilaSupplier(Product product)'));
    expect(app, contains('if (aSilsila != bSilsila) return aSilsila ? -1 : 1;'));
    expect(app, contains('_catalogEffectiveSmallUnitPrice(a).compareTo'));
    expect(app, contains("supplier['full_name']"));
    expect(app, contains("_directoryRatings[profileId]?['average']"));
    expect(app, contains('return packagePrice / packageCount;'));
  });

  test('product and supplier rows place selection, favorite, image, and name together', () {
    expect(app, contains('itemFavorite ? Icons.favorite : Icons.favorite_border'));
    expect(app, contains('Text(supplierName, maxLines: 2'));
    expect(app, contains("fontFamily: 'Tajawal'"));
    expect(app, contains('Image.network(logoUrl, width: 44, height: 44, fit: BoxFit.cover'));
    expect(app, contains("child: Text('عرض'"));
    expect(app, contains('سعر الصنف:'));
    expect(app, contains('سعر العرض:'));
  });

  test('ERP supplier offers are grouped by exact master item and never cross brands', () {
    final service = File('lib/services/product_service.dart').readAsStringSync();
    expect(service, contains("from('erp_supplier_marketplace_offers')"));
    expect(service, contains("'supplier_id,item_id,item_name,base_unit,sale_price,offer_price,min_quantity,max_quantity,supplier_name,minimum_invoice,maximum_invoice,price_policy,supplier_logo_url,item_is_active,sale_unit_level_1_allowed,sale_unit_level_2_allowed,sale_unit_level_3_allowed'"));
    expect(service, contains("from('supplier_directory')"));
    expect(service, contains(".eq('full_name', 'سلسلة')"));
    expect(service, contains("'supplier_name': silsila['full_name'] ?? 'سلسلة'"));
    expect(app, contains("final masterItemId = (product.masterItemId ?? '').trim();"));
    expect(app, contains("return 'erp:\$masterItemId';"));
    expect(app, contains('clean(product.brand)'));
    expect(app, isNot(contains('RegExp.escape(brandName)')));
    expect(app, contains('final itemSelectionProduct = offers.isNotEmpty ? offers.first : product;'));
    expect(app, contains('price: packagePrice * unitFactor'));
  });

  test('Silsila virtual supplier does not duplicate its linked ERP party offer', () {
    expect(productService, contains("final silsilaName = (silsila['full_name'] ?? 'سلسلة')"));
    expect(productService, contains("offerSupplierName.contains(silsilaName)"));
    expect(productService, contains('virtual all-master-items policy'));
  });

  test('Silsila virtual supplier uses only columns exposed by the public directory view', () {
    final start = productService.indexOf("from('supplier_directory')");
    final end = productService.indexOf("if (silsilaRows is List", start);
    final lookup = productService.substring(start, end);
    expect(lookup, contains(".select('id,full_name')"));
    expect(lookup, contains(".eq('full_name', 'سلسلة')"));
    expect(lookup, isNot(contains("'avatar_url'")));
    expect(lookup, isNot(contains(".eq('role'")));
    expect(lookup, isNot(contains(".eq('account_status'")));
    expect(productService, contains("from('supplier_public_details')"));
    expect(productService, contains("'supplier_logo_url': silsilaLogoUrl"));
  });

  test('changing the selected unit converts cart quantity and supplier limits', () {
    expect(app, contains('double _catalogUnitFactor(Product product, String? unitName)'));
    expect(app, contains('int _catalogMinimumForSelectedUnit(Product product)'));
    expect(app, contains('int? _catalogMaximumForSelectedUnit(Product product)'));
    expect(app, contains('currentQuantity * previousFactor / nextFactor'));
    expect(app, contains('final unitFactor = _catalogUnitFactor(product, selectedUnit);'));
  });

  test('ERP supplier cards and item links can maintain the displayed limits', () {
    expect(erpPartiesScreen, contains("'minimum_invoice','maximum_invoice'"));
    expect(erpPartiesScreen, contains("'price_policy': selectedPricePolicy"));
    expect(erpPartiesScreen, contains('أقصى قيمة فاتورة'));
    expect(supplierItemDialog, contains("'offer_price': offerPrice"));
    expect(supplierItemDialog, contains("'min_quantity': minQuantity"));
    expect(supplierItemDialog, contains("'max_quantity': maxQuantity"));
    expect(supplierItemDialog, contains('سعر العرض'));
    expect(supplierItemDialog, contains('أقصى كمية'));
    expect(erpPartiesScreen, contains("'logo_url': fields['logo_url']"));
    expect(app, contains("supplierLogoUrl: (row['supplier_logo_url']"));
  });

  test('all registered brands remain visible by activity even without published products', () {
    expect(app, contains('Widget _catalogAllActivitiesBrandIndex()'));
    // The grouped all-activities brand panel was intentionally removed from the visible catalog.
    expect(app, isNot(contains('_catalogAllActivitiesBrandIndex(),')));
    expect(app, contains("client.from('erp_brands')"));
    expect(app, contains(".eq('company_id', '47278c99-7743-4dd4-9ce6-d11f28e02504')"));
    expect(app, contains(".eq('is_active', true).eq('show_in_app', true).limit(3000)"));
    expect(app, contains("_activityDisplayNames[code]"));
    expect(app, contains("a.value['display_order']"));
    expect(app, contains("a.value['brand_code']"));
    expect(app, contains('لا توجد أصناف منشورة'));
    expect(app, contains("logo_data,logo_mime_type"));
    expect(app, contains('Uint8List? _catalogBrandLogoBytes(String brand)'));
    expect(app, contains('Widget _catalogBrandArtwork(String brand)'));
    expect(app, contains('expandedCatalogBrands.add(brandKey)'));
    expect(app, contains('if (hideCategoryImages) return const SizedBox.shrink();'));
    expect(app, contains('final size = enlargeCategoryImages ? 66.0 : 38.0;'));
  });

  test('category and brand checkbox rows use matching plain item counts before images', () {
    expect(app, contains(r"'${productsInCategory.length} صنف'"));
    expect(app, contains("fontFamily: 'Tajawal',\n                                  fontSize: 11,"));
    expect(app, contains("textDirection: TextDirection.ltr,\n                            mainAxisSize: MainAxisSize.min,"));
    expect(app, contains("_categoryArtwork(category, size: enlargeCategoryImages ? 92 : 46)"));
    expect(app, contains("textDirection: TextDirection.ltr,\n                    mainAxisSize: MainAxisSize.min,"));
    expect(app, contains("fontFamily: 'Tajawal', fontSize: 11,\n                          color: Colors.black54, fontWeight: FontWeight.w600)),"));
    expect(app, contains(r"Text('${products.length} صنف'"));
    final categoryRow = app.indexOf(r"'${productsInCategory.length} صنف'");
    final categoryImage = app.indexOf("_categoryArtwork(category, size: enlargeCategoryImages ? 92 : 46)", categoryRow);
    expect(categoryRow, greaterThan(0));
    expect(categoryImage, greaterThan(categoryRow));
    expect(app.substring(categoryRow, categoryImage), isNot(contains("SizedBox(height: 3)")));
  });

  test('all-items supplier mode preselects every item and validates before disabling old links', () {
    expect(supplierItemDialog, contains("if (mode == 'all')"));
    expect(supplierItemDialog, contains("selectedItems.addAll(items.map((item) => s(item['id']))"));
    expect(supplierItemDialog, contains('final preparedLinks = <Map<String, dynamic>>[];'));
    expect(supplierItemDialog, contains("for (final link in preparedLinks)"));
    expect(
      supplierItemDialog.indexOf('final preparedLinks'),
      lessThan(supplierItemDialog.indexOf("update({'is_active': false})")),
    );
    expect(
      supplierItemDialog.indexOf("upsert(link, onConflict: 'company_id,supplier_id,item_id')"),
      lessThan(supplierItemDialog.indexOf("update({'is_active': false})")),
    );
    expect(supplierItemDialog, contains('استيراد Excel'));
    expect(supplierItemDialog, contains('كود الصنف لدى المورد'));
  });

  test('supplier cards show order limits and the negotiation policy', () {
    expect(app, contains("term('أقل قيمة فاتورة', minimumInvoice, money: true)"));
    expect(app, contains("term('أقصى قيمة فاتورة', maximumInvoice, money: true)"));
    expect(app, contains(r"term('أقل كمية للصنف', '${_catalogMinimumForSelectedUnit(offerProduct)} ${_catalogProductUnits[key] ?? offerProduct.unit}')"));
    expect(app, contains("_catalogMaximumForSelectedUnit(offerProduct)"));
    expect(app, contains("'غير محدد'"));
    expect(app, contains("negotiationAllowed ? 'مسموح' : 'الأسعار نهائية'"));
    expect(supplierService, contains('maximum_invoice'));
    expect(supplierDetailsService, contains("'maximum_invoice': maximumInvoice"));
    expect(supplierProductService, contains("'max_quantity': maxQuantity"));
    expect(productService, contains('minimum_quantity, max_quantity'));
  });
  test('supplier sale-unit permissions are stored per item and rendered per actual unit level', () {
    expect(supplierItemDialog, contains('sale_unit_level_1_allowed'));
    expect(supplierItemDialog, contains('sale_unit_level_2_allowed'));
    expect(supplierItemDialog, contains('sale_unit_level_3_allowed'));
    expect(supplierItemDialog, contains('_saleUnitControls(id)'));
    expect(supplierItemDialog, contains('width: 122'));
    expect(supplierItemDialog, contains('const SizedBox(width: 2)'));
    expect(productService, contains("'sale_unit_level_1_allowed': row['sale_unit_level_1_allowed'] ?? true"));
    expect(app, contains('saleUnitLevel1Allowed'));
    expect(app, contains('saleUnitLevel2Allowed'));
    expect(app, contains('saleUnitLevel3Allowed'));
    expect(app, contains('_catalogSaleUnitAllowed'));
    expect(app, contains('Icons.check_circle'));
    expect(app, contains('Icons.cancel'));
  });

  test('item unit labels use only saved unit levels and direct inner quantities', () {
    expect(app, contains('String _catalogUnitChain(Product product, {int? fromLevel})'));
    expect(app, contains(r"'$unitName=$count×$nextName'"));
    expect(app, contains('_catalogUnitChain(product)'));
    expect(app, contains('return SizedBox(width: 124'));
    expect(app, contains('_catalogUnitOptionLabel(product, unit)'));
    expect(app, contains('if (options.isEmpty) return const SizedBox.shrink()'));
    expect(productService, contains("'unit': item['base_unit'] ?? ''"));
  });

  test('supplier detail loads every ERP supplier item beyond the first 500 rows', () {
    final start = app.indexOf('class _SupplierDetailScreenState');
    final end = app.indexOf('class SupplierProductsScreen', start);
    final supplierDetail = app.substring(start, end);
    expect(supplierDetail, contains('const pageSize = 500;'));
    expect(supplierDetail, contains('.range(offset, offset + pageSize - 1)'));
    expect(supplierDetail, contains(".order('item_id')"));
    expect(app, contains('limit: 5000,'));
  });

  test('main catalog and ERP master service page through the full visible catalog', () {
    expect(app, contains('limit: 5000,'));
    expect(productService, contains('.range(pageOffset, pageEnd)'));
    expect(productService, contains('const itemPageSize = 500;'));
    expect(productService, contains('catalogFetchPageSize = 500'));
    expect(productService, contains('limit > 5000'));
    expect(productService, contains('const supplierPageSize = 500;'));
    expect(productService, contains('const supplierItemBatchSize = 100;'));
    expect(productService, contains('.inFilter(\'item_id\', itemIdBatch)'));
    expect(productService, contains('.range(offset, offset + supplierPageSize - 1)'));
    expect(productService, contains('rawItems.removeWhere'));
    expect(productService, isNot(contains('.limit(2000)')));
  });

  test('supplier preview respects category rules, category visibility and stock-only mode', () {
    expect(erpPartiesScreen, contains("select('selection_mode,stock_only')"));
    expect(erpPartiesScreen, contains("from('erp_supplier_category_rules')"));
    expect(erpPartiesScreen, contains("selectedCategoryIds.contains(categoryId)"));
    expect(erpPartiesScreen, contains("visibleCategoryIds.contains(categoryId)"));
  });

  test('supplier order terms and pricing policy use larger Tajawal text', () {
    expect(app, contains("fontFamily: 'Tajawal', fontSize: 11.5, height: 1.25"));
    expect(app, contains("fontWeight: FontWeight.w600)),"));
    expect(app, contains("negotiationAllowed ? 'مسموح' : 'الأسعار نهائية'"));
  });

}
