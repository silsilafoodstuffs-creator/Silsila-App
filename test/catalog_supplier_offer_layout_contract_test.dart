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

  test('catalog removes supplier mode buttons and always expands supplier offers', () {
    expect(app, isNot(contains("label: 'مورد سلسلة'")));
    expect(app, isNot(contains("label: 'كل الموردين'")));
    expect(app, contains('_catalogListProduct(Product product) =>\n      _catalogSupplierOffersCard(product);'));
    expect(app, contains('_loadSupplierPublicDetails(mapped);'));
  });

  test('catalog opens with collapsed item rows and expands each item to its suppliers', () {
    expect(app, contains('bool browseCategoriesByItem = true;'));
    expect(app, contains('final expanded = expandedCatalogItems.contains(itemKey);'));
    expect(app, contains('offers.map(_catalogSupplierOfferLine)'));
    expect(app, contains('Icon(expanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down'));
    expect(app, contains('final shortLabel = shortName.length > 4 ? shortName.substring(0, 4) : shortName;'));
  });

  test('activity selector supports wrapped full activity names', () {
    expect(app, contains('BoxConstraints(maxWidth: 270)'));
    expect(app, contains('child: Text(type, maxLines: 2, softWrap: true'));
    expect(app, contains('maxLines: 2,\n                      softWrap: true,'));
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
    expect(service, contains("'supplier_id,item_id,item_name,base_unit,sale_price,offer_price,min_quantity,max_quantity,supplier_name,minimum_invoice,maximum_invoice,price_policy,supplier_logo_url,item_is_active'"));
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

  test('category checkbox row keeps item count inline immediately before its image', () {
    expect(app, contains(r"'${productsInCategory.length} صنف'"));
    expect(app, contains("fontWeight: FontWeight.w600,"));
    expect(app, contains("_categoryArtwork(category, size: enlargeCategoryImages ? 92 : 46)"));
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
    expect(app, contains("negotiationAllowed ? 'التفاوض البسيط مسموح' : 'الأسعار نهائية'"));
    expect(supplierService, contains('maximum_invoice'));
    expect(supplierDetailsService, contains("'maximum_invoice': maximumInvoice"));
    expect(supplierProductService, contains("'max_quantity': maxQuantity"));
    expect(productService, contains('minimum_quantity, max_quantity'));
  });
}
