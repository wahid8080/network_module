


import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:network_module/src/local_storage.dart';
import 'package:network_module/src/network_config.dart';
import 'package:network_module/src/response_data.dart';
import 'package:network_module/src/token_enum.dart';
import 'package:get_storage/get_storage.dart';


class AppNetworkService {
  AppNetworkService._internal(this._config) {
    _baseUrl = _config.baseUrl;
    _initFuture = _initialize();
  }

  static AppNetworkService? _instance;

  /// Must be called once, before [instance] is first accessed (typically in
  /// `main()`), with the environment values owned by the app: base URL,
  /// tokens, and branch identifier.
  static void configure(NetworkConfig config) {
    _instance = AppNetworkService._internal(config);
  }

  static AppNetworkService get instance {
    final instance = _instance;
    if (instance == null) {
      throw StateError(
        'AppNetworkService.configure() must be called before AppNetworkService.instance is used.',
      );
    }
    return instance;
  }

  /// Optional hook the consuming app can set to react to a 401 (e.g. navigate to login).
  static void Function()? onUnauthorized;

  final NetworkConfig _config;
  late String _baseUrl;
  String _token = "";
  final LocalStorage _localStorage = LocalStorage();
  late final Dio dio;
  late final Future<void> _initFuture;

  /// Resolves once [dio] has been fully initialized. Awaited internally by
  /// every request method so calls made immediately after app start never
  /// race the async setup in [_initialize].
  Future<void> get ready => _initFuture;

  String get baseUrl => _baseUrl;
  String get token => _token;

  void switchBaseUrl(String newUrl) {
    _baseUrl = newUrl;
    dio.options.baseUrl = newUrl;
    if (kDebugMode) {
      print('Base URL switched to: $newUrl');
    }
  }

  void updateToken(TokenEnum tokenEnum) {
    switch (tokenEnum) {
      case TokenEnum.branchToken:
        _token = _config.branchToken;
        break;
      case TokenEnum.localToken:
        final token = _localStorage.getToken();
        _token = token != null ? "Bearer $token" : "";
        break;
      case TokenEnum.otpToken:
        _token = _config.otpToken;
        break;
      case TokenEnum.noToken:
        _token = "";
        break;
    }

    if (kDebugMode) {
      print('Token updated: ${tokenEnum.name}');
      print('Token updated: ${_localStorage.getToken()}');
    }
  }

  void useMasterUrlForBranch() {
    switchBaseUrl(_config.baseUrl);
    updateToken(TokenEnum.branchToken);
  }

  void useOtpUrl(String otpUrl) {
    switchBaseUrl(otpUrl);
    updateToken(TokenEnum.otpToken);
  }

  void useMasterUrlForLocal() {
    switchBaseUrl(_config.baseUrl);
    updateToken(TokenEnum.localToken);
  }

  Future<void> _initialize() async {
    await GetStorage.init();
    final option = BaseOptions(
      baseUrl: _baseUrl,
      connectTimeout: const Duration(seconds: 60),
      receiveTimeout: const Duration(seconds: 60),
      headers: initHeader(),
    );

    dio = Dio(option);

    var logInterceptor = LogInterceptor(
      request: true,
      requestHeader: true,
      requestBody: true,
      responseBody: true,
      responseHeader: true,
    );

    var interceptorWrapper = InterceptorsWrapper(
      onRequest: (options, handler) async {
        try {
          options.headers.addAll(initHeader());
          handler.next(options);
          if (kDebugMode) {
            print('┌────── Request ──────');
            print('│ URL: ${options.uri}');
            print('│ Method: ${options.method}');
            print('│ Headers: ${options.headers}');
            print('│ Query Params: ${options.queryParameters}');
            print('│ Body: ${options.data}');
            print('└────────────────────');
          }
        } catch (e) {
          handler.reject(
            DioException(
              requestOptions: options,
              error: 'Failed to set headers: $e',
            ),
          );
        }
      },
      onResponse: (response, handler) {
        handler.next(response);
      },
      onError: (error, handler) async {
        _handleInterceptorError(error);
        handler.next(error);
      },
    );

    dio.interceptors.addAll([logInterceptor, interceptorWrapper]);
  }

  Map<String, String> initHeader() {
    try {
      final headers = {
        "accept": "application/json",
        "Content-Type": "application/json",
      };

      if (_token.isNotEmpty) {
        headers['Authorization'] = _token;
      }

      return headers;
    } catch (e) {
      if (kDebugMode) {
        print('Error getting token: $e');
      }
      return {
        "accept": "application/json",
        "Content-Type": "application/json",
      };
    }
  }

