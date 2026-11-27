import 'dart:async';
import 'dart:io' show Platform;

import 'package:in_app_purchase/in_app_purchase.dart';

import '../app/state.dart';

class IapService {
  IapService._();
  static final IapService instance = IapService._();

  // Su App Store Connect il mensile e' stato creato con un refuso nell'ID
  // (non modificabile). Su Android l'ID e' quello corretto.
  static final String monthlyId = Platform.isIOS
      ? 'quantoposso_pro_montlhy_v2'
      : 'quantoposso_pro_monthly_v2';
  static const String yearlyId = 'quantoposso_pro_yearly_v2';

  final InAppPurchase _iap = InAppPurchase.instance;

  StreamSubscription<List<PurchaseDetails>>? _subscription;
  List<ProductDetails> _products = [];

  ProductDetails? get monthlyProduct {
    try {
      return _products.firstWhere((p) => p.id == monthlyId);
    } catch (_) {
      return null;
    }
  }

  ProductDetails? get yearlyProduct {
    try {
      return _products.firstWhere((p) => p.id == yearlyId);
    } catch (_) {
      return null;
    }
  }

  Future<void> reloadProducts() async {
  final available = await _iap.isAvailable();
  print('IAP RELOAD AVAILABLE -> $available');

  if (!available) {
    _products = [];
    return;
  }

  final response = await _iap.queryProductDetails({
    monthlyId,
    yearlyId,
  });

  print('IAP RELOAD FOUND -> ${response.productDetails.map((e) => e.id).toList()}');
  print('IAP RELOAD NOT FOUND -> ${response.notFoundIDs}');
  print('IAP RELOAD ERROR -> ${response.error}');

  _products = response.productDetails;

  print('MONTHLY LOADED -> ${monthlyProduct?.id}');
  print('YEARLY LOADED -> ${yearlyProduct?.id}');
}

  Future<void> init(AppState state) async {
    await _subscription?.cancel();
    _subscription = null;

    final available = await _iap.isAvailable();
    print('IAP AVAILABLE -> $available');

    if (!available) {
      print('IAP non disponibile su questo device/account');
      return;
    }

await reloadProducts();

for (final product in _products) {
  print('PRODUCT -> ${product.id}');
  print('PRICE -> ${product.price}');
  print('RAW PRICE -> ${product.rawPrice}');
  print('CURRENCY CODE -> ${product.currencyCode}');
}

    _subscription = _iap.purchaseStream.listen(
      (purchases) async {
        for (final purchase in purchases) {
          print('IAP STATUS -> ${purchase.productID} | ${purchase.status}');
          print('IAP ERROR -> ${purchase.error}');

          switch (purchase.status) {
            case PurchaseStatus.pending:
              print('Acquisto in attesa...');
              break;

            case PurchaseStatus.purchased:
              print('Acquisto completato');
              await _handlePurchase(purchase, state);
              break;

            case PurchaseStatus.restored:
              print('Acquisto ripristinato');
              await _handlePurchase(purchase, state);
              break;

            case PurchaseStatus.error:
              print('Errore acquisto: ${purchase.error}');
              break;

            case PurchaseStatus.canceled:
              print('Acquisto annullato');
              break;
          }

          if (purchase.pendingCompletePurchase) {
            print('Completo acquisto pendente...');
            await _iap.completePurchase(purchase);
          }
        }
      },
      onError: (e) {
        print('PURCHASE STREAM ERROR -> $e');
      },
      onDone: () {
        print('PURCHASE STREAM CHIUSO');
      },
    );
  }

  Future<void> _handlePurchase(
    PurchaseDetails purchase,
    AppState state,
  ) async {
    final now = DateTime.now();

    print('HANDLE PURCHASE -> ${purchase.productID}');

    if (purchase.productID == monthlyId) {
      print('Sblocco PRO mensile');
      await state.unlockPro(
        plan: 'monthly',
        expiry: now.add(const Duration(days: 30)),
      );
      return;
    }

    if (purchase.productID == yearlyId) {
      print('Sblocco PRO annuale');
      await state.unlockPro(
        plan: 'yearly',
        expiry: now.add(const Duration(days: 365)),
      );
      return;
    }

    print('Prodotto acquistato non riconosciuto: ${purchase.productID}');
  }

  Future<void> buyMonthly() async {
    final product = monthlyProduct;
    print('BUY MONTHLY -> ${product?.id}');

    if (product == null) {
      print('Prodotto mensile non trovato');
      return;
    }

    final purchaseParam = PurchaseParam(productDetails: product);

    final started = await _iap.buyNonConsumable(
      purchaseParam: purchaseParam,
    );

    print('BUY MONTHLY STARTED -> $started');
  }

  Future<void> buyYearly() async {
    final product = yearlyProduct;
    print('BUY YEARLY -> ${product?.id}');

    if (product == null) {
      print('Prodotto annuale non trovato');
      return;
    }

    final purchaseParam = PurchaseParam(productDetails: product);

    final started = await _iap.buyNonConsumable(
      purchaseParam: purchaseParam,
    );

    print('BUY YEARLY STARTED -> $started');
  }

  Future<void> restorePurchases() async {
    print('RESTORE PURCHASES -> avvio');
    await _iap.restorePurchases();
  }

  Future<void> dispose() async {
    await _subscription?.cancel();
    _subscription = null;
  }
}