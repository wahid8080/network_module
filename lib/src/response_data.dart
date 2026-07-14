

class ResponseData<T>{
  bool? error = true;
  String? message = "";
  int? statusCode;
  T? data;

  ResponseData({this.data, this.error, this.message, this.statusCode});
}