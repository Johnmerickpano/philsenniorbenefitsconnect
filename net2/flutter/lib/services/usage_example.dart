// NET2 guide, section 14 steps 4 and 5: how to call ApiService from a screen.
// These are snippets to paste inside your login/register button's onPressed.
import 'api_service.dart';

Future<void> onLoginPressed(String email, String password) async {
  final result = await ApiService.login(email, password);

  if (result.containsKey('token')) {
    print('Login successful');
    // Save the token with flutter_secure_storage, not SharedPreferences.
    print(result['token']);
  } else {
    print(result['message']);
  }
}

Future<void> onRegisterPressed(String fullname, String email, String password) async {
  final result = await ApiService.register(fullname, email, password);
  print(result['message']);
}
