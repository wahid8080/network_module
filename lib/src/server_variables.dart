
import "package:flutter/foundation.dart";

String getBaseUrl(){
  if (kDebugMode) {
    return "https://hr.sindabad.com/";
  }else{
    return "https://hr.sindabad.com/";
  }
}

String baseApiUrl = "${getBaseUrl()}api/";
const String branchToken = "Bearer pyd692pl3bb4zk32k2izpktt6262nvawWerdab";
const String otpToken = "QZv#jCm#5fGVsg2ko6fE4r77pk2i%yd";
const String offersApiToken = "dfT56QgViT#rTfDgOO96fB-erDgfGHHb@";
const String offersBaseUrl = "https://offers.sindabad.com/api/";

const String BRANCH = "ms_sindabad";

const String version = "1.0.3";