  void _handleInterceptorError(DioException error) {
    if (kDebugMode) {
      String errorMsg;
      switch (error.type) {
        case DioExceptionType.connectionTimeout:
          errorMsg = "Connection Timeout";
          break;
        case DioExceptionType.receiveTimeout:
          errorMsg = 'Receive Timeout';
          break;
        case DioExceptionType.sendTimeout:
          errorMsg = 'Send Timeout';
          break;
        case DioExceptionType.connectionError:
          errorMsg = 'Connection Error';
          break;
        default:
          errorMsg = 'Network Error: ${error.message}';
      }
      print('Interceptor Error: $errorMsg');
    }
  }

  String _extractErrorMessage(DioException exception) {
    if (exception.response?.data != null) {
      try {
        final data = exception.response!.data;
        if (data is Map<String, dynamic>) {
          return data['message'] ?? data['error'] ?? 'Unknown error';
        }
        if (data is String) {
          return data;
        }
      } catch (e) {
        if (kDebugMode) print('Error extracting message: $e');
      }
    }
    return exception.message ?? 'Something went wrong';
  }

  ResponseData errorHandle({required DioException exception}) {
    final errorMessage = _extractErrorMessage(exception);

    if (exception.response != null) {
      final statusCode = exception.response!.statusCode;

      switch (statusCode) {
        case 401:
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _handleUnauthorized();
          });
          return ResponseData(
            error: true,
            message: "Session expired. Please login again",
            statusCode: statusCode,
          );

        case 403:
          return ResponseData(
            error: true,
            message: "Access forbidden",
            statusCode: statusCode,
          );

        case 404:
          return ResponseData(
            error: true,
            message: errorMessage,
            statusCode: statusCode,
          );

        case 422:
          return ResponseData(
            error: true,
            message: errorMessage,
            statusCode: statusCode,
          );

        case 500:
          return ResponseData(
            error: true,
            message: "Internal server error",
            statusCode: statusCode,
          );

        default:
          return ResponseData(
            error: true,
            message: errorMessage,
            statusCode: statusCode,
          );
      }
    } else {
      String networkError;
      switch (exception.type) {
        case DioExceptionType.connectionTimeout:
          networkError = "Connection timeout. Please check your internet connection.";
          break;
        case DioExceptionType.receiveTimeout:
          networkError = "Server response timeout. Please try again.";
          break;
        case DioExceptionType.sendTimeout:
          networkError = "Request timeout. Please try again.";
          break;
        case DioExceptionType.connectionError:
          networkError = "No internet connection. Please check your network.";
          break;
        default:
          networkError = "Network error occurred. Please try again.";
      }

      return ResponseData(error: true, message: networkError);
    }
  }

  Future<ResponseData> get<T>(String path, {Map<String, dynamic>? queryParameters}) async {
    try {
      await _initFuture;
      final response = await dio.get(path, queryParameters: queryParameters);

      if (_isSuccessResponse(response.statusCode)) {
        return ResponseData<T>(
          data: response.data,
          error: false,
          message: _extractBodyMessage(response.data, fallback: response.statusMessage),
          statusCode: response.statusCode,
        );
      } else {
        return ResponseData<T>(
          error: true,
          message: _extractBodyMessage(response.data, fallback: 'Request failed'),
          statusCode: response.statusCode,
        );
      }
    } on DioException catch (e) {
      return errorHandle(exception: e);
    } catch (e) {
      return ResponseData<T>(
        error: true,
        message: "Unexpected error: ${e.toString()}",
      );
    }
  }

  Future<ResponseData> post<T>(String path, {dynamic body, Map<String, dynamic>? queryParameters}) async {
    try {
      await _initFuture;
      dynamic requestData = body;

      if (body is Map<String, String>) {
        requestData = json.encode(body);
      }

      final response = await dio.post(
        path,
        data: requestData,
        queryParameters: queryParameters,
        options: Options(
          headers: {
            ...dio.options.headers,
            'branch-name': _config.branch,
          },
        ),
      );

      if (_isSuccessResponse(response.statusCode)) {
        return ResponseData<T>(
          data: response.data,
          error: false,
          message: _extractBodyMessage(response.data, fallback: response.statusMessage),
          statusCode: response.statusCode,
        );
      } else {
        return ResponseData<T>(
          error: true,
          message: _extractBodyMessage(response.data, fallback: 'Request failed'),
          statusCode: response.statusCode,
        );
      }
    } on DioException catch (e) {
      return errorHandle(exception: e);
    } catch (e) {
      return ResponseData<T>(
        error: true,
        message: "Unexpected error: ${e.toString()}",
      );
    }
  }

  Future<ResponseData> put<T>(String path, {dynamic body, Map<String, dynamic>? queryParameters}) async {
    try {
      await _initFuture;
      dynamic requestData = body;

      if (body is Map<String, String>) {
        requestData = json.encode(body);
      }

      final response = await dio.put(
        path,
        data: requestData,
        queryParameters: queryParameters,
        options: Options(
          headers: {
            ...dio.options.headers,
            'branch-name': _config.branch,
          },
        ),
      );

      if (_isSuccessResponse(response.statusCode)) {
        return ResponseData<T>(
          data: response.data,
          error: false,
          message: _extractBodyMessage(response.data, fallback: response.statusMessage),
          statusCode: response.statusCode,
        );
      } else {
        return ResponseData<T>(
          error: true,
          message: _extractBodyMessage(response.data, fallback: 'Request failed'),
          statusCode: response.statusCode,
        );
      }
    } on DioException catch (e) {
      return errorHandle(exception: e);
    } catch (e) {
      return ResponseData<T>(
        error: true,
        message: "Unexpected error: ${e.toString()}",
      );
    }
  }

  Future<ResponseData> delete<T>(String path, {dynamic body, Map<String, dynamic>? queryParameters}) async {
    try {
      await _initFuture;
      final response = await dio.delete(
        path,
        data: body,
        queryParameters: queryParameters,
        options: Options(
          headers: {
            ...dio.options.headers,
            'branch-name': _config.branch,
          },
        ),
      );

      if (_isSuccessResponse(response.statusCode)) {
        return ResponseData<T>(
          data: response.data,
          error: false,
          message: _extractBodyMessage(response.data, fallback: response.statusMessage),
          statusCode: response.statusCode,
        );
      } else {
        return ResponseData<T>(
          error: true,
          message: _extractBodyMessage(response.data, fallback: 'Request failed'),
          statusCode: response.statusCode,
        );
      }
    } on DioException catch (e) {
      return errorHandle(exception: e);
    } catch (e) {
      return ResponseData<T>(
        error: true,
        message: "Unexpected error: ${e.toString()}",
      );
    }
  }

  String _extractBodyMessage(dynamic data, {String? fallback}) {
    if (data is Map<String, dynamic>) {
      final msg = data['message'] ?? data['msg'] ?? data['error'];
      if (msg != null) return msg.toString();
    }
    return fallback ?? 'Something went wrong';
  }
  void showResponseMessage(ResponseData response) {
    final String message = response.message ?? 'Something went wrong';
    Fluttertoast.showToast(
      msg: message,
      toastLength: Toast.LENGTH_SHORT,
      gravity: ToastGravity.BOTTOM,
    );
  }

  bool _isSuccessResponse(int? statusCode) {
    return statusCode != null && statusCode >= 200 && statusCode < 300;
  }

  Future<ResponseData> postMultipart<T>(String path, {required FormData formData}) async {
    try {
      await _initFuture;
      final response = await dio.post(
        path,
        data: formData,
        options: Options(
          headers: {
            ...dio.options.headers,
            'Content-Type': 'multipart/form-data',
            'branch-name': _config.branch,
          },
        ),
      );

      if (_isSuccessResponse(response.statusCode)) {
        return ResponseData<T>(
          data: response.data,
          error: false,
          message: _extractBodyMessage(response.data, fallback: response.statusMessage),
          statusCode: response.statusCode,
        );
      } else {
        return ResponseData<T>(
          error: true,
          message: _extractBodyMessage(response.data, fallback: 'Request failed'),
          statusCode: response.statusCode,
        );
      }
    } on DioException catch (e) {
      return errorHandle(exception: e);
    } catch (e) {
      return ResponseData<T>(
        error: true,
        message: "Unexpected error: ${e.toString()}",
      );
    }
  }
  Future<ResponseData> putMultipart<T>(String path, {required FormData formData}) async {
    try {
      await _initFuture;
      final response = await dio.put(
        path,
        data: formData,
        options: Options(
          headers: {
            ...dio.options.headers,
            'Content-Type': 'multipart/form-data',
            'branch-name': _config.branch,
          },
        ),
      );

      if (_isSuccessResponse(response.statusCode)) {
        return ResponseData<T>(
          data: response.data,
          error: false,
          message: _extractBodyMessage(response.data, fallback: response.statusMessage),
          statusCode: response.statusCode,
        );
      } else {
        return ResponseData<T>(
          error: true,
          message: _extractBodyMessage(response.data, fallback: 'Request failed'),
          statusCode: response.statusCode,
        );
      }
    } on DioException catch (e) {
      return errorHandle(exception: e);
    } catch (e) {
      return ResponseData<T>(
        error: true,
        message: "Unexpected error: ${e.toString()}",
      );
    }
  }

  void _handleUnauthorized() {
    try {
      _localStorage.eraseData();
      useMasterUrlForBranch();
      onUnauthorized?.call();
    } catch (e) {
      if (kDebugMode) print('Error handling unauthorized: $e');
    }
  }
}