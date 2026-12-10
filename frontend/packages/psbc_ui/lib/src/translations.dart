import 'i18n.dart';

/// English text -> Bisaya (Cebuano) / Filipino. Strings without an entry are
/// shown in English. These translations were drafted for the project and
/// SHOULD BE REVIEWED by a native speaker at OSCA before release.
const Map<String, Map<AppLanguage, String>> translations = {
  // ---------- Senior citizen app ----------
  'Here to serve you': {AppLanguage.ceb: 'Andam mo-alagad kanimo', AppLanguage.fil: 'Narito upang maglingkod'},
  'Welcome!': {AppLanguage.ceb: 'Maayong pag-abot!', AppLanguage.fil: 'Maligayang pagdating!'},
  'Access information about your senior citizen benefits and services.': {
    AppLanguage.ceb: 'Tan-awa ang impormasyon bahin sa imong mga benepisyo ug serbisyo isip senior citizen.',
    AppLanguage.fil: 'Alamin ang impormasyon tungkol sa iyong mga benepisyo at serbisyo bilang senior citizen.',
  },
  'Record lookup': {AppLanguage.ceb: 'Pagpangita sa rekord', AppLanguage.fil: 'Paghahanap ng rekord'},
  'Find your information': {
    AppLanguage.ceb: 'Pangitaa ang imong impormasyon',
    AppLanguage.fil: 'Hanapin ang iyong impormasyon',
  },
  'Enter or scan your OSCA ID to view your record.': {
    AppLanguage.ceb: 'Isulat o i-scan ang imong OSCA ID aron makita ang imong rekord.',
    AppLanguage.fil: 'Ilagay o i-scan ang iyong OSCA ID para makita ang iyong rekord.',
  },
  'The Control No. on your OSCA ID card': {
    AppLanguage.ceb: 'Ang Control No. sa imong OSCA ID card',
    AppLanguage.fil: 'Ang Control No. sa iyong OSCA ID card',
  },
  'Select your birth date': {
    AppLanguage.ceb: 'Pilia ang imong adlaw nga natawhan',
    AppLanguage.fil: 'Piliin ang iyong petsa ng kapanganakan',
  },
  'Please choose your birth date.': {
    AppLanguage.ceb: 'Palihug pilia ang imong adlaw nga natawhan.',
    AppLanguage.fil: 'Pakipili ang iyong petsa ng kapanganakan.',
  },
  'Enter your OSCA ID and choose one way to identify your record.': {
    AppLanguage.ceb: 'Isulat ang imong OSCA ID ug pili-a ang usa ka paagi aron mailhan ang imong rekord.',
    AppLanguage.fil: 'Ilagay ang iyong OSCA ID at pumili ng isang paraan para makilala ang iyong rekord.',
  },
  'OSCA ID number': {AppLanguage.ceb: 'Numero sa OSCA ID', AppLanguage.fil: 'Numero ng OSCA ID'},
  'Enter your OSCA ID': {AppLanguage.ceb: 'Isulat ang imong OSCA ID', AppLanguage.fil: 'Ilagay ang iyong OSCA ID'},
  'Scan OSCA ID card': {AppLanguage.ceb: 'I-scan ang OSCA ID card', AppLanguage.fil: 'I-scan ang OSCA ID card'},
  'Birth date': {AppLanguage.ceb: 'Petsa sa pagkatawo', AppLanguage.fil: 'Petsa ng kapanganakan'},
  'Month': {AppLanguage.ceb: 'Bulan', AppLanguage.fil: 'Buwan'},
  'Day': {AppLanguage.ceb: 'Adlaw', AppLanguage.fil: 'Araw'},
  'Year': {AppLanguage.ceb: 'Tuig', AppLanguage.fil: 'Taon'},
  'January': {AppLanguage.ceb: 'Enero', AppLanguage.fil: 'Enero'},
  'February': {AppLanguage.ceb: 'Pebrero', AppLanguage.fil: 'Pebrero'},
  'March': {AppLanguage.ceb: 'Marso', AppLanguage.fil: 'Marso'},
  'April': {AppLanguage.ceb: 'Abril', AppLanguage.fil: 'Abril'},
  'May': {AppLanguage.ceb: 'Mayo', AppLanguage.fil: 'Mayo'},
  'June': {AppLanguage.ceb: 'Hunyo', AppLanguage.fil: 'Hunyo'},
  'July': {AppLanguage.ceb: 'Hulyo', AppLanguage.fil: 'Hulyo'},
  'August': {AppLanguage.ceb: 'Agosto', AppLanguage.fil: 'Agosto'},
  'September': {AppLanguage.ceb: 'Septiyembre', AppLanguage.fil: 'Setyembre'},
  'October': {AppLanguage.ceb: 'Oktubre', AppLanguage.fil: 'Oktubre'},
  'November': {AppLanguage.ceb: 'Nobyembre', AppLanguage.fil: 'Nobyembre'},
  'December': {AppLanguage.ceb: 'Disyembre', AppLanguage.fil: 'Disyembre'},
  'Your birth date keeps others from looking up your record with your OSCA ID.': {
    AppLanguage.ceb:
        'Ang imong petsa sa pagkatawo nagpugong sa uban nga makakita sa imong rekord gamit ang imong OSCA ID.',
    AppLanguage.fil:
        'Pinipigilan ng iyong petsa ng kapanganakan ang iba na makita ang iyong rekord gamit ang iyong OSCA ID.',
  },
  'Check my record': {AppLanguage.ceb: 'Tan-awa ang akong rekord', AppLanguage.fil: 'Tingnan ang aking rekord'},
  'Checking…': {AppLanguage.ceb: 'Gisusi…', AppLanguage.fil: 'Sinusuri…'},
  'Your information is protected': {
    AppLanguage.ceb: 'Protektado ang imong impormasyon',
    AppLanguage.fil: 'Protektado ang iyong impormasyon',
  },
  'Never share your OSCA ID or personal information with other people.': {
    AppLanguage.ceb: 'Ayaw ipaambit ang imong OSCA ID o personal nga impormasyon sa ubang tawo.',
    AppLanguage.fil: 'Huwag ibahagi ang iyong OSCA ID o personal na impormasyon sa ibang tao.',
  },
  'Please enter your OSCA ID, or scan your OSCA ID card.': {
    AppLanguage.ceb: 'Palihug isulat ang imong OSCA ID, o i-scan ang imong OSCA ID card.',
    AppLanguage.fil: 'Pakilagay ang iyong OSCA ID, o i-scan ang iyong OSCA ID card.',
  },
  'Please choose your birth month, day and year.': {
    AppLanguage.ceb: 'Palihug pilia ang bulan, adlaw ug tuig sa imong pagkatawo.',
    AppLanguage.fil: 'Pakipili ang buwan, araw at taon ng iyong kapanganakan.',
  },
  'No internet connection. Please check your mobile data or Wi-Fi and try again.': {
    AppLanguage.ceb: 'Walay koneksyon sa internet. Palihug susiha ang imong mobile data o Wi-Fi ug sulayi pag-usab.',
    AppLanguage.fil: 'Walang koneksyon sa internet. Pakisuri ang iyong mobile data o Wi-Fi at subukan muli.',
  },
  'We could not find a record with that OSCA ID and birth date. Please check both and try again, or visit the OSCA office.':
      {
        AppLanguage.ceb: 'Wala mi makakita og rekord nga adunay ana nga OSCA ID ug petsa sa pagkatawo. Palihug susiha ang duha ug sulayi pag-usab, o bisitaha ang opisina sa OSCA.',
        AppLanguage.fil: 'Wala kaming nahanap na rekord na may ganitong OSCA ID at petsa ng kapanganakan. Pakisuri ang dalawa at subukan muli, o bumisita sa opisina ng OSCA.',
      },
  'Too many tries for this OSCA ID. Please wait {time}, or visit the OSCA office for help.': {
    AppLanguage.ceb: 'Daghan na kaayo ang pagsulay para niini nga OSCA ID. Palihug paghulat og {time}, o bisitaha ang opisina sa OSCA para sa tabang.',
    AppLanguage.fil: 'Masyadong maraming subok para sa OSCA ID na ito. Maghintay ng {time}, o bumisita sa opisina ng OSCA para sa tulong.',
  },
  '1 minute': {AppLanguage.ceb: '1 ka minuto', AppLanguage.fil: '1 minuto'},
  '{n} minutes': {AppLanguage.ceb: '{n} ka minuto', AppLanguage.fil: '{n} minuto'},
  '1 hour': {AppLanguage.ceb: 'usa ka oras', AppLanguage.fil: 'isang oras'},
  'Search another ID': {AppLanguage.ceb: 'Pangita og laing ID', AppLanguage.fil: 'Maghanap ng ibang ID'},
  'Beneficiary information': {
    AppLanguage.ceb: 'Impormasyon sa benepisyaryo',
    AppLanguage.fil: 'Impormasyon ng benepisyaryo',
  },
  'Eligible': {AppLanguage.ceb: 'Kwalipikado', AppLanguage.fil: 'Kwalipikado'},
  'Not eligible': {AppLanguage.ceb: 'Dili kwalipikado', AppLanguage.fil: 'Hindi kwalipikado'},
  'Age': {AppLanguage.ceb: 'Edad', AppLanguage.fil: 'Edad'},
  'Quarterly pension payout schedule': {
    AppLanguage.ceb: 'Iskedyul sa quarterly nga pension',
    AppLanguage.fil: 'Iskedyul ng quarterly na pensiyon',
  },
  'Updated': {AppLanguage.ceb: 'Gi-update', AppLanguage.fil: 'Na-update'},
  'Confirmed date': {AppLanguage.ceb: 'Kumpirmadong petsa', AppLanguage.fil: 'Kumpirmadong petsa'},
  'Amount': {AppLanguage.ceb: 'Kantidad', AppLanguage.fil: 'Halaga'},
  'Venue location': {AppLanguage.ceb: 'Lugar', AppLanguage.fil: 'Lugar'},
  'Please bring your OSCA Senior ID card on payout day.': {
    AppLanguage.ceb: 'Palihug dad-a ang imong OSCA Senior ID card sa adlaw sa payout.',
    AppLanguage.fil: 'Pakidala ang iyong OSCA Senior ID card sa araw ng payout.',
  },
  'No upcoming payout schedule yet': {
    AppLanguage.ceb: 'Wala pay sunod nga iskedyul sa payout',
    AppLanguage.fil: 'Wala pang susunod na iskedyul ng payout',
  },
  'OSCA has not announced the next payout date for your barangay. Please check again later.': {
    AppLanguage.ceb: 'Wala pa gipahibalo sa OSCA ang sunod nga petsa sa payout para sa imong barangay. Palihug susiha pag-usab unya.',
    AppLanguage.fil:
        'Hindi pa inaanunsyo ng OSCA ang susunod na petsa ng payout para sa iyong barangay. Pakitingnan muli mamaya.',
  },
  'No payout schedule to show': {
    AppLanguage.ceb: 'Walay iskedyul sa payout nga ipakita',
    AppLanguage.fil: 'Walang iskedyul ng payout na maipapakita',
  },
  'Your payout is on hold while OSCA reviews your record. Please visit the OSCA office.': {
    AppLanguage.ceb: 'Gipahunong una ang imong payout samtang gisusi sa OSCA ang imong rekord. Palihug bisitaha ang opisina sa OSCA.',
    AppLanguage.fil:
        'Naka-hold ang iyong payout habang sinusuri ng OSCA ang iyong rekord. Pakibisita ang opisina ng OSCA.',
  },
  'The social pension starts at age 60.': {
    AppLanguage.ceb: 'Ang social pension magsugod sa edad nga 60.',
    AppLanguage.fil: 'Nagsisimula ang social pension sa edad na 60.',
  },
  'Your record is not active for payouts. Please visit the OSCA office to update your record.': {
    AppLanguage.ceb: 'Dili aktibo ang imong rekord para sa payout. Palihug bisitaha ang opisina sa OSCA aron ma-update ang imong rekord.',
    AppLanguage.fil:
        'Hindi aktibo ang iyong rekord para sa payout. Pakibisita ang opisina ng OSCA para ma-update ang iyong rekord.',
  },
  'Representative / Proxy Claim Guidance': {
    AppLanguage.ceb: 'Giya sa Pag-claim pinaagi sa Representante',
    AppLanguage.fil: 'Gabay sa Pag-claim ng Kinatawan',
  },
  'Official requirement': {AppLanguage.ceb: 'Opisyal nga kinahanglanon', AppLanguage.fil: 'Opisyal na kinakailangan'},
  'For senior citizens who cannot come in person due to illness or physical disability, an authorized representative may collect the pension by bringing:':
      {
        AppLanguage.ceb: 'Para sa mga senior citizen nga dili makaanhi personal tungod sa sakit o kakulangan sa lawas, ang usa ka awtorisadong representante mahimong mokuha sa pension kung dad-on niya ang:',
        AppLanguage.fil: 'Para sa mga senior citizen na hindi makakapunta nang personal dahil sa sakit o kapansanan, maaaring kunin ng awtorisadong kinatawan ang pensiyon kung dadalhin ang:',
      },
  'Original OSCA Senior ID Card': {
    AppLanguage.ceb: 'Orihinal nga OSCA Senior ID Card',
    AppLanguage.fil: 'Orihinal na OSCA Senior ID Card',
  },
  'Valid Government-issued ID of Authorized Representative': {
    AppLanguage.ceb: 'Balido nga ID gikan sa gobyerno sa awtorisadong representante',
    AppLanguage.fil: 'Balidong ID mula sa gobyerno ng awtorisadong kinatawan',
  },
  'Signed Authorization Letter or Barangay Certificate of Representation': {
    AppLanguage.ceb: 'Pinirmahan nga Authorization Letter o Barangay Certificate of Representation',
    AppLanguage.fil: 'Pirmadong Authorization Letter o Barangay Certificate of Representation',
  },
  'Medical Certificate (if required)': {
    AppLanguage.ceb: 'Medical Certificate (kung gikinahanglan)',
    AppLanguage.fil: 'Medical Certificate (kung kinakailangan)',
  },
  'Scan your OSCA ID card': {
    AppLanguage.ceb: 'I-scan ang imong OSCA ID card',
    AppLanguage.fil: 'I-scan ang iyong OSCA ID card',
  },
  'Starting the camera…': {AppLanguage.ceb: 'Gisugdan ang camera…', AppLanguage.fil: 'Binubuksan ang camera…'},
  'Point the camera at the front of your OSCA ID card.': {
    AppLanguage.ceb: 'Itutok ang camera sa atubangan sa imong OSCA ID card.',
    AppLanguage.fil: 'Itutok ang camera sa harap ng iyong OSCA ID card.',
  },
  'Hold the card steady inside the frame…': {
    AppLanguage.ceb: 'Ayaw lihoka ang card sulod sa kahon…',
    AppLanguage.fil: 'Huwag igalaw ang card sa loob ng kahon…',
  },
  'Camera permission is off. Allow the camera in your phone settings, or type your OSCA ID instead.': {
    AppLanguage.ceb: 'Gipalong ang pagtugot sa camera. Tugoti ang camera sa settings sa imong telepono, o isulat na lang ang imong OSCA ID.',
    AppLanguage.fil: 'Naka-off ang pahintulot sa camera. Payagan ang camera sa settings ng iyong telepono, o i-type na lang ang iyong OSCA ID.',
  },
  'The camera is not available. Please type your OSCA ID instead.': {
    AppLanguage.ceb: 'Dili magamit ang camera. Palihug isulat na lang ang imong OSCA ID.',
    AppLanguage.fil: 'Hindi magamit ang camera. Pakisulat na lang ang iyong OSCA ID.',
  },
  'Type it instead': {AppLanguage.ceb: 'Isulat na lang', AppLanguage.fil: 'I-type na lang'},
  'Flashlight': {AppLanguage.ceb: 'Suga', AppLanguage.fil: 'Flashlight'},
  'Change language': {AppLanguage.ceb: 'Usba ang pinulongan', AppLanguage.fil: 'Palitan ang wika'},
  'Barangay': {AppLanguage.ceb: 'Barangay', AppLanguage.fil: 'Barangay'},

  // ---------- Dashboard: navigation, sign-in, common ----------
  'Overview': {AppLanguage.ceb: 'Kinatibuk-an', AppLanguage.fil: 'Pangkalahatan'},
  'Administration': {AppLanguage.ceb: 'Administrasyon', AppLanguage.fil: 'Administrasyon'},
  'Beneficiary Records': {AppLanguage.ceb: 'Mga Rekord sa Benepisyaryo', AppLanguage.fil: 'Mga Rekord ng Benepisyaryo'},
  'Review Queue': {AppLanguage.ceb: 'Pila sa Pagsusi', AppLanguage.fil: 'Pila ng Pagsusuri'},
  'Proxy & Bedridden': {AppLanguage.ceb: 'Proxy ug Naghigda', AppLanguage.fil: 'Proxy at Nakaratay'},
  'Proxy Requests': {AppLanguage.ceb: 'Mga Hangyo sa Proxy', AppLanguage.fil: 'Mga Kahilingan sa Proxy'},
  'Excel Batch & Reports': {AppLanguage.ceb: 'Excel Batch ug mga Report', AppLanguage.fil: 'Excel Batch at mga Ulat'},
  'Payout Schedules': {AppLanguage.ceb: 'Mga Iskedyul sa Payout', AppLanguage.fil: 'Mga Iskedyul ng Payout'},
  'Staff Access': {AppLanguage.ceb: 'Access sa Kawani', AppLanguage.fil: 'Access ng Kawani'},
  'Settings': {AppLanguage.ceb: 'Mga Setting', AppLanguage.fil: 'Mga Setting'},
  'Secure staff session': {
    AppLanguage.ceb: 'Luwas nga sesyon sa kawani',
    AppLanguage.fil: 'Ligtas na sesyon ng kawani',
  },
  'Updates, imports and exports are logged to your staff ID.': {
    AppLanguage.ceb: 'Ang mga update, import ug export girekord sa imong staff ID.',
    AppLanguage.fil: 'Ang mga update, import at export ay nakatala sa iyong staff ID.',
  },
  'Search OSCA ID, full name or barangay': {
    AppLanguage.ceb: 'Pangitaa ang OSCA ID, tibuok ngalan o barangay',
    AppLanguage.fil: 'Hanapin ang OSCA ID, buong pangalan o barangay',
  },
  'Sign out': {AppLanguage.ceb: 'Mogawas', AppLanguage.fil: 'Mag-sign out'},
  'Sign in': {AppLanguage.ceb: 'Sulod', AppLanguage.fil: 'Mag-sign in'},
  'Staff sign in': {AppLanguage.ceb: 'Pagsulod sa kawani', AppLanguage.fil: 'Pag-sign in ng kawani'},
  'Staff ID or email': {AppLanguage.ceb: 'Staff ID o email', AppLanguage.fil: 'Staff ID o email'},
  'Enter your password': {AppLanguage.ceb: 'Isulat ang imong password', AppLanguage.fil: 'Ilagay ang iyong password'},
  'Show password': {AppLanguage.ceb: 'Ipakita ang password', AppLanguage.fil: 'Ipakita ang password'},
  'Hide password': {AppLanguage.ceb: 'Tagoa ang password', AppLanguage.fil: 'Itago ang password'},
  'Forgot password?': {AppLanguage.ceb: 'Nakalimot sa password?', AppLanguage.fil: 'Nakalimutan ang password?'},
  'Contact the OSCA Head.': {
    AppLanguage.ceb: 'Kontaka ang OSCA Head.',
    AppLanguage.fil: 'Makipag-ugnayan sa OSCA Head.',
  },
  'Authorized OSCA personnel': {
    AppLanguage.ceb: 'Awtorisadong kawani sa OSCA',
    AppLanguage.fil: 'Awtorisadong kawani ng OSCA',
  },
  'Authorized personnel only': {
    AppLanguage.ceb: 'Para lang sa awtorisadong kawani',
    AppLanguage.fil: 'Para lamang sa awtorisadong kawani',
  },
  'Every sign-in, failed attempt and sign-out is recorded in the audit log.': {
    AppLanguage.ceb: 'Ang matag pagsulod, napakyas nga pagsulay ug paggawas girekord sa audit log.',
    AppLanguage.fil: 'Ang bawat pag-sign in, bigong pagsubok at pag-sign out ay nakatala sa audit log.',
  },
  'Maintain beneficiary records, review flagged entries and prepare pension reports.': {
    AppLanguage.ceb:
        'Atimana ang mga rekord sa benepisyaryo, susiha ang mga gimarkahan ug andama ang mga report sa pension.',
    AppLanguage.fil:
        'Pangasiwaan ang mga rekord ng benepisyaryo, suriin ang mga may marka at ihanda ang mga ulat ng pensiyon.',
  },
  'Summary metrics': {AppLanguage.ceb: 'Sumaryo', AppLanguage.fil: 'Buod'},
  'Live': {AppLanguage.ceb: 'Live', AppLanguage.fil: 'Live'},
  'All': {AppLanguage.ceb: 'Tanan', AppLanguage.fil: 'Lahat'},
  'Active': {AppLanguage.ceb: 'Aktibo', AppLanguage.fil: 'Aktibo'},
  'Deceased': {AppLanguage.ceb: 'Namatay', AppLanguage.fil: 'Pumanaw'},
  'Transferred': {AppLanguage.ceb: 'Nibalhin', AppLanguage.fil: 'Lumipat'},
  'Verified': {AppLanguage.ceb: 'Beripikado', AppLanguage.fil: 'Beripikado'},
  'Pending': {AppLanguage.ceb: 'Naghulat', AppLanguage.fil: 'Nakabinbin'},
  'Incomplete': {AppLanguage.ceb: 'Kulang', AppLanguage.fil: 'Kulang'},
  'Pending verification': {AppLanguage.ceb: 'Naghulat og beripikasyon', AppLanguage.fil: 'Naghihintay ng beripikasyon'},
  'Update status': {AppLanguage.ceb: 'Usba ang status', AppLanguage.fil: 'Baguhin ang status'},
  'In review': {AppLanguage.ceb: 'Gisusi', AppLanguage.fil: 'Sinusuri'},
  'Beneficiary records': {AppLanguage.ceb: 'Mga rekord sa benepisyaryo', AppLanguage.fil: 'Mga rekord ng benepisyaryo'},
  'Flagged records': {AppLanguage.ceb: 'Mga rekord nga gimarkahan', AppLanguage.fil: 'Mga rekord na may marka'},
  'Authorized representatives': {
    AppLanguage.ceb: 'Mga awtorisadong representante',
    AppLanguage.fil: 'Mga awtorisadong kinatawan',
  },
  'Add record': {AppLanguage.ceb: 'Idugang ang rekord', AppLanguage.fil: 'Magdagdag ng rekord'},
  'All barangays': {AppLanguage.ceb: 'Tanang barangay', AppLanguage.fil: 'Lahat ng barangay'},
  'Filter records': {AppLanguage.ceb: 'Salaa ang mga rekord', AppLanguage.fil: 'Salain ang mga rekord'},
  'No beneficiary records yet': {
    AppLanguage.ceb: 'Wala pay rekord sa benepisyaryo',
    AppLanguage.fil: 'Wala pang rekord ng benepisyaryo',
  },
  'No flagged records': {AppLanguage.ceb: 'Walay rekord nga gimarkahan', AppLanguage.fil: 'Walang rekord na may marka'},
  'No batch jobs yet': {AppLanguage.ceb: 'Wala pay batch job', AppLanguage.fil: 'Wala pang batch job'},
  'Could not load this section': {
    AppLanguage.ceb: 'Dili ma-load kini nga bahin',
    AppLanguage.fil: 'Hindi ma-load ang bahaging ito',
  },
  'TRY AGAIN': {AppLanguage.ceb: 'SULAYI PAG-USAB', AppLanguage.fil: 'SUBUKAN MULI'},
  'Loading': {AppLanguage.ceb: 'Nagkarga', AppLanguage.fil: 'Naglo-load'},
  'CANCEL': {AppLanguage.ceb: 'KANSELAHA', AppLanguage.fil: 'KANSELAHIN'},
  'Close': {AppLanguage.ceb: 'Sirad-i', AppLanguage.fil: 'Isara'},
  'OSCA Head': {AppLanguage.ceb: 'OSCA Head', AppLanguage.fil: 'OSCA Head'},
  'Administrative Staff': {AppLanguage.ceb: 'Administrative Staff', AppLanguage.fil: 'Administrative Staff'},

  // ---------- Sign-in page ----------
  'Serving our seniors, one accurate record at a time.': {
    AppLanguage.ceb: 'Nag-alagad sa atong mga senior, usa ka husto nga rekord matag higayon.',
    AppLanguage.fil: 'Naglilingkod sa ating mga senior, isang tumpak na rekord sa bawat pagkakataon.',
  },
  'Maintain beneficiary records, review flagged entries and prepare quarterly pension reports for Oroquieta City.': {
    AppLanguage.ceb: 'Atimana ang mga rekord sa benepisyaryo, susiha ang mga gimarkahan ug andama ang quarterly nga report sa pension para sa Oroquieta City.',
    AppLanguage.fil: 'Pangasiwaan ang mga rekord ng benepisyaryo, suriin ang mga may marka at ihanda ang quarterly na ulat ng pensiyon para sa Oroquieta City.',
  },
  'Active pensioners': {AppLanguage.ceb: 'Aktibong pensioner', AppLanguage.fil: 'Aktibong pensiyonado'},
  'Awaiting review': {AppLanguage.ceb: 'Naghulat og pagsusi', AppLanguage.fil: 'Naghihintay ng pagsusuri'},
  'Sign in with your OSCA staff credentials to continue.': {
    AppLanguage.ceb: 'Sulod gamit ang imong OSCA staff credentials aron makapadayon.',
    AppLanguage.fil: 'Mag-sign in gamit ang iyong OSCA staff credentials para magpatuloy.',
  },
  'Staff ID': {AppLanguage.ceb: 'Staff ID', AppLanguage.fil: 'Staff ID'},
  'Keep me signed in on this office device': {
    AppLanguage.ceb: 'Padayon nga naka-sign in niini nga device sa opisina',
    AppLanguage.fil: 'Manatiling naka-sign in sa device na ito ng opisina',
  },
  'Need access?': {AppLanguage.ceb: 'Kinahanglan og access?', AppLanguage.fil: 'Kailangan ng access?'},
  'Contact the Records Officer': {
    AppLanguage.ceb: 'Kontaka ang Records Officer',
    AppLanguage.fil: 'Makipag-ugnayan sa Records Officer',
  },
  'Every sign-in, import and export is logged to your staff ID.': {
    AppLanguage.ceb: 'Ang matag pagsulod, import ug export girekord sa imong staff ID.',
    AppLanguage.fil: 'Ang bawat pag-sign in, import at export ay nakatala sa iyong staff ID.',
  },
  // ---------- Senior citizen app: privacy notice ----------
  'How we protect your data': {
    AppLanguage.ceb: 'Unsaon namo pagpanalipod sa imong datos',
    AppLanguage.fil: 'Paano namin pinoprotektahan ang iyong datos',
  },
  'Back': {AppLanguage.ceb: 'Balik', AppLanguage.fil: 'Bumalik'},
  'Only you can see your record': {
    AppLanguage.ceb: 'Ikaw ra ang makakita sa imong rekord',
    AppLanguage.fil: 'Ikaw lang ang makakakita ng iyong rekord',
  },
  'The app shows your record only when you enter both your OSCA ID and your birth date.': {
    AppLanguage.ceb:
        'Ipakita lang sa app ang imong rekord kung isulod nimo ang imong OSCA ID ug ang imong adlaw nga natawhan.',
    AppLanguage.fil: 'Ipinapakita lang ng app ang iyong rekord kapag inilagay mo ang iyong OSCA ID at ang iyong petsa ng kapanganakan.',
  },
  'Guessing is blocked': {AppLanguage.ceb: 'Dili mahimo ang pagtag-an', AppLanguage.fil: 'Hinaharang ang panghuhula'},
  'After several wrong tries, the lookup for that OSCA ID is paused for a while, so no one can guess your birth date.':
      {
        AppLanguage.ceb: 'Human sa pipila ka sayop nga pagsulay, hunongon una ang pagpangita para sa maong OSCA ID, aron walay makatag-an sa imong adlaw nga natawhan.',
        AppLanguage.fil: 'Pagkatapos ng ilang maling subok, pansamantalang ihihinto ang paghahanap para sa OSCA ID na iyon, para walang makahula ng iyong petsa ng kapanganakan.',
      },
  'We show only what you need': {
    AppLanguage.ceb: 'Ipakita lang namo ang imong kinahanglan',
    AppLanguage.fil: 'Ipinapakita lang namin ang kailangan mo',
  },
  'The app shows your name, barangay, age, eligibility and payout schedule. It never shows your full address or ID numbers of your representative.':
      {
        AppLanguage.ceb: 'Ipakita sa app ang imong ngalan, barangay, edad, pagka-kwalipikado ug iskedyul sa payout. Dili gyud niini ipakita ang imong kompletong adres o ang mga numero sa ID sa imong representante.',
        AppLanguage.fil: 'Ipinapakita ng app ang iyong pangalan, barangay, edad, pagiging kwalipikado at iskedyul ng payout. Hindi nito kailanman ipinapakita ang iyong buong address o ang mga numero ng ID ng iyong kinatawan.',
      },
  'Your record is not saved on this phone': {
    AppLanguage.ceb: 'Wala gitipigan ang imong rekord niining telepono',
    AppLanguage.fil: 'Hindi naka-save ang iyong rekord sa teleponong ito',
  },
  'The app only remembers your chosen language and a short code that tells it when your payout schedule changes. It does not keep your name, birth date or record.':
      {
        AppLanguage.ceb: 'Ang app nahinumdom lang sa imong pinili nga pinulongan ug sa usa ka mubo nga code nga mosulti niini kung mausab ang imong iskedyul sa payout. Dili niini tipigan ang imong ngalan, adlaw nga natawhan o rekord.',
        AppLanguage.fil: 'Ang naaalala lang ng app ay ang wikang pinili mo at isang maikling code na nagsasabi kung nagbago ang iyong iskedyul ng payout. Hindi nito itinatago ang iyong pangalan, petsa ng kapanganakan o rekord.',
      },
  'Kept by the OSCA office': {
    AppLanguage.ceb: 'Gitipigan sa opisina sa OSCA',
    AppLanguage.fil: 'Iniingatan ng opisina ng OSCA',
  },
  'Your information is kept by the Office for Senior Citizens Affairs of Oroquieta City and is protected under the Data Privacy Act of 2012 (Republic Act No. 10173).':
      {
        AppLanguage.ceb: 'Ang imong impormasyon gitipigan sa Office for Senior Citizens Affairs sa Oroquieta City ug gipanalipdan ubos sa Data Privacy Act of 2012 (Republic Act No. 10173).',
        AppLanguage.fil: 'Ang iyong impormasyon ay iniingatan ng Office for Senior Citizens Affairs ng Oroquieta City at protektado sa ilalim ng Data Privacy Act of 2012 (Republic Act No. 10173).',
      },
  'Questions or corrections': {
    AppLanguage.ceb: 'Mga pangutana o pagtul-id',
    AppLanguage.fil: 'Mga tanong o pagwawasto',
  },
  'If something is wrong in your record, or you think someone used your OSCA ID, visit the OSCA office. Bring your OSCA ID card.':
      {
        AppLanguage.ceb: 'Kung naay sayop sa imong rekord, o sa imong hunahuna naay migamit sa imong OSCA ID, adto sa opisina sa OSCA. Dad-a ang imong OSCA ID card.',
        AppLanguage.fil: 'Kung may mali sa iyong rekord, o sa palagay mo ay may gumamit ng iyong OSCA ID, pumunta sa opisina ng OSCA. Dalhin ang iyong OSCA ID card.',
      },
  // ---------- Senior citizen app: payout change notice ----------
  'Your payout schedule was updated': {
    AppLanguage.ceb: 'Nausab ang imong iskedyul sa payout',
    AppLanguage.fil: 'Na-update ang iyong iskedyul ng payout',
  },
  'Your payout schedule was removed': {
    AppLanguage.ceb: 'Gikuha ang imong iskedyul sa payout',
    AppLanguage.fil: 'Inalis ang iyong iskedyul ng payout',
  },
  'The date, time, place or amount changed since you last checked. Please read the new schedule below.': {
    AppLanguage.ceb: 'Nausab ang petsa, oras, lugar o kantidad sukad sa imong katapusang pagtan-aw. Palihug basaha ang bag-ong iskedyul sa ubos.',
    AppLanguage.fil:
        'Nagbago ang petsa, oras, lugar o halaga mula nang huli kang tumingin. Pakibasa ang bagong iskedyul sa ibaba.',
  },
  'There is no payout schedule for you right now. Please check again later or visit the OSCA office.': {
    AppLanguage.ceb:
        'Wala pay iskedyul sa payout para kanimo karon. Palihug susiha usab unya o adto sa opisina sa OSCA.',
    AppLanguage.fil:
        'Wala pang iskedyul ng payout para sa iyo ngayon. Pakisuri muli mamaya o pumunta sa opisina ng OSCA.',
  },
  // ---------- Senior citizen app: representative (proxy) requests ----------
  'My representative': {AppLanguage.ceb: 'Akong representante', AppLanguage.fil: 'Aking kinatawan'},
  'If you cannot go to the payout yourself, you can ask OSCA to register one person to claim for you.': {
    AppLanguage.ceb:
        'Kung dili ka makaadto sa payout, mahimo nimong hangyoon ang OSCA nga magparehistro og usa ka tawo nga mokuha para nimo.',
    AppLanguage.fil:
        'Kung hindi ka makakapunta sa payout, maaari mong hilingin sa OSCA na irehistro ang isang tao na kukuha para sa iyo.',
  },
  'Please visit the OSCA office to register a representative.': {
    AppLanguage.ceb: 'Palihug adto sa opisina sa OSCA aron magparehistro og representante.',
    AppLanguage.fil: 'Pakipunta sa opisina ng OSCA para magrehistro ng kinatawan.',
  },
  'Request a representative': {AppLanguage.ceb: 'Mangayo og representante', AppLanguage.fil: 'Humiling ng kinatawan'},
  'Send a new request': {AppLanguage.ceb: 'Magpadala og bag-ong hangyo', AppLanguage.fil: 'Magpadala ng bagong kahilingan'},
  'See request status': {AppLanguage.ceb: 'Tan-awa ang kahimtang sa hangyo', AppLanguage.fil: 'Tingnan ang katayuan ng kahilingan'},
  'Fix and send again': {AppLanguage.ceb: 'Ayoha ug ipadala pag-usab', AppLanguage.fil: 'Ayusin at ipadala muli'},
  'Notices ({n})': {AppLanguage.ceb: 'Mga pahibalo ({n})', AppLanguage.fil: 'Mga abiso ({n})'},
  'Notices': {AppLanguage.ceb: 'Mga pahibalo', AppLanguage.fil: 'Mga abiso'},
  'No notices yet.': {AppLanguage.ceb: 'Wala pay pahibalo.', AppLanguage.fil: 'Wala pang abiso.'},
  'Requested in this app': {AppLanguage.ceb: 'Gihangyo pinaagi niining app', AppLanguage.fil: 'Hiniling gamit ang app na ito'},
  'Registered at the OSCA office': {
    AppLanguage.ceb: 'Narehistro sa opisina sa OSCA',
    AppLanguage.fil: 'Nairehistro sa opisina ng OSCA',
  },
  'Reference no.': {AppLanguage.ceb: 'Reference no.', AppLanguage.fil: 'Reference no.'},
  'You can send a new request after {date}.': {
    AppLanguage.ceb: 'Makapadala ka og bag-ong hangyo human sa {date}.',
    AppLanguage.fil: 'Maaari kang magpadala ng bagong kahilingan pagkatapos ng {date}.',
  },
  'Message from OSCA': {AppLanguage.ceb: 'Mensahe gikan sa OSCA', AppLanguage.fil: 'Mensahe mula sa OSCA'},
  // Statuses
  'Being reviewed': {AppLanguage.ceb: 'Gisusi pa', AppLanguage.fil: 'Sinusuri pa'},
  'Needs a fix': {AppLanguage.ceb: 'Kinahanglan ayohon', AppLanguage.fil: 'Kailangang ayusin'},
  'Not approved': {AppLanguage.ceb: 'Wala giaprobahan', AppLanguage.fil: 'Hindi inaprubahan'},
  'Approved': {AppLanguage.ceb: 'Giaprobahan', AppLanguage.fil: 'Inaprubahan'},
  'Approved: bring the documents': {
    AppLanguage.ceb: 'Giaprobahan: dad-a ang mga dokumento',
    AppLanguage.fil: 'Inaprubahan: dalhin ang mga dokumento',
  },
  'Documents being checked': {AppLanguage.ceb: 'Gisusi ang mga dokumento', AppLanguage.fil: 'Sinusuri ang mga dokumento'},
  'No longer authorized': {AppLanguage.ceb: 'Dili na awtorisado', AppLanguage.fil: 'Hindi na awtorisado'},
  'No representative': {AppLanguage.ceb: 'Walay representante', AppLanguage.fil: 'Walang kinatawan'},
  // Notices
  'Your representative request is being reviewed': {
    AppLanguage.ceb: 'Gisusi ang imong hangyo alang sa representante',
    AppLanguage.fil: 'Sinusuri ang iyong kahilingan para sa kinatawan',
  },
  'OSCA asks you to fix your representative request': {
    AppLanguage.ceb: 'Gihangyo sa OSCA nga ayohon nimo ang imong hangyo alang sa representante',
    AppLanguage.fil: 'Hinihiling ng OSCA na ayusin mo ang iyong kahilingan para sa kinatawan',
  },
  'Your representative request was not approved': {
    AppLanguage.ceb: 'Wala giaprobahan ang imong hangyo alang sa representante',
    AppLanguage.fil: 'Hindi inaprubahan ang iyong kahilingan para sa kinatawan',
  },
  'Your representative request was approved': {
    AppLanguage.ceb: 'Giaprobahan ang imong hangyo alang sa representante',
    AppLanguage.fil: 'Inaprubahan ang iyong kahilingan para sa kinatawan',
  },
  "OSCA is checking your representative's documents": {
    AppLanguage.ceb: 'Gisusi sa OSCA ang mga dokumento sa imong representante',
    AppLanguage.fil: 'Sinusuri ng OSCA ang mga dokumento ng iyong kinatawan',
  },
  'Your representative can now claim for you': {
    AppLanguage.ceb: 'Makakuha na ang imong representante para nimo',
    AppLanguage.fil: 'Maaari nang kumuha ang iyong kinatawan para sa iyo',
  },
  'Your representative is no longer authorized': {
    AppLanguage.ceb: 'Dili na awtorisado ang imong representante',
    AppLanguage.fil: 'Hindi na awtorisado ang iyong kinatawan',
  },
  'Your representative information changed': {
    AppLanguage.ceb: 'Nausab ang impormasyon sa imong representante',
    AppLanguage.fil: 'Nagbago ang impormasyon ng iyong kinatawan',
  },
  'OSCA staff will check it. Please wait for the result.': {
    AppLanguage.ceb: 'Susihon kini sa kawani sa OSCA. Palihug hulat sa resulta.',
    AppLanguage.fil: 'Susuriin ito ng kawani ng OSCA. Pakihintay ang resulta.',
  },
  'Open the request to see what to fix, then send it again.': {
    AppLanguage.ceb: 'Ablihi ang hangyo aron makita kung unsay ayohon, unya ipadala pag-usab.',
    AppLanguage.fil: 'Buksan ang kahilingan para makita ang aayusin, pagkatapos ay ipadala muli.',
  },
  'Open the request to see the reason. You may visit the OSCA office for help.': {
    AppLanguage.ceb: 'Ablihi ang hangyo aron makita ang hinungdan. Mahimo kang moadto sa opisina sa OSCA alang sa tabang.',
    AppLanguage.fil: 'Buksan ang kahilingan para makita ang dahilan. Maaari kang pumunta sa opisina ng OSCA para sa tulong.',
  },
  'Please wait while OSCA checks the documents.': {
    AppLanguage.ceb: 'Palihug hulat samtang gisusi sa OSCA ang mga dokumento.',
    AppLanguage.fil: 'Pakihintay habang sinusuri ng OSCA ang mga dokumento.',
  },
  'Your representative may now claim your payout. They must bring your OSCA ID card.': {
    AppLanguage.ceb: 'Makakuha na sa imong payout ang imong representante. Kinahanglan nilang dad-on ang imong OSCA ID card.',
    AppLanguage.fil: 'Maaari nang kunin ng iyong kinatawan ang iyong payout. Kailangan nilang dalhin ang iyong OSCA ID card.',
  },
  'Please visit the OSCA office if you need a new representative.': {
    AppLanguage.ceb: 'Palihug adto sa opisina sa OSCA kung kinahanglan nimo og bag-ong representante.',
    AppLanguage.fil: 'Pakipunta sa opisina ng OSCA kung kailangan mo ng bagong kinatawan.',
  },
  'Open the request to see the details.': {
    AppLanguage.ceb: 'Ablihi ang hangyo aron makita ang mga detalye.',
    AppLanguage.fil: 'Buksan ang kahilingan para makita ang mga detalye.',
  },
  // Relationships
  'Husband or wife': {AppLanguage.ceb: 'Bana o asawa', AppLanguage.fil: 'Asawa'},
  'Son': {AppLanguage.ceb: 'Anak nga lalaki', AppLanguage.fil: 'Anak na lalaki'},
  'Daughter': {AppLanguage.ceb: 'Anak nga babaye', AppLanguage.fil: 'Anak na babae'},
  'Grandchild': {AppLanguage.ceb: 'Apo', AppLanguage.fil: 'Apo'},
  'Brother or sister': {AppLanguage.ceb: 'Igsoon', AppLanguage.fil: 'Kapatid'},
  'Parent': {AppLanguage.ceb: 'Ginikanan', AppLanguage.fil: 'Magulang'},
  'Parent-in-law': {AppLanguage.ceb: 'Ugangan', AppLanguage.fil: 'Biyenan'},
  'Son-in-law or daughter-in-law': {AppLanguage.ceb: 'Umagad', AppLanguage.fil: 'Manugang'},
  'Niece': {AppLanguage.ceb: 'Pag-umangkon nga babaye', AppLanguage.fil: 'Pamangkin na babae'},
  'Nephew': {AppLanguage.ceb: 'Pag-umangkon nga lalaki', AppLanguage.fil: 'Pamangkin na lalaki'},
  'Other relative': {AppLanguage.ceb: 'Laing paryente', AppLanguage.fil: 'Ibang kamag-anak'},
  'Caregiver': {AppLanguage.ceb: 'Tig-atiman', AppLanguage.fil: 'Tagapag-alaga'},
  'Neighbor': {AppLanguage.ceb: 'Silingan', AppLanguage.fil: 'Kapitbahay'},
  'In-law': {AppLanguage.ceb: 'Ugangan o umagad', AppLanguage.fil: 'Biyenan o manugang'},
  'Other': {AppLanguage.ceb: 'Uban pa', AppLanguage.fil: 'Iba pa'},
  // Conditions
  'Bedridden': {AppLanguage.ceb: 'Naghigda na lang (bedridden)', AppLanguage.fil: 'Nakaratay (bedridden)'},
  'Seriously ill': {AppLanguage.ceb: 'Grabe ang sakit', AppLanguage.fil: 'Malubha ang sakit'},
  'Cannot walk or travel': {AppLanguage.ceb: 'Dili makalakaw o makabiyahe', AppLanguage.fil: 'Hindi makalakad o makabiyahe'},
  'Other reason': {AppLanguage.ceb: 'Laing hinungdan', AppLanguage.fil: 'Ibang dahilan'},
  // Timeline
  'Request sent': {AppLanguage.ceb: 'Napadala ang hangyo', AppLanguage.fil: 'Naipadala ang kahilingan'},
  'Fixed and sent again': {AppLanguage.ceb: 'Naayo ug napadala pag-usab', AppLanguage.fil: 'Inayos at ipinadala muli'},
  'OSCA asked for a fix': {AppLanguage.ceb: 'Gihangyo sa OSCA nga ayohon', AppLanguage.fil: 'Humiling ang OSCA na ayusin'},
  'Approved by OSCA': {AppLanguage.ceb: 'Giaprobahan sa OSCA', AppLanguage.fil: 'Inaprubahan ng OSCA'},
  'Timeline': {AppLanguage.ceb: 'Kasaysayan', AppLanguage.fil: 'Kasaysayan'},
  // Intro
  'A representative is one trusted person who may claim your pension for you when you are too ill or weak to go to the payout.': {
    AppLanguage.ceb:
        'Ang representante usa ka tawo nga imong gisaligan nga mahimong mokuha sa imong pensyon kung masakiton o huyang ka kaayo aron moadto sa payout.',
    AppLanguage.fil:
        'Ang kinatawan ay isang taong pinagkakatiwalaan mo na maaaring kumuha ng iyong pensiyon kapag masyado kang may sakit o mahina para pumunta sa payout.',
  },
  'Who can be your representative': {
    AppLanguage.ceb: 'Kinsa ang mahimong imong representante',
    AppLanguage.fil: 'Sino ang maaaring maging kinatawan mo',
  },
  'Your husband or wife, child, grandchild, brother or sister, parent, or in-law.': {
    AppLanguage.ceb: 'Imong bana o asawa, anak, apo, igsoon, ginikanan, ugangan o umagad.',
    AppLanguage.fil: 'Ang iyong asawa, anak, apo, kapatid, magulang, biyenan o manugang.',
  },
  'Another person may be allowed, but OSCA will ask for a barangay caretaker certificate.': {
    AppLanguage.ceb: 'Mahimo ang laing tawo, apan mangayo ang OSCA og barangay caretaker certificate.',
    AppLanguage.fil: 'Maaaring payagan ang ibang tao, pero hihingi ang OSCA ng barangay caretaker certificate.',
  },
  'You can have only one representative.': {
    AppLanguage.ceb: 'Usa lang ka representante ang mahimo nimo.',
    AppLanguage.fil: 'Isa lang ang maaari mong maging kinatawan.',
  },
  'Start': {AppLanguage.ceb: 'Sugdi', AppLanguage.fil: 'Simulan'},
  // Form
  'Fix your request': {AppLanguage.ceb: 'Ayoha ang imong hangyo', AppLanguage.fil: 'Ayusin ang iyong kahilingan'},
  "The senior's condition": {AppLanguage.ceb: 'Kahimtang sa senior', AppLanguage.fil: 'Kalagayan ng senior'},
  'The representative': {AppLanguage.ceb: 'Ang representante', AppLanguage.fil: 'Ang kinatawan'},
  'Next': {AppLanguage.ceb: 'Sunod', AppLanguage.fil: 'Susunod'},
  'Send request': {AppLanguage.ceb: 'Ipadala ang hangyo', AppLanguage.fil: 'Ipadala ang kahilingan'},
  'Sending…': {AppLanguage.ceb: 'Gipadala…', AppLanguage.fil: 'Ipinapadala…'},
  'Why can the senior not go to the payout?': {
    AppLanguage.ceb: 'Nganong dili makaadto ang senior sa payout?',
    AppLanguage.fil: 'Bakit hindi makakapunta ang senior sa payout?',
  },
  'Describe the condition': {AppLanguage.ceb: 'Ihulagway ang kahimtang', AppLanguage.fil: 'Ilarawan ang kalagayan'},
  'More details (optional)': {AppLanguage.ceb: 'Dugang detalye (opsyonal)', AppLanguage.fil: 'Dagdag na detalye (opsyonal)'},
  'Ask OSCA staff to visit the senior at home': {
    AppLanguage.ceb: 'Hangyoa ang kawani sa OSCA nga bisitahon ang senior sa balay',
    AppLanguage.fil: 'Hilingin sa kawani ng OSCA na bisitahin ang senior sa bahay',
  },
  'Full name of the representative': {
    AppLanguage.ceb: 'Tibuok ngalan sa representante',
    AppLanguage.fil: 'Buong pangalan ng kinatawan',
  },
  'Relationship to the senior': {AppLanguage.ceb: 'Relasyon sa senior', AppLanguage.fil: 'Kaugnayan sa senior'},
  'OSCA will ask for a barangay caretaker certificate': {
    AppLanguage.ceb: 'Mangayo ang OSCA og barangay caretaker certificate',
    AppLanguage.fil: 'Hihingi ang OSCA ng barangay caretaker certificate',
  },
  'This person is not a close relative. OSCA staff will decide.': {
    AppLanguage.ceb: 'Dili duol nga paryente kini nga tawo. Ang kawani sa OSCA ang modesisyon.',
    AppLanguage.fil: 'Hindi malapit na kamag-anak ang taong ito. Ang kawani ng OSCA ang magpapasya.',
  },
  "Representative's mobile number": {
    AppLanguage.ceb: 'Mobile number sa representante',
    AppLanguage.fil: 'Mobile number ng kinatawan',
  },
  "Representative's valid ID": {AppLanguage.ceb: 'Balido nga ID sa representante', AppLanguage.fil: 'Balidong ID ng kinatawan'},
  'ID number': {AppLanguage.ceb: 'Numero sa ID', AppLanguage.fil: 'Numero ng ID'},
  'Only the last 4 characters are kept.': {
    AppLanguage.ceb: 'Ang katapusang 4 ka karakter lang ang tipigan.',
    AppLanguage.fil: 'Ang huling 4 na karakter lang ang itatago.',
  },
  'Condition': {AppLanguage.ceb: 'Kahimtang', AppLanguage.fil: 'Kalagayan'},
  'Home visit': {AppLanguage.ceb: 'Pagbisita sa balay', AppLanguage.fil: 'Pagbisita sa bahay'},
  'Yes': {AppLanguage.ceb: 'Oo', AppLanguage.fil: 'Oo'},
  'No': {AppLanguage.ceb: 'Dili', AppLanguage.fil: 'Hindi'},
  'Representative': {AppLanguage.ceb: 'Representante', AppLanguage.fil: 'Kinatawan'},
  'Relationship': {AppLanguage.ceb: 'Relasyon', AppLanguage.fil: 'Kaugnayan'},
  'Mobile number': {AppLanguage.ceb: 'Mobile number', AppLanguage.fil: 'Mobile number'},
  'Valid ID': {AppLanguage.ceb: 'Balido nga ID', AppLanguage.fil: 'Balidong ID'},
  'I confirm that this information is true and that I chose this person myself.': {
    AppLanguage.ceb: 'Akong gipamatud-an nga tinuod kini nga impormasyon ug ako mismo ang mipili niining tawhana.',
    AppLanguage.fil: 'Pinapatunayan ko na totoo ang impormasyong ito at ako mismo ang pumili sa taong ito.',
  },
  "Choose the senior's condition.": {
    AppLanguage.ceb: 'Pilia ang kahimtang sa senior.',
    AppLanguage.fil: 'Piliin ang kalagayan ng senior.',
  },
  "Describe the senior's condition.": {
    AppLanguage.ceb: 'Ihulagway ang kahimtang sa senior.',
    AppLanguage.fil: 'Ilarawan ang kalagayan ng senior.',
  },
  "Enter the representative's full name.": {
    AppLanguage.ceb: 'Isulat ang tibuok ngalan sa representante.',
    AppLanguage.fil: 'Ilagay ang buong pangalan ng kinatawan.',
  },
  'Choose the relationship.': {AppLanguage.ceb: 'Pilia ang relasyon.', AppLanguage.fil: 'Piliin ang kaugnayan.'},
  'Enter a mobile number like 09171234567.': {
    AppLanguage.ceb: 'Isulat ang mobile number sama sa 09171234567.',
    AppLanguage.fil: 'Ilagay ang mobile number tulad ng 09171234567.',
  },
  "Choose the representative's valid ID.": {
    AppLanguage.ceb: 'Pilia ang balido nga ID sa representante.',
    AppLanguage.fil: 'Piliin ang balidong ID ng kinatawan.',
  },
  'Enter the ID number exactly as printed.': {
    AppLanguage.ceb: 'Isulat ang numero sa ID sama gyud sa naka-imprenta.',
    AppLanguage.fil: 'Ilagay ang numero ng ID nang eksakto gaya ng nakalimbag.',
  },
  'Please confirm that the information is true.': {
    AppLanguage.ceb: 'Palihug pamatud-i nga tinuod ang impormasyon.',
    AppLanguage.fil: 'Pakipatunayan na totoo ang impormasyon.',
  },
  'Use at most 200 characters.': {
    AppLanguage.ceb: 'Gamita ang dili molapas sa 200 ka karakter.',
    AppLanguage.fil: 'Gumamit ng hindi hihigit sa 200 karakter.',
  },
  'Too many requests today. Please try again tomorrow or visit the OSCA office.': {
    AppLanguage.ceb: 'Daghan na kaayong hangyo karong adlawa. Palihug sulayi pag-usab ugma o adto sa opisina sa OSCA.',
    AppLanguage.fil: 'Masyadong maraming kahilingan ngayong araw. Pakisubukan muli bukas o pumunta sa opisina ng OSCA.',
  },
  // Success and status
  'Your request was sent': {AppLanguage.ceb: 'Napadala ang imong hangyo', AppLanguage.fil: 'Naipadala ang iyong kahilingan'},
  'Your fixed request was sent': {
    AppLanguage.ceb: 'Napadala ang imong naayong hangyo',
    AppLanguage.fil: 'Naipadala ang iyong inayos na kahilingan',
  },
  'What happens next': {AppLanguage.ceb: 'Unsay sunod mahitabo', AppLanguage.fil: 'Ano ang susunod'},
  'OSCA staff will review your request.': {
    AppLanguage.ceb: 'Susihon sa kawani sa OSCA ang imong hangyo.',
    AppLanguage.fil: 'Susuriin ng kawani ng OSCA ang iyong kahilingan.',
  },
  'Open this app again to see the result.': {
    AppLanguage.ceb: 'Ablihi pag-usab kini nga app aron makita ang resulta.',
    AppLanguage.fil: 'Buksan muli ang app na ito para makita ang resulta.',
  },
  'When it is approved, your representative brings the documents to the OSCA office.': {
    AppLanguage.ceb: 'Kung maaprobahan na, dad-on sa imong representante ang mga dokumento sa opisina sa OSCA.',
    AppLanguage.fil: 'Kapag naaprubahan, dadalhin ng iyong kinatawan ang mga dokumento sa opisina ng OSCA.',
  },
  'Back to my record': {AppLanguage.ceb: 'Balik sa akong rekord', AppLanguage.fil: 'Bumalik sa aking rekord'},
  'Representative request': {AppLanguage.ceb: 'Hangyo alang sa representante', AppLanguage.fil: 'Kahilingan para sa kinatawan'},
  'You have not sent a representative request yet.': {
    AppLanguage.ceb: 'Wala ka pay napadala nga hangyo alang sa representante.',
    AppLanguage.fil: 'Hindi ka pa nagpapadala ng kahilingan para sa kinatawan.',
  },
  'Sent on': {AppLanguage.ceb: 'Gipadala niadtong', AppLanguage.fil: 'Ipinadala noong'},
  'Try again': {AppLanguage.ceb: 'Sulayi pag-usab', AppLanguage.fil: 'Subukan muli'},
  'Check again': {AppLanguage.ceb: 'Susiha pag-usab', AppLanguage.fil: 'Suriin muli'},
  // ---------- Senior citizen app: OSCA's requirements and documents ----------
  // The Cebuano text of the 8 requirements is OSCA's own wording.
  'Official requirements (Bedridden Representative)': {
    AppLanguage.ceb: 'Mga opisyal nga requirements (Bedridden Representative)',
    AppLanguage.fil: 'Mga opisyal na requirements (Bedridden Representative)',
  },
  'Medical Certificate or Clinical Abstract': {
    AppLanguage.ceb: 'Medical Certificate o Clinical Abstract',
    AppLanguage.fil: 'Medical Certificate o Clinical Abstract',
  },
  'Original copy from a licensed doctor (with PRC License Number) or the City Health Office, certifying that the senior citizen is bedridden and cannot travel.':
      {
        AppLanguage.ceb:
            'Original copy gikan sa lisensyadong doktor (naay PRC License Number) o sa City Health Office nga nagpamatuod nga ang senior citizen kay bedridden ug dili makabiyahe.',
        AppLanguage.fil:
            'Orihinal na kopya mula sa lisensyadong doktor (may PRC License Number) o sa City Health Office na nagpapatunay na ang senior citizen ay bedridden at hindi makabiyahe.',
      },
  'Authorization Letter': {AppLanguage.ceb: 'Authorization Letter', AppLanguage.fil: 'Authorization Letter'},
  'Signed by the senior citizen, or if they can no longer sign, with a right thumbmark witnessed and signed by the Punong Barangay or the Barangay Senior Citizen President.':
      {
        AppLanguage.ceb:
            'Kinahanglan pirmado sa senior citizen, o kung dili na makapirma, adunay right thumbmark nga gi-witness ug gipirmahan sa Punong Barangay o Barangay Senior Citizen President.',
        AppLanguage.fil:
            'Pirmado ng senior citizen, o kung hindi na makapirma, may right thumbmark na sinaksihan at pinirmahan ng Punong Barangay o ng Barangay Senior Citizen President.',
      },
  'Whole-body picture of the senior citizen': {
    AppLanguage.ceb: 'Whole-body picture sa senior citizen',
    AppLanguage.fil: 'Whole-body picture ng senior citizen',
  },
  'A recent photo showing the senior citizen lying down or in bed (printed on bond paper).': {
    AppLanguage.ceb: 'Bag-ong litrato nga nagpakita nga naghigda o naa sa katre ang senior citizen (i-print sa bond paper).',
    AppLanguage.fil: 'Bagong larawan na nagpapakitang nakahiga o nasa kama ang senior citizen (naka-print sa bond paper).',
  },
  'Proof of Life picture': {AppLanguage.ceb: 'Proof of Life picture', AppLanguage.fil: 'Proof of Life picture'},
  'A recent photo of the bedridden senior citizen and the representative together, holding the authorization letter and a current calendar or newspaper.':
      {
        AppLanguage.ceb:
            'Bag-ong litrato sa bedridden nga senior citizen ug sa representative nga magkauban samtang nagkupot sa authorization letter ug bag-ong kalendaryo o dyaryo.',
        AppLanguage.fil:
            'Bagong larawan ng bedridden na senior citizen at ng kinatawan na magkasama habang hawak ang authorization letter at bagong kalendaryo o diyaryo.',
      },
  "Senior citizen's OSCA ID": {AppLanguage.ceb: 'OSCA ID sa senior citizen', AppLanguage.fil: 'OSCA ID ng senior citizen'},
  'Original and 2–3 photocopies (with 3 specimen signatures or thumbmarks of the senior beside the photocopy).': {
    AppLanguage.ceb: 'Original ug 2–3 ka photocopies (naay 3 ka specimen signatures o thumbmarks sa senior sa kilid sa photocopy).',
    AppLanguage.fil: 'Orihinal at 2–3 photocopy (may 3 specimen signature o thumbmark ng senior sa gilid ng photocopy).',
  },
  "Representative's government-issued valid ID": {
    AppLanguage.ceb: 'Government-issued Valid ID sa representative',
    AppLanguage.fil: 'Government-issued Valid ID ng kinatawan',
  },
  'Original and 2–3 photocopies (with 3 specimen signatures of the representative beside the photocopy).': {
    AppLanguage.ceb: 'Original ug 2–3 ka photocopies (naay 3 ka specimen signatures sa representative sa kilid sa photocopy).',
    AppLanguage.fil: 'Orihinal at 2–3 photocopy (may 3 specimen signature ng kinatawan sa gilid ng photocopy).',
  },
  'Proof of Relationship': {AppLanguage.ceb: 'Proof of Relationship', AppLanguage.fil: 'Proof of Relationship'},
  'Photocopy of the PSA Birth Certificate (if child or grandchild) or Marriage Certificate (if spouse) to prove that the representative is a relative.':
      {
        AppLanguage.ceb:
            'Photocopy sa PSA Birth Certificate (kung anak/apo) o Marriage Certificate (kung kapikas) aron mapamatud-an nga paryente ang representative.',
        AppLanguage.fil:
            'Photocopy ng PSA Birth Certificate (kung anak/apo) o Marriage Certificate (kung asawa) para mapatunayang kamag-anak ang kinatawan.',
      },
  'Barangay Certification (if required)': {
    AppLanguage.ceb: 'Barangay Certification (kung gikinahanglan)',
    AppLanguage.fil: 'Barangay Certification (kung kailangan)',
  },
  'A certification from the barangay that the senior is a resident and is truly bedridden in that place.': {
    AppLanguage.ceb: 'Sertipikasyon gikan sa barangay nga nagpamatuod nga residente ang senior ug tinuod nga bedridden siya sa maong lugar.',
    AppLanguage.fil: 'Sertipikasyon mula sa barangay na nagpapatunay na residente ang senior at talagang bedridden siya sa lugar na iyon.',
  },
  // Intro and steps
  'Prepare these first. In step 4 you send a photo of each one; the originals are brought to OSCA later.': {
    AppLanguage.ceb: 'Andama kini una. Sa lakang 4 magpadala ka og litrato sa matag usa; ang mga original dad-on sa OSCA unya.',
    AppLanguage.fil: 'Ihanda muna ang mga ito. Sa hakbang 4 magpapadala ka ng larawan ng bawat isa; dadalhin sa OSCA ang mga orihinal mamaya.',
  },
  'See the full requirements': {AppLanguage.ceb: 'Tan-awa ang tibuok requirements', AppLanguage.fil: 'Tingnan ang buong requirements'},
  '4 short steps': {AppLanguage.ceb: '4 ka mubong lakang', AppLanguage.fil: '4 na maikling hakbang'},
  'The senior, the representative, a check of the details, then the documents. OSCA staff will review your request.': {
    AppLanguage.ceb: 'Ang senior, ang representante, pagsusi sa detalye, unya ang mga dokumento. Susihon sa kawani sa OSCA ang imong hangyo.',
    AppLanguage.fil: 'Ang senior, ang kinatawan, pagsuri ng detalye, at ang mga dokumento. Susuriin ng kawani ng OSCA ang iyong kahilingan.',
  },
  'Step {n} of 4': {AppLanguage.ceb: 'Lakang {n} sa 4', AppLanguage.fil: 'Hakbang {n} sa 4'},
  'Check the details': {AppLanguage.ceb: 'Susiha ang mga detalye', AppLanguage.fil: 'Suriin ang mga detalye'},
  'Send the documents': {AppLanguage.ceb: 'Ipadala ang mga dokumento', AppLanguage.fil: 'Ipadala ang mga dokumento'},
  'If something is wrong, tap Back to change it.': {
    AppLanguage.ceb: 'Kung naay sayop, pinduta ang Balik aron usbon.',
    AppLanguage.fil: 'Kung may mali, pindutin ang Bumalik para baguhin.',
  },
  'Send again': {AppLanguage.ceb: 'Ipadala pag-usab', AppLanguage.fil: 'Ipadala muli'},
  // Documents
  'Take a clear photo of each document, or choose a PDF or Word file.': {
    AppLanguage.ceb: 'Kuhai og klaro nga litrato ang matag dokumento, o pilia ang PDF o Word nga file.',
    AppLanguage.fil: 'Kumuha ng malinaw na larawan ng bawat dokumento, o pumili ng PDF o Word na file.',
  },
  'Take photo': {AppLanguage.ceb: 'Kuha og litrato', AppLanguage.fil: 'Kumuha ng larawan'},
  'Choose file': {AppLanguage.ceb: 'Pili og file', AppLanguage.fil: 'Pumili ng file'},
  'Remove': {AppLanguage.ceb: 'Tangtangon', AppLanguage.fil: 'Alisin'},
  'Ready to send': {AppLanguage.ceb: 'Andam na ipadala', AppLanguage.fil: 'Handa nang ipadala'},
  'Only if OSCA asks for it.': {AppLanguage.ceb: 'Kung pangayoon lang sa OSCA.', AppLanguage.fil: 'Kung hihingin lang ng OSCA.'},
  'Please add this document.': {AppLanguage.ceb: 'Palihug idugang kini nga dokumento.', AppLanguage.fil: 'Pakidagdag ang dokumentong ito.'},
  'Please add a photo or file for every required document.': {
    AppLanguage.ceb: 'Palihug idugang ang litrato o file sa matag kinahanglanon nga dokumento.',
    AppLanguage.fil: 'Pakidagdag ang larawan o file ng bawat kailangang dokumento.',
  },
  'This file is too large. The limit is 5 MB.': {
    AppLanguage.ceb: 'Dako kaayo kini nga file. Ang limit kay 5 MB.',
    AppLanguage.fil: 'Masyadong malaki ang file na ito. Ang limit ay 5 MB.',
  },
  'The photo or file could not be opened. Please try again.': {
    AppLanguage.ceb: 'Dili maablihan ang litrato o file. Palihug sulayi pag-usab.',
    AppLanguage.fil: 'Hindi mabuksan ang larawan o file. Pakisubukan muli.',
  },
  'Sending {done} of {total}…': {AppLanguage.ceb: 'Gipadala ang {done} sa {total}…', AppLanguage.fil: 'Ipinapadala ang {done} sa {total}…'},
  'Your request was saved. Tap Send again to send the remaining files.': {
    AppLanguage.ceb: 'Natipig na ang imong hangyo. Pinduta ang Ipadala pag-usab aron ipadala ang nabilin nga mga file.',
    AppLanguage.fil: 'Na-save na ang iyong kahilingan. Pindutin ang Ipadala muli para maipadala ang natitirang mga file.',
  },
  'Accepted by OSCA': {AppLanguage.ceb: 'Gidawat sa OSCA', AppLanguage.fil: 'Tinanggap ng OSCA'},
  'Sent: waiting for OSCA': {AppLanguage.ceb: 'Napadala: naghulat sa OSCA', AppLanguage.fil: 'Naipadala: hinihintay ang OSCA'},
  'Not accepted: please send a new one': {
    AppLanguage.ceb: 'Wala gidawat: palihug padala og bag-o',
    AppLanguage.fil: 'Hindi tinanggap: pakipadala ng bago',
  },
  'Not sent yet': {AppLanguage.ceb: 'Wala pa napadala', AppLanguage.fil: 'Hindi pa naipapadala'},
  'Documents you sent': {AppLanguage.ceb: 'Mga dokumento nga imong gipadala', AppLanguage.fil: 'Mga dokumentong ipinadala mo'},
  'Send documents': {AppLanguage.ceb: 'Ipadala ang mga dokumento', AppLanguage.fil: 'Ipadala ang mga dokumento'},
  'Send {n} file(s)': {AppLanguage.ceb: 'Ipadala ang {n} ka file', AppLanguage.fil: 'Ipadala ang {n} file'},
  'Your documents were sent.': {AppLanguage.ceb: 'Napadala na ang imong mga dokumento.', AppLanguage.fil: 'Naipadala na ang iyong mga dokumento.'},
  // After approval
  'Bring these to the OSCA office': {AppLanguage.ceb: 'Dad-a kini sa opisina sa OSCA', AppLanguage.fil: 'Dalhin ito sa opisina ng OSCA'},
  'Bring the originals': {AppLanguage.ceb: 'Dad-a ang mga original', AppLanguage.fil: 'Dalhin ang mga orihinal'},
  'The photos you sent were only for checking. Your representative must bring the original documents and photocopies to the OSCA office.': {
    AppLanguage.ceb:
        'Ang mga litrato nga imong gipadala alang lang sa pagsusi. Kinahanglan dad-on sa imong representante ang mga original nga dokumento ug photocopies sa opisina sa OSCA.',
    AppLanguage.fil:
        'Ang mga larawang ipinadala mo ay para lang sa pagsusuri. Kailangang dalhin ng iyong kinatawan ang mga orihinal na dokumento at photocopy sa opisina ng OSCA.',
  },
  'OSCA checked your documents. Your representative must now bring the originals and photocopies to the OSCA office.': {
    AppLanguage.ceb:
        'Gisusi na sa OSCA ang imong mga dokumento. Kinahanglan na dad-on sa imong representante ang mga original ug photocopies sa opisina sa OSCA.',
    AppLanguage.fil:
        'Nasuri na ng OSCA ang iyong mga dokumento. Kailangan nang dalhin ng iyong kinatawan ang mga orihinal at photocopy sa opisina ng OSCA.',
  },
  'See what to bring': {AppLanguage.ceb: 'Tan-awa kung unsay dad-on', AppLanguage.fil: 'Tingnan kung ano ang dadalhin'},
  'OK, I understand': {AppLanguage.ceb: 'Sige, nasabtan nako', AppLanguage.fil: 'Sige, naiintindihan ko'},
  // Server messages about files
  'The file is too large. The limit is 5 MB.': {
    AppLanguage.ceb: 'Dako kaayo ang file. Ang limit kay 5 MB.',
    AppLanguage.fil: 'Masyadong malaki ang file. Ang limit ay 5 MB.',
  },
  'Send a photo (JPG or PNG), a PDF or a Word document.': {
    AppLanguage.ceb: 'Padala og litrato (JPG o PNG), PDF o Word nga dokumento.',
    AppLanguage.fil: 'Magpadala ng larawan (JPG o PNG), PDF o Word na dokumento.',
  },
  'This requirement already has 3 files. Remove one before adding another.': {
    AppLanguage.ceb: 'Naay 3 na ka file kini nga requirement. Tangtangi ang usa una modugang.',
    AppLanguage.fil: 'May 3 file na ang requirement na ito. Mag-alis muna ng isa bago magdagdag.',
  },
  'There is no open request to add documents to.': {
    AppLanguage.ceb: 'Walay bukas nga hangyo nga madugangan og dokumento.',
    AppLanguage.fil: 'Walang bukas na kahilingan na madadagdagan ng dokumento.',
  },
  'You have uploaded the most files allowed today. Please try again tomorrow, or visit the OSCA office.': {
    AppLanguage.ceb: 'Naabot na nimo ang kinadaghanang file karong adlawa. Palihug sulayi ugma, o adto sa opisina sa OSCA.',
    AppLanguage.fil: 'Naabot mo na ang pinakamaraming file ngayong araw. Pakisubukan bukas, o pumunta sa opisina ng OSCA.',
  },
  // Dashboard: Proxy & Bedridden tabs
  'Online requests': {AppLanguage.ceb: 'Mga hangyo online', AppLanguage.fil: 'Mga kahilingan online'},
  'Registered representatives': {AppLanguage.ceb: 'Mga narehistrong representante', AppLanguage.fil: 'Mga rehistradong kinatawan'},
};
