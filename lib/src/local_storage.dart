import 'package:get_storage/get_storage.dart';

class LocalStorage{

  final String tokenKey = "token";
  final box = GetStorage();

  void setToken(String token){
    box.write(tokenKey, token);
  }

  String? getToken(){
    return box.read(tokenKey);
  }

  void eraseData(){
    box.erase();
  }
}