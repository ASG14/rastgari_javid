import 'package:backend/src/core/auth/bearer_auth.dart';
import 'package:backend/src/core/di/app_services.dart';
import 'package:backend/src/features/media/application/media_delivery_handler.dart';
import 'package:backend/src/features/media/application/media_read_service.dart';
import 'package:backend/src/features/media/data/media_read_repository.dart';
import 'package:dart_frog/dart_frog.dart';

final mediaReadService = MediaReadService(
  repository: const MediaReadRepository(),
  storage: appServices.mediaStorage,
);

final mediaDeliveryHandler = MediaDeliveryHandler(
  mediaReadService: mediaReadService,
  resolveUserId: optionalUserIdFor,
);

/// Delivers an authorized media asset or one of its variants.
Future<Response> onRequest(
  RequestContext context,
  String assetId,
) {
  return mediaDeliveryHandler.handle(
    request: context.request,
    assetId: assetId,
  );
}
