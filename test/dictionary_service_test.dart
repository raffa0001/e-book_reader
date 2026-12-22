import 'package:dio/dio.dart';
import 'package:ebooks/features/dictionary/dictionary_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('clean strips what a selection drags along', () {
    expect(DictionaryService.clean(' “Ledger,” '), 'ledger');
    expect(DictionaryService.clean('clerk’s'), 'clerk');
    expect(DictionaryService.clean('don’t.'), 'don’t');
    expect(DictionaryService.clean('café'), 'café');
    expect(DictionaryService.clean('...'), '');
  });

  test('an unlisted word is a null result, not an error', () async {
    final Dio dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (RequestOptions o, RequestInterceptorHandler h) =>
              h.reject(
                DioException.badResponse(
                  statusCode: 404,
                  requestOptions: o,
                  response: Response<dynamic>(
                    requestOptions: o,
                    statusCode: 404,
                  ),
                ),
              ),
        ),
      );
    expect(await DictionaryService(dio: dio).lookup('1.299,50'), isNull);
  });
}
