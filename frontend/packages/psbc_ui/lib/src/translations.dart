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
  'Contact your OSCA administrator.': {
    AppLanguage.ceb: 'Kontaka ang imong OSCA administrator.',
    AppLanguage.fil: 'Makipag-ugnayan sa iyong OSCA administrator.',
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
  'Administrator': {AppLanguage.ceb: 'Administrator', AppLanguage.fil: 'Administrator'},
  'Records Officer': {AppLanguage.ceb: 'Records Officer', AppLanguage.fil: 'Records Officer'},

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
};
