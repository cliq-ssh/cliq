import 'package:cliq/shared/data/store.dart';
import 'package:cliq/shared/model/app_feature.model.dart';
import 'package:cliq/shared/provider/store.provider.dart';

/// Whether [feature] is on, rebuilding when a toggleable one is switched.
bool useFeature(AppFeature feature) =>
    feature.isEnabledIn(useStore(StoreKey.features).value);
