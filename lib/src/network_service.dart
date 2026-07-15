

class NetworkService {
  /*
   * NetworkService()
   * ----------------
   * This is the default (public) constructor.
   * It can be accessed from anywhere in the project.
   * Every time you call NetworkService(), a new object is created.
   *
   * Example:
   * final a = NetworkService();
   * final b = NetworkService();
   *
   * Here, 'a' and 'b' are two different objects.

   * NetworkService._internal()
   * --------------------------
   * This is a private named constructor.
   * It can only be accessed inside this library/file.
   * Other files cannot create a new instance using this constructor.
   */

  // The only instance of NetworkService.
  static final NetworkService _instance = NetworkService._internal();

  // Factory constructor.
  // Instead of creating a new object, it always returns
  // the same instance stored in '_instance'.
  factory NetworkService() {
    return _instance;
  }

  NetworkService._internal();

  String? baseUrl;
  String? token;
  Map<String, String>? header;

  init({String? baseUrl, String? token, Map<String,String>? header}){
    this.baseUrl = baseUrl;
    this.header = header;
    this.token = token;
  }

}
