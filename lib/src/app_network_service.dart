


import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:network_module/src/local_storage.dart';
import 'package:network_module/src/response_data.dart';
import 'package:network_module/src/server_variables.dart';
import 'package:network_module/src/token_enum.dart';
import 'package:get_storage/get_storage.dart';


class AppNetworkService {
  AppNetworkService._internal() {
    initialization();
  }

  static AppNetworkService? _instance;
  static AppNetworkService get instance {
    _instance ??= AppNetworkService._internal();
    return _instance!;
  }

  String _BASE_URL = baseApiUrl;
  String _TOKEN = "";
  final LocalStorage _localStorage = LocalStorage();
  late final Dio dio;

  String get baseUrl => _BASE_URL;
  String get token => _TOKEN;

  void switchBaseUrl(String newUrl) {
    _BASE_URL = newUrl;
    dio.options.baseUrl = newUrl;
    if (kDebugMode) {
      print('Base URL switched to: $newUrl');
    }
  }

  void updateToken(TokenEnum tokenEnum) {
    switch (tokenEnum) {
      case TokenEnum.BRANCH_TOKEN:
        _TOKEN = branchToken;
        break;
      case TokenEnum.LOCAL_TOKEN:
        final token = _localStorage.getToken();
        _TOKEN = token != null ? "Bearer $token" : "";
        break;
      case TokenEnum.OTP_TOKEN:
        _TOKEN = otpToken;
        break;
      case TokenEnum.NO_TOKEN:
        _TOKEN = "";
        break;
    }

    if (kDebugMode) {
      print('Token updated: ${tokenEnum.name}');
      print('Token updated: ${_localStorage.getToken()}');
    }
  }

  void useMasterUrlForBranch() {
    switchBaseUrl(baseApiUrl);
    updateToken(TokenEnum.BRANCH_TOKEN);
  }

  void useOtpUrl(String otpUrl) {
    switchBaseUrl(otpUrl);
    updateToken(TokenEnum.OTP_TOKEN);
  }

  void useMasterUrlForLocal() {
    switchBaseUrl(baseApiUrl);
    updateToken(TokenEnum.LOCAL_TOKEN);
  }

  void initialization() async {
    await GetStorage.init();
    final option = BaseOptions(
      baseUrl: _BASE_URL,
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

      if (_TOKEN.isNotEmpty) {
        headers['Authorization'] = _TOKEN;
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
            // _handleUnauthorized();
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
            'branch-name': BRANCH,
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
            'branch-name': BRANCH,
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
      final response = await dio.delete(
        path,
        data: body,
        queryParameters: queryParameters,
        options: Options(
          headers: {
            ...dio.options.headers,
            'branch-name': BRANCH,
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
      final response = await dio.post(
        path,
        data: formData,
        options: Options(
          headers: {
            ...dio.options.headers,
            'Content-Type': 'multipart/form-data',
            'branch-name': BRANCH,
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
      final response = await dio.put(
        path,
        data: formData,
        options: Options(
          headers: {
            ...dio.options.headers,
            'Content-Type': 'multipart/form-data',
            'branch-name': BRANCH,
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

  void _handleUnauthorized({required Function onNavigate, required GlobalKey<NavigatorState> navigatorKey}) {
    try {
      _localStorage.eraseData();
      useMasterUrlForBranch();
      final context = navigatorKey.currentContext;
      if (context != null) {
        onNavigate();
      }
    } catch (e) {
      if (kDebugMode) print('Error handling unauthorized: $e');
    }
  }
}