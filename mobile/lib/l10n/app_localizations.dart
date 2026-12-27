// Lightweight hand-written localization (English + Hebrew).
//
// We avoid Flutter's gen_l10n/build_runner step and instead keep a simple
// map-backed lookup. Flutter applies RTL automatically for the 'he' locale, so
// switching locale flips the whole UI direction. Numeric/graph content is left
// in its source form (per product decision) — only UI chrome is translated.

import 'package:flutter/material.dart';
import 'package:mobile/models/reading.dart';

class AppLocalizations {
  final Locale locale;
  AppLocalizations(this.locale);

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        AppLocalizations(const Locale('en'));
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static const supportedLocales = [Locale('en'), Locale('he')];

  static const Map<String, Map<String, String>> _values = {
    'en': {
      'appTitle': 'Air Quality',
      'mapTitle': 'Air Quality Map',
      'listTitle': 'Sensors',
      'tableTitle': 'Data Table',
      'graphsTitle': 'Graphs',
      'aboutTitle': 'About',
      'navMap': 'Map',
      'navList': 'Sensors',
      'navTable': 'Table',
      'navGraphs': 'Graphs',
      'navAbout': 'About',
      'refresh': 'Refresh',
      'searchHint': 'Search location (e.g., תל אביב, Modi\'in)',
      'showing': 'Showing',
      'temperature': 'Temperature',
      'humidity': 'Humidity',
      'tenMinAverage': '10-minute average',
      'chartHint': 'Line chart. The same values are listed in the Table tab.',
      'zoomHint': 'Scroll or pinch on the graph to zoom',
      'zoomIn': 'Zoom in',
      'zoomOut': 'Zoom out',
      'panEarlier': 'Earlier',
      'panLater': 'Later',
      'zoomReset': 'Show the whole range',
      'markerHint': 'Opens details',
      'differsFromNearby':
          'Very different from nearby sensors: {m}. Not used in the map colors or the Home value.',
      'legendRange': 'from {a} to {b}',
      'legalTitle': 'Legal and accessibility',
      'privacyPolicy': 'Privacy policy',
      'termsOfUse': 'Terms of use',
      'accessibilityStatement': 'Accessibility statement',
      'licensesTitle': 'Licenses and attribution',
      'backToApp': 'Back to the app',
      'lastUpdated': 'Last updated',
      'openSourceLicenses': 'Open source licenses',
      'licDataTitle': 'Air quality data',
      'licData': 'Measurements come from public outdoor community sensors of PurpleAir (purpleair.com). Temperature and humidity are estimates of outdoor conditions calculated from the sensor readings.',
      'licMapsTitle': 'Maps',
      'licMaps': 'Map tiles by MapTiler (maptiler.com). Map data: (c) OpenStreetMap contributors, available under the Open Database License (openstreetmap.org/copyright).',
      'licFontsTitle': 'Fonts',
      'licFonts': 'Rubik, copyright The Rubik Project Authors, under the SIL Open Font License 1.1.',
      'licIconsTitle': 'Icons',
      'licIcons': 'Material Icons by Google, under the Apache License 2.0.',
      'licCodeTitle': 'Software',
      'licCode': 'Built with Flutter and open source packages, each under its own license. See the list below.',
      'paramTemp': 'Temp',
      'paramHumidity': 'Humidity',
      'catGood': 'Good',
      'catModerate': 'Moderate',
      'catSensitive': 'Unhealthy for Sensitive Groups',
      'catUnhealthy': 'Unhealthy',
      'catVeryUnhealthy': 'Very Unhealthy',
      'catHazardous': 'Hazardous',
      'catUnknown': 'Unknown',
      'rsNoData': 'No data from either channel',
      'rsBothFlagged': 'Both channels flagged by PurpleAir',
      'rsRemainingNearZero': 'The remaining channel reads near zero',
      'rsRemainingNoParticles': 'The remaining channel counts no particles',
      'rsChannelAMissing': 'Channel A is not reporting',
      'rsChannelBMissing': 'Channel B is not reporting',
      'rsChannelARange': 'Channel A is out of range',
      'rsChannelBRange': 'Channel B is out of range',
      'rsChannelsDisagree': 'Channels A and B disagree ({p}%)',
      'rsLowConfidence': 'Low confidence ({c}%)',
      'rsVeryLowConfidence': 'Very low confidence ({c}%)',
      'rsReadsNearZero': 'reads near zero',
      'colorSurface': 'Color surface',
      'legendLabel': 'Color scale',
      'epaCorrected': 'PM2.5 (EPA-corrected, diagnostic)',
      'area': 'Area',
      'pickSensor': 'Pick a sensor',
      'range6h': '6 h',
      'range24h': '24 h',
      'range7d': '7 d',
      'range30d': '30 d',
      'rangeCustom': 'Custom',
      'customRangeTitle': 'Custom range',
      'rangeFrom': 'From',
      'rangeTo': 'To',
      'apply': 'Apply',
      'cancel': 'Cancel',
      'invalidRange': 'The end must be after the start',
      'averaging': 'Averaging',
      'avgAuto': 'Auto',
      'avgRaw': 'Every reading',
      'avg5m': '5 min',
      'avg10m': '10 min',
      'avg30m': '30 min',
      'avg1h': '1 hour',
      'avg1d': '1 day',
      'selectAll': 'Select all',
      'clearAll': 'Clear',
      'allBoxes': 'All areas',
      'rows': 'rows',
      'historyLoadFailed': 'Could not load history',
      'tooltipSensorsHint': 'Pick at least one sensor and one parameter',
      'statusOk': 'OK',
      'statusDegraded': 'Degraded',
      'statusStale': 'Stale',
      'statusUnreliable': 'Unreliable',
      'statusOffline': 'Offline',
      'estTemperature': 'Estimated temperature',
      'relHumidity': 'Relative humidity',
      'pressure': 'Pressure',
      'location': 'Location',
      'noSensors': 'No sensors available',
      'loading': 'Loading…',
      'sensor': 'Sensor',
      'time': 'Time',
      'status': 'Status',
      'rangeHours': 'Hours',
      'rangeDay': 'Day',
      'rangeWeek': 'Week',
      'selectParameters': 'Parameters',
      'selectSensors': 'Sensors',
      'channelA': 'Channel A',
      'channelB': 'Channel B',
      'average': 'Average',
      'language': 'Language',
      'noData': 'No data for this selection',
      'current': 'Current',
      'history': 'History',
      'aboutAppName': 'Air Quality Monitor',
      'aboutSectionAbout': 'About',
      'aboutBody':
          'This app displays real-time air quality data from PurpleAir sensors. It shows PM2.5 levels, AQI values, and other environmental metrics for monitoring air quality in your area.',
      'aboutSectionFeatures': 'Features',
      'featureSearchTitle': 'Location Search',
      'featureSearchDesc': 'Search by city or address name',
      'featureRealtimeTitle': 'Real-time Data',
      'featureRealtimeDesc': 'Live updates every 5 minutes',
      'featureColorTitle': 'AQI Color Coding',
      'featureColorDesc': 'Easy visual air quality assessment',
      'featureSensorsTitle': 'Sensor Locations',
      'featureSensorsDesc': 'Map view of nearby sensors',
      'featureHistoryTitle': 'Historical Data',
      'featureHistoryDesc': 'Track air quality trends',
      'aboutSectionDataSource': 'Data Source',
      'dataSourceTitle': 'Powered by PurpleAir',
      'dataSourceBody':
          'Real-time air quality data collected from a global network of PurpleAir sensors.',
      'aboutSectionAqiScale': 'AQI Scale',
      'aqiGoodDesc': 'Air quality is satisfactory',
      'aqiModerateDesc': 'Air quality is acceptable',
      'aqiSensitiveDesc':
          'Members of sensitive groups may experience health effects',
      'aqiUnhealthyDesc': 'Everyone may begin to experience health effects',
      'aqiVeryUnhealthyDesc': 'Health warning of emergency conditions',
      'aqiHazardousDesc':
          'Health alert: The entire population is more likely to be affected',
      'offlineBanner': "Can't reach the server. Showing the last data received.",
      'locationNotFound': 'Location not found. Try another search.',
      'serverUnreachable': "Can't reach the server. Retrying automatically…",
      'searchFailed': 'Search failed. Check your connection and try again.',
      'accountSection': 'Account',
      'staffLoginTitle': 'Staff and researcher login',
      'staffLoginHint': 'Only for lab staff and invited researchers. The map and the data are open to everyone without an account.',
      'loginTitle': 'Log in',
      'emailLabel': 'Email',
      'passwordLabel': 'Password',
      'showPassword': 'Show password',
      'hidePassword': 'Hide password',
      'forgotPassword': 'Forgot your password?',
      'logout': 'Log out',
      'roleAdmin': 'Administrator',
      'roleResearcher': 'Researcher',
      'changePassword': 'Change password',
      'currentPassword': 'Current password',
      'newPassword': 'New password',
      'repeatPassword': 'Repeat the new password',
      'passwordRules': 'At least 10 characters. A few unrelated words are easy to remember and hard to guess.',
      'passwordsDiffer': 'The two passwords are different.',
      'passwordChanged': 'Password changed. Your other devices were logged out.',
      'mustChangePassword': 'Choose a new password before you continue.',
      'save': 'Save',
      'devicesTitle': 'Logged-in devices',
      'devicesHint': 'Each login lasts 12 hours. Log out a device you don\'t recognize, then change your password.',
      'thisDevice': 'This device',
      'otherDevice': 'Another device',
      'deviceTimes': 'Logged in {start} · last used {last}',
      'resetTitle': 'Reset password',
      'resetIntro': 'Enter the email address of your account. If it has an account, we will email a link to choose a new password. The link works for 60 minutes.',
      'sendLink': 'Send link',
      'resetSent': 'If this address has an account, a link is on its way. Check your inbox and your spam folder.',
      'chooseNewPassword': 'Choose a new password',
      'setPasswordAndLogin': 'Set password and log in',
      'inviteTitle': 'Set up your account',
      'inviteGreeting': 'Hello {name}. Choose a password for {email} to finish setting up your account.',
      'linkInvalid': 'This link has expired or was already used. Ask the administrator for a new invitation, or request a new reset link.',
      'errInvalidCredentials': 'Wrong email or password.',
      'errAccountLocked': 'Too many wrong passwords, so the account is locked for 30 minutes. You can also reset the password by email.',
      'errTooShort': 'The password must have at least 10 characters.',
      'errTooLong': 'The password is too long.',
      'errSameAsEmail': 'The password can\'t be your email address.',
      'errWrongPassword': 'The current password is wrong.',
      'errSamePassword': 'The new password is the same as the current one.',
      'errRateLimited': 'Too many attempts. Try again in {minutes} minutes.',
      'errNetwork': 'Can\'t reach the server. Check your connection and try again.',
      'errInvalidEmail': 'Enter a valid email address.',
      'errSessionExpired': 'Your login has ended. Please log in again.',
      'errGeneric': 'Something went wrong. Try again.',
      'fieldRequired': 'Required',
      'navResearch': 'Research',
      'resTitle': 'Research data',
      'resIntro': 'Choose sensors, days and columns, look at a preview, then download a file or a script.',
      'resSensors': 'Sensors',
      'resChooseSensors': 'Choose sensors',
      'resSearchSensors': 'Search by name or number',
      'resSelectAll': 'Select all',
      'resHiddenTag': 'hidden from the map',
      'resNoReadings': 'No readings yet',
      'resCoverage': 'Data from {first} to {last}',
      'resAddIndex': 'PurpleAir sensor number',
      'resAdd': 'Add',
      'resAddIndexHint': 'A sensor we don\'t have? Add it by its number (from a map.purpleair.com link). Only the script can fetch it.',
      'resBadIndex': 'Enter the sensor\'s number',
      'resNotOurs': 'from PurpleAir',
      'resDates': 'Days',
      'resFirstDay': 'First day',
      'resLastDay': 'Last day',
      'resLast7': 'Last 7 days',
      'resLast30': 'Last 30 days',
      'resAllData': 'All the data we have',
      'resDayRule': 'Whole days in the chosen time zone. The last day is included.',
      'avg6h': '6 hours',
      'resTimeZone': 'Time zone',
      'resTzIsrael': 'Israel time',
      'resTzUtc': 'UTC',
      'resColumns': 'Columns',
      'resColumnsNote': 'Every file also has the sensor number, name and position, the time in UTC and in local time, how many readings were averaged, and where each row came from. The file\'s header explains every column.',
      'resRawOnly': 'Only with "Every reading"',
      'resGroupPm': 'Particulate matter',
      'resGroupPmChannels': 'Particulate matter per channel',
      'resGroupPmCf1': 'Particulate matter, CF=1',
      'resGroupClimate': 'Temperature, humidity and pressure',
      'resGroupClimateChannels': 'Temperature, humidity and pressure per channel',
      'resGroupCounts': 'Particle counts',
      'resGroupDiagnostics': 'Sensor diagnostics',
      'resAdvanced': 'Script options',
      'resExtraFields': 'Extra PurpleAir fields',
      'resExtraFieldsHint': 'PurpleAir field names we don\'t store, separated by commas. The script fetches them from PurpleAir.',
      'resExtraFieldsBad': 'Use up to 20 PurpleAir field names: lower-case letters, digits, "_" and ".".',
      'resPreview': 'Preview',
      'resDownloadCsv': 'Download CSV',
      'resDownloadJson': 'Download JSON',
      'resDownloadScript': 'Download script',
      'resFilesNote': 'CSV and JSON files hold only our data. The script fetches the rest from PurpleAir with your own PurpleAir key, which stays on your computer.',
      'resNeedsScript': 'Some sensors are not in our database. Download the script, or remove them.',
      'resWebOnly': 'Downloads work on the website. Open the app in a browser to download.',
      'resDownloadStarted': 'The download has started. A large file can take a few minutes.',
      'resNeedSensor': 'Choose at least one sensor.',
      'resNeedField': 'Choose at least one column.',
      'resBadDays': 'The last day can\'t be before the first.',
      'resPreviewRows': '{n} rows.',
      'resPreviewTruncated': 'The first {n} rows. The file has them all.',
      'resTooManyExports': 'You can download up to 20 files an hour. Try again in {minutes} minutes.',
      'resMustChangePassword': 'Choose a new password before using research data.',
      'resNotFound': 'Some sensors are no longer in our database. Reload the page and choose again.',
      'resInvalid': 'The server did not accept this choice. Check the days and columns.',
      'resRetry': 'Try again',
      'navAdmin': 'Admin',
      'admTitle': 'Administration',
      'admAllOk': 'All systems normal',
      'admNeedsAttention': 'Needs attention',
      'admPollerNeverRan': 'The poller has not run yet',
      'admPollerRan': 'Data collection last ran {time}',
      'admPollerStopped': 'Data collection stopped: last run {time}',
      'admRunningAt': 'Running · last run {time}',
      'admStoppedAt': 'Stopped · last run {time}',
      'admSummaryCounts': 'Sensors: {sensors} · active areas: {areas} · failed polls (24 h): {failures}',
      'admRemainingPoints': 'PurpleAir points left: {points}',
      'admNoKeyInUse': 'No PurpleAir key: data is not being collected.',
      'admStatus': 'System status',
      'admStatusHint': 'Data collection, recent polls, storage',
      'admUsers': 'Users',
      'admUsersHint': 'Invite, roles, deactivate',
      'admKeys': 'PurpleAir keys',
      'admKeysHint': 'The key used to collect data',
      'admAreas': 'Polling areas',
      'admAreasHint': 'Where sensors are collected from',
      'admSensors': 'Sensors',
      'admSensorsHint': 'Rename or hide from the map',
      'admSettings': 'Settings',
      'admSettingsHint': 'Polling interval, data retention',
      'admActivity': 'Activity log',
      'admActivityHint': 'Who did what, and when',
      'admPoller': 'Data collection',
      'admFailures24h': 'Failed polls (24 h)',
      'admKeyInUse': 'PurpleAir key in use',
      'admPointsLeft': 'PurpleAir points left',
      'admReadings': 'Stored readings (about)',
      'admDatabaseSize': 'Database size',
      'admCacheSize': 'Cache size',
      'admRecentPolls': 'Recent polls',
      'admNoPolls': 'No polls yet.',
      'admPollFailed': 'Failed',
      'admPollResult': 'Sensors: {sensors}, new readings: {inserted}',
      'admKeyFromEnv': 'From the server settings',
      'admKeyNone': 'None',
      'admActive': 'Active',
      'admPaused': 'Paused',
      'admFailing': 'Failing',
      'admNotPolledYet': 'Not polled yet',
      'admLastPoll': 'Last poll {time}',
      'admSensorsStored': 'Sensors stored: {n}',
      'admNoAreas': 'No polling areas yet.',
      'admInvite': 'Invite',
      'admInviteTitle': 'Invite someone',
      'admInviteAgain': 'Send the invitation again',
      'admInviteExplain': 'They get an email with a link to choose a password. The link works for 72 hours.',
      'admInviteSent': 'Invitation sent.',
      'admSendInvite': 'Send invitation',
      'admFullName': 'Full name',
      'admOrganization': 'Organization (optional)',
      'admRoleResearcher': 'Researcher',
      'admRoleAdmin': 'Administrator',
      'admInvited': 'Invited',
      'admDeactivated': 'Deactivated',
      'admYou': 'you',
      'admNeverLoggedIn': 'Never logged in',
      'admLastLogin': 'Last login {time}',
      'admMakeAdmin': 'Make administrator',
      'admMakeResearcher': 'Make researcher',
      'admDeactivate': 'Deactivate',
      'admDeactivateTitle': 'Deactivate this account?',
      'admDeactivateBody': '{name} will be logged out everywhere and can\'t log in until the account is restored.',
      'admRestore': 'Restore account',
      'admSaved': 'Saved.',
      'admKeyEnvExplain': 'No key has been added here, so the key from the server settings (PURPLEAIR_API_KEY) is used.',
      'admAddKey': 'Add a key',
      'admKeysExplain': 'Keys are checked with PurpleAir before saving and stored encrypted; only the last 4 characters are shown. Data collection uses the key in use from its next run.',
      'admNoStoredKeys': 'No keys added yet.',
      'admInUse': 'In use',
      'admKeyFailed': 'Check failed',
      'admKeyAddedOn': 'Added {time}',
      'admKeyChecked': 'checked {time}',
      'admMore': 'More',
      'admKeyCheck': 'Check with PurpleAir',
      'admKeyUse': 'Use this key',
      'admDelete': 'Delete',
      'admDeleted': 'Deleted.',
      'admKeyWorks': 'The key works.',
      'admKeySwitched': 'Data collection will use this key from its next run.',
      'admKeyDeactivateTitle': 'Stop using this key?',
      'admKeyDeactivateBody': 'Data collection falls back to the key in the server settings, if there is one; otherwise it stops.',
      'admKeyDeleteTitle': 'Delete this key?',
      'admKeyDeleteBody': '"{label}" will be removed from this app. It stays valid at PurpleAir until you delete it there.',
      'admAddKeyExplain': 'A PurpleAir READ key, from develop.purpleair.com.',
      'admKeyLabel': 'Name',
      'admKeyLabelHint': 'e.g. Lab key 2027',
      'admKeyValue': 'PurpleAir key',
      'admKeyUseNow': 'Use it now',
      'admCheckAndSave': 'Check and save',
      'admKeyAdded': 'Key saved.',
      'admKeyAddedPoints': 'Key saved. PurpleAir points left: {points}',
      'admAddArea': 'Add an area',
      'admEditArea': 'Edit area',
      'admAreasExplain': 'Data collection asks PurpleAir for every outdoor sensor inside each active area.',
      'admEdit': 'Edit',
      'admPause': 'Pause',
      'admResume': 'Resume',
      'admAreaPaused': 'Area paused.',
      'admAreaResumed': 'Area resumed; it is collected at the next run.',
      'admAreaDeleteTitle': 'Delete this area?',
      'admAreaDeleteBody': '"{name}" will no longer be collected. Its sensors and readings stay.',
      'admAreaName': 'Area name',
      'admAreaTapFirst': 'Tap one corner of the area on the map, then the opposite corner.',
      'admGoToPlace': 'Go to a place',
      'admNoPlaces': 'No places found.',
      'admUseOutline': 'Use the outline of {name}',
      'admTypeEdges': 'Type coordinates instead',
      'admHideEdges': 'Hide the coordinates',
      'admAreaSize': 'About {ns} km north to south and {ew} km east to west',
      'admAreaTapSecond': 'Now tap the opposite corner.',
      'admNorth': 'North (latitude)',
      'admSouth': 'South (latitude)',
      'admEast': 'East (longitude)',
      'admWest': 'West (longitude)',
      'admAreaDraw': 'Tap two opposite corners on the map.',
      'admAreaBadShape': 'North must be above south and east right of west.',
      'admAreaTooBig': 'An area can be at most 2 degrees each way. Draw several smaller ones.',
      'admAreaNeedsName': 'Give the area a name.',
      'admEstimate': 'Check sensors and cost',
      'admEstimateSensors': 'Outdoor sensors PurpleAir has here: {n} ({stored} already in our database).',
      'admEstimatePoints': 'Collecting it would use up to about {points} points a month.',
      'admEstimateNote': 'An upper estimate: sensors × fields requested × polls a month at the current interval.',
      'admSaveArea': 'Save area',
      'admAreaSaveNote': 'A saved area is collected from the next run, within a few minutes.',
      'admDisplayName': 'Name on the map',
      'admDisplayNameHint': 'Leave empty to use the name from PurpleAir.',
      'admHideSensor': 'Hide from the public',
      'admHideSensorHint': 'Hidden sensors are left out of the map, lists and graphs. Researchers still see them.',
      'admSave': 'Save',
      'admHidden': 'Hidden',
      'admLastReading': 'Last reading {time}',
      'admPurpleAirName': 'PurpleAir: {name}',
      'admInterval': 'Polling interval',
      'admIntervalHint': 'How often every area is collected. More often uses more PurpleAir points.',
      'admMinutes': '{m} min',
      'admDaysN': '{n} days',
      'admArrow': '→',
      'admShown': 'Shown',
      'admEdgesChanged': 'new edges',
      'admNameFromPurpleAir': 'name from PurpleAir',
      'admKeyEnding': 'key ending {hint}',
      'admDetResearch': 'Sensors: {sensors} · days: {days} · averaging: {bucket} · columns: {fields}',
      'admRetention': 'Data retention',
      'admRetentionHint': 'How many days of readings to keep. Older readings are deleted every night.',
      'admDays': 'Days',
      'admRange': '{min} to {max}',
      'admRetentionLowerNote': 'Lowering it deletes data for good, so a confirmation code is emailed to you first.',
      'admCodeTitle': 'Confirmation code',
      'admCodeBody': 'We emailed you a 6-digit code to keep readings for {days} days. It works for {minutes} minutes.',
      'admCode': 'Code',
      'admConfirm': 'Confirm',
      'admAllActions': 'All actions',
      'admSomeone': 'Someone (account deleted)',
      'admNoActivity': 'Nothing here yet.',
      'admLoadMore': 'Load more',
      'admActivityNote': 'Entries are kept for one year. Keys, codes and passwords are never written here.',
      'admErrNotFound': 'It no longer exists. Reload the page.',
      'admErrNotYourself': 'You can\'t change your own account here.',
      'admErrLastAdmin': 'There must always be at least one administrator.',
      'admErrAccountExists': 'An active account with this email already exists.',
      'admErrEmailFailed': 'The email could not be sent. Try again later.',
      'admErrKeyRejected': 'PurpleAir did not accept this key.',
      'admErrKeyNotRead': 'This is not a READ key. Use the READ key from develop.purpleair.com.',
      'admErrKeyInUse': 'Stop using this key before deleting it.',
      'admErrPurpleAir': 'PurpleAir could not be reached. Try again in a moment.',
      'admErrEncryptionMissing': 'Keys can\'t be stored yet: DATA_ENCRYPTION_KEYS is missing from the server settings.',
      'admErrEncryptionChanged': 'The stored key can\'t be opened: DATA_ENCRYPTION_KEYS on the server has changed. Add the key again.',
      'admErrNoKey': 'Add a PurpleAir key first.',
      'admErrNameTaken': 'Another area already has this name.',
      'admErrOutOfRange': 'That value is outside the allowed range.',
      'admErrCodeInvalid': 'The code is wrong or has expired. Ask for a new one.',
      'admErrInvalid': 'Check the values and try again.',
      'audit_login': 'Logged in',
      'audit_login_failed': 'Failed login',
      'audit_account_locked': 'Account locked',
      'audit_session_revoked': 'Device logged out',
      'audit_password_changed': 'Password changed',
      'audit_password_reset_requested': 'Password reset requested',
      'audit_password_reset': 'Password reset',
      'audit_user_invited': 'Invited a user',
      'audit_invitation_accepted': 'Invitation accepted',
      'audit_user_role_changed': 'Role changed',
      'audit_user_deactivated': 'Account deactivated',
      'audit_user_reactivated': 'Account restored',
      'audit_purpleair_key_added': 'PurpleAir key added',
      'audit_purpleair_key_activated': 'PurpleAir key put in use',
      'audit_purpleair_key_deactivated': 'PurpleAir key taken out of use',
      'audit_purpleair_key_deleted': 'PurpleAir key deleted',
      'audit_area_added': 'Polling area added',
      'audit_area_changed': 'Polling area changed',
      'audit_area_deleted': 'Polling area deleted',
      'audit_sensor_changed': 'Sensor changed',
      'audit_setting_changed': 'Setting changed',
      'audit_research_export': 'Research data downloaded',
      'audit_research_script': 'Download script requested',
      'navHome': 'Home',
      'homeTitle': 'Air quality near you',
      'homeChange': 'Change',
      'homeEstimated': 'Estimated from the {n} nearest sensors',
      'homeOneSensor': 'From this sensor',
      'homeNoCurrent': 'No working sensor nearby right now. The history below is still measured data.',
      'homeLoading': 'Loading the latest readings…',
      'homeTodaySoFar': 'Today so far',
      'homeTodayAqi': 'Today so far: AQI {aqi}',
      'homeTodayEmpty': 'No readings yet today.',
      'homeHistoryFailed': 'Couldn\'t load the history. Pull down to try again.',
      'hourCardTitle': 'This hour on other days',
      'hourCardSentence': 'Between {from} and {to} over the past {n} days, the average AQI here was {aqi}.',
      'hourCardDaySentence': 'On {day} between {from} and {to}, the AQI here was {aqi}.',
      'hourCardNoDay': 'No readings on {day} between {from} and {to}.',
      'hourCardNoAverage': 'No readings between {from} and {to} on these days.',
      'hourCardLeftOut': 'Days left out of the average: {n}',
      'hourCardEmpty': 'There is not enough history here yet. Come back after a day of readings.',
      'hourCardMeasured': 'Measured values only, no forecast.',
      'hourCardTapHint': 'Tap a day to leave it out of the average, or to bring it back.',
      'hourCardHour': 'Hour',
      'pastDays': 'Past {n} days',
      'pickDay': 'Pick a day',
      'backToDays': 'Back to the past days',
      'unusualHint': '{day} looks unusual. Leave it out of the average?',
      'leaveOut': 'Leave out',
      'dayLeftOut': 'left out of the average',
      'dayNoData': 'no readings',
      'nearestSensors': 'Nearest sensors',
      'unitKm': 'km',
      'unitM': 'm',
      'choosePlaceTitle': 'Where should we show the air for?',
      'choosePlaceBody': 'Choose your home, work or any place you care about. We estimate the air there from the nearest sensors.',
      'useMyLocation': 'Use my location',
      'searchPlace': 'Search for a place',
      'pickOnMap': 'Choose on the map',
      'followSensor': 'Follow one sensor',
      'placePrivacyNote': 'Your place is saved only on this device. It is never sent to our server: the app asks the server for the readings of the nearest sensors and works out the estimate itself.',
      'skipWholeArea': 'Skip, show the whole area',
      'locationOnceNote': 'We read your location once, now, and save that spot on this device. The app does not follow you: if you move, choose again.',
      'locationReading': 'Finding your location…',
      'locOutside': 'We don\'t have sensors at your location yet. We currently cover: {areas}. Please choose a place inside one of them.',
      'placeOutside': 'We don\'t have sensors at this place yet. We currently cover: {areas}.',
      'locDenied': 'Location permission was refused. You can allow it in the browser settings, or choose another option.',
      'locUnavailable': 'Your location couldn\'t be found. Try again or choose another option.',
      'locUnsupported': 'This browser can\'t share a location here. Please choose another option.',
      'myLocationLabel': 'My location (saved once)',
      'mapPickTitle': 'Choose on the map',
      'mapPickHint': 'Move the map so the pin sits on your place.',
      'mapPickUse': 'Use this place',
      'mapPickLabel': 'Place on the map',
      'cityLabel': 'City',
      'forgetPlace': 'Forget this place',
      'wholeArea': '{area}, whole area',
      'installBannerTitle': 'Add this app to your home screen',
      'installButton': 'Install',
      'installHide': 'Hide',
      'installTitle': 'Add to home screen',
      'installIntro': 'It opens full screen like any app, with nothing to download from a store.',
      'installWhichDevice': 'Which device are you using?',
      'installWhichBrowser': 'Which browser?',
      'deviceIphone': 'iPhone or iPad',
      'deviceAndroid': 'Android',
      'deviceOther': 'Computer or other',
      'browserOther': 'Other',
      'installNow': 'Install now',
      'installDone': 'Done',
      'installDontShow': 'Don\'t show again',
      'iosSafari1': 'Tap Share (the square with an arrow): at the bottom of the screen on iPhone, at the top on iPad.',
      'iosSafari2': 'Scroll down and tap Add to Home Screen.',
      'iosAdd': 'Tap Add at the top.',
      'iosChrome1': 'Tap Share at the right of the address bar.',
      'iosChrome2': 'Tap Add to Home Screen (if it is not there, tap More first).',
      'iosOther': 'Most browsers on iPhone can do it from Share, then Add to Home Screen. If yours cannot, open this page in Safari.',
      'androidReady': 'Your browser can install it directly: tap Install now, then confirm.',
      'androidChrome1': 'Tap the menu (three dots) at the top right.',
      'androidChrome2': 'Tap Add to Home screen or Install app.',
      'androidChrome3': 'Tap Install (or Add) to confirm.',
      'androidOther1': 'Open the browser menu.',
      'androidOther2': 'Look for Add to Home screen, Install or Add page to, then Home screen.',
      'androidOther3': 'If it isn\'t there, open this page in Chrome.',
      'androidSafari': 'Safari is not available on Android. Use the steps for Chrome or for your browser.',
      'desktopChrome': 'In Chrome or Edge, click the install icon at the right end of the address bar, then Install.',
      'desktopSafari': 'In Safari on a Mac, choose File, then Add to Dock.',
      'desktopOther': 'Your browser may not install web apps. Chrome, Edge and Safari can, or you can bookmark this page.',
      'adminOptions': 'Admin options',
      'adminOptionsHint': 'Users, keys, areas, sensors, settings and status',
    },
    'he': {
      'appTitle': 'איכות אוויר',
      'mapTitle': 'מפת איכות אוויר',
      'listTitle': 'חיישנים',
      'tableTitle': 'טבלת נתונים',
      'graphsTitle': 'גרפים',
      'aboutTitle': 'אודות',
      'navMap': 'מפה',
      'navList': 'חיישנים',
      'navTable': 'טבלה',
      'navGraphs': 'גרפים',
      'navAbout': 'אודות',
      'refresh': 'רענון',
      'searchHint': 'חיפוש מיקום (לדוגמה: תל אביב, מודיעין)',
      'showing': 'מציג',
      'temperature': 'טמפרטורה',
      'humidity': 'לחות',
      'tenMinAverage': 'ממוצע 10 דקות',
      'chartHint': 'תרשים קווים. אותם ערכים מופיעים בלשונית הטבלה.',
      'zoomHint': 'גללו או צבטו על הגרף כדי להגדיל',
      'zoomIn': 'הגדלה',
      'zoomOut': 'הקטנה',
      'panEarlier': 'מוקדם יותר',
      'panLater': 'מאוחר יותר',
      'zoomReset': 'הצגת הטווח כולו',
      'markerHint': 'פותח פרטים',
      'differsFromNearby':
          'שונה מאוד מהחיישנים שבסביבה: {m}. לא נכלל בצבעי המפה ובערך שבמסך הבית.',
      'legendRange': 'מ-{a} עד {b}',
      'legalTitle': 'משפטי ונגישות',
      'privacyPolicy': 'מדיניות פרטיות',
      'termsOfUse': 'תנאי שימוש',
      'accessibilityStatement': 'הצהרת נגישות',
      'licensesTitle': 'רישיונות וייחוס',
      'backToApp': 'חזרה לאפליקציה',
      'lastUpdated': 'עודכן לאחרונה',
      'openSourceLicenses': 'רישיונות קוד פתוח',
      'licDataTitle': 'נתוני איכות אוויר',
      'licData': 'המדידות מגיעות מחיישנים קהילתיים ציבוריים בחוץ של PurpleAir (purpleair.com). ערכי הטמפרטורה והלחות הם אומדנים של התנאים בחוץ, המחושבים ממדידות החיישן.',
      'licMapsTitle': 'מפות',
      'licMaps': 'אריחי מפה של MapTiler (maptiler.com). נתוני מפה: (c) תורמי OpenStreetMap, ברישיון Open Database License (openstreetmap.org/copyright).',
      'licFontsTitle': 'גופנים',
      'licFonts': 'Rubik, זכויות יוצרים The Rubik Project Authors, ברישיון SIL Open Font License 1.1.',
      'licIconsTitle': 'סמלים',
      'licIcons': 'Material Icons של Google, ברישיון Apache 2.0.',
      'licCodeTitle': 'תוכנה',
      'licCode': 'נבנה עם Flutter וחבילות קוד פתוח, כל אחת ברישיון שלה. ראו את הרשימה למטה.',
      'paramTemp': 'טמפ׳',
      'paramHumidity': 'לחות',
      'catGood': 'טוב',
      'catModerate': 'בינוני',
      'catSensitive': 'לא בריא לקבוצות רגישות',
      'catUnhealthy': 'לא בריא',
      'catVeryUnhealthy': 'לא בריא מאוד',
      'catHazardous': 'מסוכן',
      'catUnknown': 'לא ידוע',
      'rsNoData': 'אין נתונים משני הערוצים',
      'rsBothFlagged': 'PurpleAir סימן את שני הערוצים כפגומים',
      'rsRemainingNearZero': 'הערוץ התקין מודד כמעט אפס',
      'rsRemainingNoParticles': 'הערוץ התקין לא סופר חלקיקים',
      'rsChannelAMissing': 'ערוץ A לא מדווח',
      'rsChannelBMissing': 'ערוץ B לא מדווח',
      'rsChannelARange': 'ערוץ A מחוץ לטווח',
      'rsChannelBRange': 'ערוץ B מחוץ לטווח',
      'rsChannelsDisagree': 'אי-התאמה בין ערוצים A ו-B ({p}%)',
      'rsLowConfidence': 'רמת ביטחון נמוכה ({c}%)',
      'rsVeryLowConfidence': 'רמת ביטחון נמוכה מאוד ({c}%)',
      'rsReadsNearZero': 'מודד כמעט אפס',
      'colorSurface': 'שכבת צבע',
      'legendLabel': 'סולם צבעים',
      'epaCorrected': 'PM2.5 (מתוקן EPA, לאבחון)',
      'area': 'אזור',
      'pickSensor': 'בחרו חיישן',
      'range6h': '6 ש׳',
      'range24h': '24 ש׳',
      'range7d': '7 י׳',
      'range30d': '30 י׳',
      'rangeCustom': 'מותאם אישית',
      'customRangeTitle': 'טווח מותאם אישית',
      'rangeFrom': 'מ',
      'rangeTo': 'עד',
      'apply': 'החל',
      'cancel': 'ביטול',
      'invalidRange': 'הסיום חייב להיות אחרי ההתחלה',
      'averaging': 'ממוצע',
      'avgAuto': 'אוטומטי',
      'avgRaw': 'כל מדידה',
      'avg5m': '5 דקות',
      'avg10m': '10 דקות',
      'avg30m': '30 דקות',
      'avg1h': 'שעה',
      'avg1d': 'יום',
      'selectAll': 'בחר הכול',
      'clearAll': 'נקה',
      'allBoxes': 'כל האזורים',
      'rows': 'שורות',
      'historyLoadFailed': 'לא ניתן לטעון היסטוריה',
      'tooltipSensorsHint': 'בחרו לפחות חיישן אחד ופרמטר אחד',
      'statusOk': 'תקין',
      'statusDegraded': 'איכות מופחתת',
      'statusStale': 'נתונים ישנים',
      'statusUnreliable': 'לא אמין',
      'statusOffline': 'לא מחובר',
      'estTemperature': 'טמפרטורה (משוערת)',
      'relHumidity': 'לחות יחסית',
      'pressure': 'לחץ',
      'location': 'מיקום',
      'noSensors': 'אין חיישנים זמינים',
      'loading': 'טוען…',
      'sensor': 'חיישן',
      'time': 'זמן',
      'status': 'סטטוס',
      'rangeHours': 'שעות',
      'rangeDay': 'יום',
      'rangeWeek': 'שבוע',
      'selectParameters': 'פרמטרים',
      'selectSensors': 'חיישנים',
      'channelA': 'ערוץ A',
      'channelB': 'ערוץ B',
      'average': 'ממוצע',
      'language': 'שפה',
      'noData': 'אין נתונים לבחירה זו',
      'current': 'נוכחי',
      'history': 'היסטוריה',
      'aboutAppName': 'ניטור איכות אוויר',
      'aboutSectionAbout': 'אודות',
      'aboutBody':
          'אפליקציה זו מציגה נתוני איכות אוויר בזמן אמת מחיישני PurpleAir. היא מציגה רמות PM2.5, ערכי מדד איכות אוויר (AQI) ומדדים סביבתיים נוספים לניטור איכות האוויר באזורכם.',
      'aboutSectionFeatures': 'תכונות',
      'featureSearchTitle': 'חיפוש מיקום',
      'featureSearchDesc': 'חיפוש לפי שם עיר או כתובת',
      'featureRealtimeTitle': 'נתונים בזמן אמת',
      'featureRealtimeDesc': 'עדכונים חיים כל 5 דקות',
      'featureColorTitle': 'קידוד צבעים לפי AQI',
      'featureColorDesc': 'הערכת איכות אוויר ויזואלית ונוחה',
      'featureSensorsTitle': 'מיקומי חיישנים',
      'featureSensorsDesc': 'תצוגת מפה של חיישנים סמוכים',
      'featureHistoryTitle': 'נתונים היסטוריים',
      'featureHistoryDesc': 'מעקב אחר מגמות איכות האוויר',
      'aboutSectionDataSource': 'מקור הנתונים',
      'dataSourceTitle': 'מופעל על ידי PurpleAir',
      'dataSourceBody':
          'נתוני איכות אוויר בזמן אמת הנאספים מרשת עולמית של חיישני PurpleAir.',
      'aboutSectionAqiScale': 'סולם מדד איכות האוויר',
      'aqiGoodDesc': 'איכות האוויר משביעת רצון',
      'aqiModerateDesc': 'איכות האוויר מקובלת',
      'aqiSensitiveDesc': 'חברי קבוצות רגישות עלולים לחוות השפעות בריאותיות',
      'aqiUnhealthyDesc': 'כולם עלולים להתחיל לחוות השפעות בריאותיות',
      'aqiVeryUnhealthyDesc': 'אזהרת בריאות למצב חירום',
      'aqiHazardousDesc': 'התרעת בריאות: כלל האוכלוסייה עלול להיפגע',
      'offlineBanner': 'אין חיבור לשרת. מוצגים הנתונים האחרונים שהתקבלו.',
      'locationNotFound': 'המיקום לא נמצא. נסו חיפוש אחר.',
      'serverUnreachable': 'אין חיבור לשרת. מנסה שוב אוטומטית…',
      'searchFailed': 'החיפוש נכשל. בדקו את החיבור ונסו שוב.',
      'accountSection': 'חשבון',
      'staffLoginTitle': 'כניסה לצוות ולחוקרים',
      'staffLoginHint': 'לצוות המעבדה ולחוקרים מוזמנים בלבד. המפה והנתונים פתוחים לכולם ללא חשבון.',
      'loginTitle': 'התחברות',
      'emailLabel': 'דוא״ל',
      'passwordLabel': 'סיסמה',
      'showPassword': 'הצגת הסיסמה',
      'hidePassword': 'הסתרת הסיסמה',
      'forgotPassword': 'שכחתם את הסיסמה?',
      'logout': 'התנתקות',
      'roleAdmin': 'מנהל/ת מערכת',
      'roleResearcher': 'חוקר/ת',
      'changePassword': 'שינוי סיסמה',
      'currentPassword': 'הסיסמה הנוכחית',
      'newPassword': 'סיסמה חדשה',
      'repeatPassword': 'הקלידו שוב את הסיסמה החדשה',
      'passwordRules': 'לפחות 10 תווים. כמה מילים לא קשורות קלות לזכירה וקשות לניחוש.',
      'passwordsDiffer': 'שתי הסיסמאות שונות.',
      'passwordChanged': 'הסיסמה שונתה. המכשירים האחרים שלכם נותקו.',
      'mustChangePassword': 'יש לבחור סיסמה חדשה לפני שממשיכים.',
      'save': 'שמירה',
      'devicesTitle': 'מכשירים מחוברים',
      'devicesHint': 'כל התחברות תקפה ל-12 שעות. נתקו מכשיר שאינכם מזהים, ואז שנו את הסיסמה.',
      'thisDevice': 'המכשיר הזה',
      'otherDevice': 'מכשיר אחר',
      'deviceTimes': 'התחברות {start} · שימוש אחרון {last}',
      'resetTitle': 'איפוס סיסמה',
      'resetIntro': 'הזינו את כתובת הדוא״ל של החשבון. אם קיים חשבון, נשלח אליה קישור לבחירת סיסמה חדשה. הקישור תקף ל-60 דקות.',
      'sendLink': 'שליחת קישור',
      'resetSent': 'אם לכתובת הזאת יש חשבון, הקישור בדרך. בדקו את תיבת הדואר ואת תיקיית הספאם.',
      'chooseNewPassword': 'בחירת סיסמה חדשה',
      'setPasswordAndLogin': 'שמירת הסיסמה והתחברות',
      'inviteTitle': 'הגדרת החשבון',
      'inviteGreeting': 'שלום {name}. בחרו סיסמה עבור {email} כדי להשלים את הגדרת החשבון.',
      'linkInvalid': 'הקישור פג או שכבר נעשה בו שימוש. בקשו מהמנהל הזמנה חדשה, או בקשו קישור איפוס חדש.',
      'errInvalidCredentials': 'כתובת הדוא״ל או הסיסמה שגויים.',
      'errAccountLocked': 'יותר מדי סיסמאות שגויות, ולכן החשבון נעול ל-30 דקות. אפשר גם לאפס את הסיסמה בדוא״ל.',
      'errTooShort': 'הסיסמה צריכה לכלול לפחות 10 תווים.',
      'errTooLong': 'הסיסמה ארוכה מדי.',
      'errSameAsEmail': 'הסיסמה לא יכולה להיות כתובת הדוא״ל.',
      'errWrongPassword': 'הסיסמה הנוכחית שגויה.',
      'errSamePassword': 'הסיסמה החדשה זהה לנוכחית.',
      'errRateLimited': 'יותר מדי ניסיונות. נסו שוב בעוד {minutes} דקות.',
      'errNetwork': 'אין חיבור לשרת. בדקו את החיבור ונסו שוב.',
      'errInvalidEmail': 'הזינו כתובת דוא״ל תקינה.',
      'errSessionExpired': 'ההתחברות הסתיימה. נא להתחבר שוב.',
      'errGeneric': 'משהו השתבש. נסו שוב.',
      'fieldRequired': 'שדה חובה',
      'navResearch': 'מחקר',
      'resTitle': 'נתוני מחקר',
      'resIntro': 'בחרו חיישנים, ימים ועמודות, עיינו בתצוגה מקדימה, ואז הורידו קובץ או סקריפט.',
      'resSensors': 'חיישנים',
      'resChooseSensors': 'בחירת חיישנים',
      'resSearchSensors': 'חיפוש לפי שם או מספר',
      'resSelectAll': 'בחירת הכול',
      'resHiddenTag': 'מוסתר מהמפה',
      'resNoReadings': 'אין עדיין מדידות',
      'resCoverage': 'נתונים מ-{first} עד {last}',
      'resAddIndex': 'מספר חיישן PurpleAir',
      'resAdd': 'הוספה',
      'resAddIndexHint': 'חיישן שאין אצלנו? הוסיפו אותו לפי המספר שלו (מקישור של map.purpleair.com). רק הסקריפט יכול להוריד אותו.',
      'resBadIndex': 'הזינו את מספר החיישן',
      'resNotOurs': 'מ-PurpleAir',
      'resDates': 'ימים',
      'resFirstDay': 'היום הראשון',
      'resLastDay': 'היום האחרון',
      'resLast7': '7 הימים האחרונים',
      'resLast30': '30 הימים האחרונים',
      'resAllData': 'כל הנתונים שיש לנו',
      'resDayRule': 'ימים שלמים לפי אזור הזמן שנבחר. היום האחרון כלול.',
      'avg6h': '6 שעות',
      'resTimeZone': 'אזור זמן',
      'resTzIsrael': 'שעון ישראל',
      'resTzUtc': 'UTC',
      'resColumns': 'עמודות',
      'resColumnsNote': 'כל קובץ כולל גם את מספר החיישן, שמו ומיקומו, את השעה ב-UTC ובשעון המקומי, כמה מדידות נכללו בממוצע, ומאיפה הגיעה כל שורה. הכותרת של הקובץ מסבירה כל עמודה.',
      'resRawOnly': 'רק עם "כל מדידה"',
      'resGroupPm': 'חומר חלקיקי',
      'resGroupPmChannels': 'חומר חלקיקי לפי ערוץ',
      'resGroupPmCf1': 'חומר חלקיקי, CF=1',
      'resGroupClimate': 'טמפרטורה, לחות ולחץ',
      'resGroupClimateChannels': 'טמפרטורה, לחות ולחץ לפי ערוץ',
      'resGroupCounts': 'ספירת חלקיקים',
      'resGroupDiagnostics': 'אבחון החיישן',
      'resAdvanced': 'אפשרויות לסקריפט',
      'resExtraFields': 'שדות PurpleAir נוספים',
      'resExtraFieldsHint': 'שמות של שדות PurpleAir שאיננו שומרים, מופרדים בפסיקים. הסקריפט מוריד אותם מ-PurpleAir.',
      'resExtraFieldsBad': 'עד 20 שמות שדות של PurpleAir: אותיות לטיניות קטנות, ספרות, "_" ו-".".',
      'resPreview': 'תצוגה מקדימה',
      'resDownloadCsv': 'הורדת CSV',
      'resDownloadJson': 'הורדת JSON',
      'resDownloadScript': 'הורדת סקריפט',
      'resFilesNote': 'קובצי CSV ו-JSON כוללים רק את הנתונים שלנו. הסקריפט מוריד את השאר מ-PurpleAir עם מפתח PurpleAir משלכם, שנשאר במחשב שלכם.',
      'resNeedsScript': 'חלק מהחיישנים אינם במאגר שלנו. הורידו את הסקריפט, או הסירו אותם.',
      'resWebOnly': 'ההורדות פועלות באתר. פתחו את האפליקציה בדפדפן כדי להוריד.',
      'resDownloadStarted': 'ההורדה התחילה. קובץ גדול עשוי לקחת כמה דקות.',
      'resNeedSensor': 'בחרו לפחות חיישן אחד.',
      'resNeedField': 'בחרו לפחות עמודה אחת.',
      'resBadDays': 'היום האחרון לא יכול להיות לפני הראשון.',
      'resPreviewRows': '{n} שורות.',
      'resPreviewTruncated': '{n} השורות הראשונות. הקובץ כולל את כולן.',
      'resTooManyExports': 'אפשר להוריד עד 20 קבצים בשעה. נסו שוב בעוד {minutes} דקות.',
      'resMustChangePassword': 'בחרו סיסמה חדשה לפני השימוש בנתוני המחקר.',
      'resNotFound': 'חלק מהחיישנים כבר אינם במאגר שלנו. טענו מחדש את הדף ובחרו שוב.',
      'resInvalid': 'השרת לא קיבל את הבחירה הזו. בדקו את הימים והעמודות.',
      'resRetry': 'לנסות שוב',
      'navAdmin': 'ניהול',
      'admTitle': 'ניהול המערכת',
      'admAllOk': 'הכול תקין',
      'admNeedsAttention': 'דורש תשומת לב',
      'admPollerNeverRan': 'איסוף הנתונים עוד לא רץ',
      'admPollerRan': 'איסוף הנתונים רץ לאחרונה ב-{time}',
      'admPollerStopped': 'איסוף הנתונים נעצר: ריצה אחרונה ב-{time}',
      'admRunningAt': 'פועל · ריצה אחרונה ב-{time}',
      'admStoppedAt': 'עצר · ריצה אחרונה ב-{time}',
      'admSummaryCounts': 'חיישנים: {sensors} · אזורים פעילים: {areas} · איסופים שנכשלו (24 שעות): {failures}',
      'admRemainingPoints': 'נקודות PurpleAir שנותרו: {points}',
      'admNoKeyInUse': 'אין מפתח PurpleAir: הנתונים לא נאספים.',
      'admStatus': 'מצב המערכת',
      'admStatusHint': 'איסוף נתונים, איסופים אחרונים, אחסון',
      'admUsers': 'משתמשים',
      'admUsersHint': 'הזמנה, תפקידים, השבתה',
      'admKeys': 'מפתחות PurpleAir',
      'admKeysHint': 'המפתח שמשמש לאיסוף הנתונים',
      'admAreas': 'אזורי איסוף',
      'admAreasHint': 'מאיפה נאספים החיישנים',
      'admSensors': 'חיישנים',
      'admSensorsHint': 'שינוי שם או הסתרה מהמפה',
      'admSettings': 'הגדרות',
      'admSettingsHint': 'תדירות איסוף, שמירת נתונים',
      'admActivity': 'יומן פעילות',
      'admActivityHint': 'מי עשה מה, ומתי',
      'admPoller': 'איסוף נתונים',
      'admFailures24h': 'איסופים שנכשלו (24 שעות)',
      'admKeyInUse': 'מפתח PurpleAir בשימוש',
      'admPointsLeft': 'נקודות PurpleAir שנותרו',
      'admReadings': 'מדידות שמורות (בערך)',
      'admDatabaseSize': 'גודל מסד הנתונים',
      'admCacheSize': 'גודל המטמון',
      'admRecentPolls': 'איסופים אחרונים',
      'admNoPolls': 'עדיין אין איסופים.',
      'admPollFailed': 'נכשל',
      'admPollResult': 'חיישנים: {sensors}, מדידות חדשות: {inserted}',
      'admKeyFromEnv': 'מהגדרות השרת',
      'admKeyNone': 'אין',
      'admActive': 'פעיל',
      'admPaused': 'מושהה',
      'admFailing': 'נכשל',
      'admNotPolledYet': 'עוד לא נאסף',
      'admLastPoll': 'איסוף אחרון ב-{time}',
      'admSensorsStored': 'חיישנים שמורים: {n}',
      'admNoAreas': 'עדיין אין אזורי איסוף.',
      'admInvite': 'הזמנה',
      'admInviteTitle': 'הזמנת משתמש',
      'admInviteAgain': 'שליחת ההזמנה שוב',
      'admInviteExplain': 'יישלח אליהם דוא״ל עם קישור לבחירת סיסמה. הקישור תקף ל-72 שעות.',
      'admInviteSent': 'ההזמנה נשלחה.',
      'admSendInvite': 'שליחת הזמנה',
      'admFullName': 'שם מלא',
      'admOrganization': 'ארגון (לא חובה)',
      'admRoleResearcher': 'חוקר/ת',
      'admRoleAdmin': 'מנהל/ת',
      'admInvited': 'הוזמן',
      'admDeactivated': 'מושבת',
      'admYou': 'את/ה',
      'admNeverLoggedIn': 'עוד לא התחבר',
      'admLastLogin': 'התחברות אחרונה ב-{time}',
      'admMakeAdmin': 'הפיכה למנהל/ת',
      'admMakeResearcher': 'הפיכה לחוקר/ת',
      'admDeactivate': 'השבתה',
      'admDeactivateTitle': 'להשבית את החשבון?',
      'admDeactivateBody': '{name} ינותק/תנותק מכל המכשירים ולא יוכל/תוכל להתחבר עד שהחשבון ישוחזר.',
      'admRestore': 'שחזור החשבון',
      'admSaved': 'נשמר.',
      'admKeyEnvExplain': 'לא נוסף כאן מפתח, ולכן משמש המפתח מהגדרות השרת (PURPLEAIR_API_KEY).',
      'admAddKey': 'הוספת מפתח',
      'admKeysExplain': 'המפתחות נבדקים מול PurpleAir לפני השמירה ונשמרים מוצפנים; רק 4 התווים האחרונים מוצגים. איסוף הנתונים משתמש במפתח שבשימוש החל מהריצה הבאה.',
      'admNoStoredKeys': 'עדיין לא נוספו מפתחות.',
      'admInUse': 'בשימוש',
      'admKeyFailed': 'הבדיקה נכשלה',
      'admKeyAddedOn': 'נוסף ב-{time}',
      'admKeyChecked': 'נבדק ב-{time}',
      'admMore': 'עוד',
      'admKeyCheck': 'בדיקה מול PurpleAir',
      'admKeyUse': 'שימוש במפתח זה',
      'admDelete': 'מחיקה',
      'admDeleted': 'נמחק.',
      'admKeyWorks': 'המפתח תקין.',
      'admKeySwitched': 'איסוף הנתונים ישתמש במפתח זה החל מהריצה הבאה.',
      'admKeyDeactivateTitle': 'להפסיק להשתמש במפתח?',
      'admKeyDeactivateBody': 'איסוף הנתונים יחזור למפתח שבהגדרות השרת, אם יש כזה; אחרת הוא ייעצר.',
      'admKeyDeleteTitle': 'למחוק את המפתח?',
      'admKeyDeleteBody': '"{label}" יוסר מהאפליקציה. הוא נשאר תקף ב-PurpleAir עד שתמחקו אותו שם.',
      'admAddKeyExplain': 'מפתח READ של PurpleAir, מתוך develop.purpleair.com.',
      'admKeyLabel': 'שם',
      'admKeyLabelHint': 'לדוגמה: מפתח המעבדה 2027',
      'admKeyValue': 'מפתח PurpleAir',
      'admKeyUseNow': 'להשתמש בו כעת',
      'admCheckAndSave': 'בדיקה ושמירה',
      'admKeyAdded': 'המפתח נשמר.',
      'admKeyAddedPoints': 'המפתח נשמר. נקודות PurpleAir שנותרו: {points}',
      'admAddArea': 'הוספת אזור',
      'admEditArea': 'עריכת אזור',
      'admAreasExplain': 'איסוף הנתונים מבקש מ-PurpleAir כל חיישן חיצוני בתוך כל אזור פעיל.',
      'admEdit': 'עריכה',
      'admPause': 'השהיה',
      'admResume': 'חידוש',
      'admAreaPaused': 'האזור הושהה.',
      'admAreaResumed': 'האזור חודש; הוא ייאסף בריצה הבאה.',
      'admAreaDeleteTitle': 'למחוק את האזור?',
      'admAreaDeleteBody': '"{name}" לא ייאסף יותר. החיישנים והמדידות שלו נשארים.',
      'admAreaName': 'שם האזור',
      'admAreaTapFirst': 'הקישו על פינה אחת של האזור במפה, ואחר כך על הפינה הנגדית.',
      'admGoToPlace': 'מעבר למקום',
      'admNoPlaces': 'לא נמצאו מקומות.',
      'admUseOutline': 'שימוש בגבולות של {name}',
      'admTypeEdges': 'הקלדת קואורדינטות במקום',
      'admHideEdges': 'הסתרת הקואורדינטות',
      'admAreaSize': 'בערך {ns} ק״מ מצפון לדרום ו-{ew} ק״מ ממזרח למערב',
      'admAreaTapSecond': 'עכשיו הקישו על הפינה הנגדית.',
      'admNorth': 'צפון (קו רוחב)',
      'admSouth': 'דרום (קו רוחב)',
      'admEast': 'מזרח (קו אורך)',
      'admWest': 'מערב (קו אורך)',
      'admAreaDraw': 'הקישו על שתי פינות נגדיות במפה.',
      'admAreaBadShape': 'הצפון צריך להיות מעל הדרום והמזרח מימין למערב.',
      'admAreaTooBig': 'אזור יכול להשתרע לכל היותר על 2 מעלות לכל כיוון. סמנו כמה אזורים קטנים יותר.',
      'admAreaNeedsName': 'תנו שם לאזור.',
      'admEstimate': 'בדיקת חיישנים ועלות',
      'admEstimateSensors': 'חיישנים חיצוניים של PurpleAir כאן: {n} ({stored} כבר במאגר שלנו).',
      'admEstimatePoints': 'האיסוף שלו ידרוש עד כ-{points} נקודות בחודש.',
      'admEstimateNote': 'הערכה עליונה: חיישנים × שדות מבוקשים × איסופים בחודש בתדירות הנוכחית.',
      'admSaveArea': 'שמירת האזור',
      'admAreaSaveNote': 'אזור שנשמר ייאסף החל מהריצה הבאה, בתוך כמה דקות.',
      'admDisplayName': 'השם במפה',
      'admDisplayNameHint': 'השאירו ריק כדי להשתמש בשם מ-PurpleAir.',
      'admHideSensor': 'הסתרה מהציבור',
      'admHideSensorHint': 'חיישנים מוסתרים אינם מופיעים במפה, ברשימות ובגרפים. חוקרים עדיין רואים אותם.',
      'admSave': 'שמירה',
      'admHidden': 'מוסתר',
      'admLastReading': 'מדידה אחרונה ב-{time}',
      'admPurpleAirName': 'ב-PurpleAir: {name}',
      'admInterval': 'תדירות האיסוף',
      'admIntervalHint': 'כל כמה זמן נאסף כל אזור. איסוף תכוף יותר צורך יותר נקודות PurpleAir.',
      'admMinutes': '{m} דק׳',
      'admDaysN': '{n} ימים',
      'admArrow': '←',
      'admShown': 'מוצג',
      'admEdgesChanged': 'גבולות חדשים',
      'admNameFromPurpleAir': 'השם מ-PurpleAir',
      'admKeyEnding': 'מפתח שמסתיים ב-{hint}',
      'admDetResearch': 'חיישנים: {sensors} · ימים: {days} · מיצוע: {bucket} · עמודות: {fields}',
      'admRetention': 'שמירת נתונים',
      'admRetentionHint': 'כמה ימים של מדידות לשמור. מדידות ישנות יותר נמחקות בכל לילה.',
      'admDays': 'ימים',
      'admRange': '{min} עד {max}',
      'admRetentionLowerNote': 'הקטנה מוחקת נתונים לצמיתות, ולכן יישלח אליכם קודם קוד אישור בדוא״ל.',
      'admCodeTitle': 'קוד אישור',
      'admCodeBody': 'שלחנו אליכם בדוא״ל קוד בן 6 ספרות כדי לשמור מדידות למשך {days} ימים. הקוד תקף {minutes} דקות.',
      'admCode': 'קוד',
      'admConfirm': 'אישור',
      'admAllActions': 'כל הפעולות',
      'admSomeone': 'מישהו (החשבון נמחק)',
      'admNoActivity': 'אין כאן עדיין כלום.',
      'admLoadMore': 'טעינת עוד',
      'admActivityNote': 'הרשומות נשמרות שנה אחת. מפתחות, קודים וסיסמאות לעולם אינם נרשמים כאן.',
      'admErrNotFound': 'הפריט כבר לא קיים. טענו מחדש את הדף.',
      'admErrNotYourself': 'לא ניתן לשנות כאן את החשבון שלכם.',
      'admErrLastAdmin': 'חייב להיות תמיד לפחות מנהל/ת אחד/ת.',
      'admErrAccountExists': 'כבר קיים חשבון פעיל עם כתובת דוא״ל זו.',
      'admErrEmailFailed': 'לא ניתן היה לשלוח את הדוא״ל. נסו שוב מאוחר יותר.',
      'admErrKeyRejected': 'PurpleAir לא קיבל את המפתח הזה.',
      'admErrKeyNotRead': 'זה לא מפתח READ. השתמשו במפתח ה-READ מתוך develop.purpleair.com.',
      'admErrKeyInUse': 'הפסיקו להשתמש במפתח לפני מחיקתו.',
      'admErrPurpleAir': 'לא ניתן היה להתחבר ל-PurpleAir. נסו שוב בעוד רגע.',
      'admErrEncryptionMissing': 'עדיין לא ניתן לשמור מפתחות: DATA_ENCRYPTION_KEYS חסר בהגדרות השרת.',
      'admErrEncryptionChanged': 'לא ניתן לפתוח את המפתח השמור: DATA_ENCRYPTION_KEYS בשרת השתנה. הוסיפו את המפתח שוב.',
      'admErrNoKey': 'הוסיפו קודם מפתח PurpleAir.',
      'admErrNameTaken': 'לאזור אחר כבר יש את השם הזה.',
      'admErrOutOfRange': 'הערך מחוץ לטווח המותר.',
      'admErrCodeInvalid': 'הקוד שגוי או שפג תוקפו. בקשו קוד חדש.',
      'admErrInvalid': 'בדקו את הערכים ונסו שוב.',
      'audit_login': 'התחברות',
      'audit_login_failed': 'התחברות שנכשלה',
      'audit_account_locked': 'החשבון ננעל',
      'audit_session_revoked': 'מכשיר נותק',
      'audit_password_changed': 'הסיסמה שונתה',
      'audit_password_reset_requested': 'התבקש איפוס סיסמה',
      'audit_password_reset': 'הסיסמה אופסה',
      'audit_user_invited': 'הזמנת משתמש',
      'audit_invitation_accepted': 'ההזמנה התקבלה',
      'audit_user_role_changed': 'התפקיד שונה',
      'audit_user_deactivated': 'החשבון הושבת',
      'audit_user_reactivated': 'החשבון שוחזר',
      'audit_purpleair_key_added': 'נוסף מפתח PurpleAir',
      'audit_purpleair_key_activated': 'מפתח PurpleAir הוכנס לשימוש',
      'audit_purpleair_key_deactivated': 'מפתח PurpleAir הוצא משימוש',
      'audit_purpleair_key_deleted': 'מפתח PurpleAir נמחק',
      'audit_area_added': 'נוסף אזור איסוף',
      'audit_area_changed': 'אזור איסוף שונה',
      'audit_area_deleted': 'אזור איסוף נמחק',
      'audit_sensor_changed': 'חיישן שונה',
      'audit_setting_changed': 'הגדרה שונתה',
      'audit_research_export': 'הורדת נתוני מחקר',
      'audit_research_script': 'בקשת סקריפט הורדה',
      'navHome': 'בית',
      'homeTitle': 'איכות האוויר לידך',
      'homeChange': 'שינוי',
      'homeEstimated': 'הערכה לפי {n} החיישנים הקרובים',
      'homeOneSensor': 'לפי החיישן הזה',
      'homeNoCurrent': 'אין כרגע חיישן פעיל בקרבת המקום. ההיסטוריה למטה היא עדיין נתונים שנמדדו.',
      'homeLoading': 'טוענים את המדידות האחרונות…',
      'homeTodaySoFar': 'היום עד עכשיו',
      'homeTodayAqi': 'היום עד עכשיו: מדד {aqi}',
      'homeTodayEmpty': 'עדיין אין מדידות היום.',
      'homeHistoryFailed': 'לא הצלחנו לטעון את ההיסטוריה. משכו למטה כדי לנסות שוב.',
      'hourCardTitle': 'השעה הזאת בימים אחרים',
      'hourCardSentence': 'בין {from} ל-{to} ב-{n} הימים האחרונים, מדד איכות האוויר הממוצע כאן היה {aqi}.',
      'hourCardDaySentence': 'ב{day} בין {from} ל-{to}, מדד איכות האוויר כאן היה {aqi}.',
      'hourCardNoDay': 'אין מדידות ב{day} בין {from} ל-{to}.',
      'hourCardNoAverage': 'אין מדידות בין {from} ל-{to} בימים האלה.',
      'hourCardLeftOut': 'ימים שהושמטו מהממוצע: {n}',
      'hourCardEmpty': 'עדיין אין כאן מספיק היסטוריה. חזרו אחרי יום של מדידות.',
      'hourCardMeasured': 'ערכים שנמדדו בלבד, ללא תחזית.',
      'hourCardTapHint': 'הקישו על יום כדי להשמיט אותו מהממוצע או להחזיר אותו.',
      'hourCardHour': 'שעה',
      'pastDays': '{n} הימים האחרונים',
      'pickDay': 'בחירת יום',
      'backToDays': 'חזרה לימים האחרונים',
      'unusualHint': '{day} נראה חריג. להשמיט אותו מהממוצע?',
      'leaveOut': 'השמטה',
      'dayLeftOut': 'הושמט מהממוצע',
      'dayNoData': 'אין מדידות',
      'nearestSensors': 'החיישנים הקרובים',
      'unitKm': 'ק״מ',
      'unitM': 'מ׳',
      'choosePlaceTitle': 'לאיזה מקום להציג את איכות האוויר?',
      'choosePlaceBody': 'בחרו את הבית, העבודה או כל מקום שחשוב לכם. נעריך את איכות האוויר שם לפי החיישנים הקרובים.',
      'useMyLocation': 'שימוש במיקום שלי',
      'searchPlace': 'חיפוש מקום',
      'pickOnMap': 'בחירה על המפה',
      'followSensor': 'מעקב אחרי חיישן אחד',
      'placePrivacyNote': 'המקום נשמר רק במכשיר הזה. הוא לעולם לא נשלח לשרת שלנו: האפליקציה מבקשת מהשרת את המדידות של החיישנים הקרובים ומחשבת את ההערכה בעצמה.',
      'skipWholeArea': 'דילוג, הצגת האזור כולו',
      'locationOnceNote': 'נקרא את המיקום שלכם פעם אחת, עכשיו, ונשמור את הנקודה הזאת במכשיר. האפליקציה לא עוקבת אחריכם: אם עברתם מקום, בחרו שוב.',
      'locationReading': 'מאתרים את המיקום…',
      'locOutside': 'עדיין אין לנו חיישנים במיקום שלכם. כרגע אנחנו מכסים את: {areas}. בחרו מקום בתוך אחד מהם.',
      'placeOutside': 'עדיין אין לנו חיישנים במקום הזה. כרגע אנחנו מכסים את: {areas}.',
      'locDenied': 'ההרשאה למיקום נדחתה. אפשר לאשר אותה בהגדרות הדפדפן, או לבחור אפשרות אחרת.',
      'locUnavailable': 'לא הצלחנו לאתר את המיקום. נסו שוב או בחרו אפשרות אחרת.',
      'locUnsupported': 'הדפדפן הזה לא יכול לשתף מיקום כאן. בחרו אפשרות אחרת.',
      'myLocationLabel': 'המיקום שלי (נשמר פעם אחת)',
      'mapPickTitle': 'בחירה על המפה',
      'mapPickHint': 'הזיזו את המפה כך שהסיכה תהיה על המקום שלכם.',
      'mapPickUse': 'שימוש במקום הזה',
      'mapPickLabel': 'מקום על המפה',
      'cityLabel': 'עיר',
      'forgetPlace': 'מחיקת המקום',
      'wholeArea': '{area}, כל האזור',
      'installBannerTitle': 'הוסיפו את האפליקציה למסך הבית',
      'installButton': 'התקנה',
      'installHide': 'הסתרה',
      'installTitle': 'הוספה למסך הבית',
      'installIntro': 'היא נפתחת במסך מלא כמו כל אפליקציה, בלי הורדה מחנות.',
      'installWhichDevice': 'באיזה מכשיר אתם משתמשים?',
      'installWhichBrowser': 'באיזה דפדפן?',
      'deviceIphone': 'אייפון או אייפד',
      'deviceAndroid': 'אנדרואיד',
      'deviceOther': 'מחשב או אחר',
      'browserOther': 'אחר',
      'installNow': 'התקנה עכשיו',
      'installDone': 'סיום',
      'installDontShow': 'לא להציג שוב',
      'iosSafari1': 'הקישו על "שיתוף" (הריבוע עם החץ): בתחתית המסך באייפון, למעלה באייפד.',
      'iosSafari2': 'גללו למטה והקישו על "הוספה למסך הבית".',
      'iosAdd': 'הקישו על "הוספה" למעלה.',
      'iosChrome1': 'הקישו על "שיתוף" בצד שורת הכתובת.',
      'iosChrome2': 'הקישו על "הוספה למסך הבית" (אם היא לא מופיעה, הקישו קודם על "עוד").',
      'iosOther': 'ברוב הדפדפנים באייפון אפשר דרך "שיתוף" ואז "הוספה למסך הבית". אם בדפדפן שלכם אין אפשרות כזאת, פתחו את הדף ב-Safari.',
      'androidReady': 'הדפדפן יכול להתקין ישירות: הקישו על "התקנה עכשיו" ואשרו.',
      'androidChrome1': 'הקישו על התפריט (שלוש הנקודות) למעלה.',
      'androidChrome2': 'הקישו על "הוספה למסך הבית" או "התקנת האפליקציה".',
      'androidChrome3': 'הקישו על "התקנה" (או "הוספה") לאישור.',
      'androidOther1': 'פתחו את תפריט הדפדפן.',
      'androidOther2': 'חפשו "הוספה למסך הבית", "התקנה" או "הוסף דף אל" ואז "מסך הבית".',
      'androidOther3': 'אם האפשרות לא קיימת, פתחו את הדף ב-Chrome.',
      'androidSafari': 'אין Safari באנדרואיד. השתמשו בשלבים של Chrome או של הדפדפן שלכם.',
      'desktopChrome': 'ב-Chrome או ב-Edge, לחצו על סמל ההתקנה בקצה שורת הכתובת ואז על "התקנה".',
      'desktopSafari': 'ב-Safari במק, בחרו "קובץ" ואז "הוספה ל-Dock".',
      'desktopOther': 'ייתכן שהדפדפן שלכם לא מתקין אפליקציות רשת. Chrome, Edge ו-Safari יכולים, ואפשר גם לשמור את הדף כסימנייה.',
      'adminOptions': 'אפשרויות ניהול',
      'adminOptionsHint': 'משתמשים, מפתחות, אזורים, חיישנים, הגדרות ומצב המערכת',
    },
  };

  String _t(String key) =>
      _values[locale.languageCode]?[key] ?? _values['en']![key] ?? key;

  /// A date or time inside a sentence, kept left to right so a Hebrew
  /// sentence can't reorder its number groups (same as ltr() in format.dart).
  static String _isolate(String text) => '\u2066$text\u2069';

  String get appTitle => _t('appTitle');
  String get mapTitle => _t('mapTitle');
  String get listTitle => _t('listTitle');
  String get tableTitle => _t('tableTitle');
  String get graphsTitle => _t('graphsTitle');
  String get aboutTitle => _t('aboutTitle');
  String get navMap => _t('navMap');
  String get navList => _t('navList');
  String get navTable => _t('navTable');
  String get navGraphs => _t('navGraphs');
  String get navAbout => _t('navAbout');
  String get refresh => _t('refresh');
  String get searchHint => _t('searchHint');
  String get showing => _t('showing');
  String get temperature => _t('temperature');
  String get humidity => _t('humidity');
  String get tenMinAverage => _t('tenMinAverage');
  String get chartHint => _t('chartHint');
  String get zoomHint => _t('zoomHint');
  String get zoomIn => _t('zoomIn');
  String get zoomOut => _t('zoomOut');
  String get panEarlier => _t('panEarlier');
  String get panLater => _t('panLater');
  String get zoomReset => _t('zoomReset');
  String get markerHint => _t('markerHint');
  String differsFromNearby(String measures) =>
      _t('differsFromNearby').replaceAll('{m}', measures);
  String legendRange(String a, String b) =>
      _t('legendRange').replaceAll('{a}', a).replaceAll('{b}', b);
  String get legalTitle => _t('legalTitle');
  String get privacyPolicy => _t('privacyPolicy');
  String get termsOfUse => _t('termsOfUse');
  String get accessibilityStatement => _t('accessibilityStatement');
  String get licensesTitle => _t('licensesTitle');
  String get backToApp => _t('backToApp');
  String get lastUpdated => _t('lastUpdated');
  String get openSourceLicenses => _t('openSourceLicenses');
  String get licDataTitle => _t('licDataTitle');
  String get licData => _t('licData');
  String get licMapsTitle => _t('licMapsTitle');
  String get licMaps => _t('licMaps');
  String get licFontsTitle => _t('licFontsTitle');
  String get licFonts => _t('licFonts');
  String get licIconsTitle => _t('licIconsTitle');
  String get licIcons => _t('licIcons');
  String get licCodeTitle => _t('licCodeTitle');
  String get licCode => _t('licCode');
  String get paramTemp => _t('paramTemp');
  String get paramHumidity => _t('paramHumidity');
  String get catGood => _t('catGood');
  String get catModerate => _t('catModerate');
  String get catSensitive => _t('catSensitive');
  String get catUnhealthy => _t('catUnhealthy');
  String get catVeryUnhealthy => _t('catVeryUnhealthy');
  String get catHazardous => _t('catHazardous');
  String get catUnknown => _t('catUnknown');
  String get rsNoData => _t('rsNoData');
  String get rsBothFlagged => _t('rsBothFlagged');
  String get rsRemainingNearZero => _t('rsRemainingNearZero');
  String get rsRemainingNoParticles => _t('rsRemainingNoParticles');
  String get rsChannelAMissing => _t('rsChannelAMissing');
  String get rsChannelBMissing => _t('rsChannelBMissing');
  String get rsChannelARange => _t('rsChannelARange');
  String get rsChannelBRange => _t('rsChannelBRange');
  String get rsReadsNearZero => _t('rsReadsNearZero');
  String get colorSurface => _t('colorSurface');
  String get legendLabel => _t('legendLabel');
  String get epaCorrected => _t('epaCorrected');
  String get area => _t('area');
  String get pickSensor => _t('pickSensor');
  String get range6h => _t('range6h');
  String get range24h => _t('range24h');
  String get range7d => _t('range7d');
  String get range30d => _t('range30d');
  String get rangeCustom => _t('rangeCustom');
  String get customRangeTitle => _t('customRangeTitle');
  String get rangeFrom => _t('rangeFrom');
  String get rangeTo => _t('rangeTo');
  String get apply => _t('apply');
  String get cancel => _t('cancel');
  String get invalidRange => _t('invalidRange');
  String get averaging => _t('averaging');
  String get avgAuto => _t('avgAuto');
  String get avgRaw => _t('avgRaw');
  String get avg5m => _t('avg5m');
  String get avg10m => _t('avg10m');
  String get avg30m => _t('avg30m');
  String get avg1h => _t('avg1h');
  String get avg1d => _t('avg1d');
  String get selectAll => _t('selectAll');
  String get clearAll => _t('clearAll');
  String get allBoxes => _t('allBoxes');
  String get rows => _t('rows');
  String get historyLoadFailed => _t('historyLoadFailed');
  String get tooltipSensorsHint => _t('tooltipSensorsHint');
  String get statusOk => _t('statusOk');
  String get statusDegraded => _t('statusDegraded');
  String get statusStale => _t('statusStale');
  String get statusUnreliable => _t('statusUnreliable');
  String get statusOffline => _t('statusOffline');
  String get estTemperature => _t('estTemperature');
  String get relHumidity => _t('relHumidity');
  String get pressure => _t('pressure');
  String get location => _t('location');
  String get noSensors => _t('noSensors');
  String get loading => _t('loading');
  String get sensor => _t('sensor');
  String get time => _t('time');
  String get status => _t('status');
  String get rangeHours => _t('rangeHours');
  String get rangeDay => _t('rangeDay');
  String get rangeWeek => _t('rangeWeek');
  String get selectParameters => _t('selectParameters');
  String get selectSensors => _t('selectSensors');
  String get channelA => _t('channelA');
  String get channelB => _t('channelB');
  String get average => _t('average');
  String get language => _t('language');
  String get noData => _t('noData');
  String get current => _t('current');
  String get history => _t('history');
  String get aboutAppName => _t('aboutAppName');
  String get aboutSectionAbout => _t('aboutSectionAbout');
  String get aboutBody => _t('aboutBody');
  String get aboutSectionFeatures => _t('aboutSectionFeatures');
  String get featureSearchTitle => _t('featureSearchTitle');
  String get featureSearchDesc => _t('featureSearchDesc');
  String get featureRealtimeTitle => _t('featureRealtimeTitle');
  String get featureRealtimeDesc => _t('featureRealtimeDesc');
  String get featureColorTitle => _t('featureColorTitle');
  String get featureColorDesc => _t('featureColorDesc');
  String get featureSensorsTitle => _t('featureSensorsTitle');
  String get featureSensorsDesc => _t('featureSensorsDesc');
  String get featureHistoryTitle => _t('featureHistoryTitle');
  String get featureHistoryDesc => _t('featureHistoryDesc');
  String get aboutSectionDataSource => _t('aboutSectionDataSource');
  String get dataSourceTitle => _t('dataSourceTitle');
  String get dataSourceBody => _t('dataSourceBody');
  String get aboutSectionAqiScale => _t('aboutSectionAqiScale');
  String get aqiGoodDesc => _t('aqiGoodDesc');
  String get aqiModerateDesc => _t('aqiModerateDesc');
  String get aqiSensitiveDesc => _t('aqiSensitiveDesc');
  String get aqiUnhealthyDesc => _t('aqiUnhealthyDesc');
  String get aqiVeryUnhealthyDesc => _t('aqiVeryUnhealthyDesc');
  String get aqiHazardousDesc => _t('aqiHazardousDesc');
  String get offlineBanner => _t('offlineBanner');
  String get locationNotFound => _t('locationNotFound');
  String get serverUnreachable => _t('serverUnreachable');
  String get searchFailed => _t('searchFailed');
  String get accountSection => _t('accountSection');
  String get staffLoginTitle => _t('staffLoginTitle');
  String get staffLoginHint => _t('staffLoginHint');
  String get loginTitle => _t('loginTitle');
  String get emailLabel => _t('emailLabel');
  String get passwordLabel => _t('passwordLabel');
  String get showPassword => _t('showPassword');
  String get hidePassword => _t('hidePassword');
  String get forgotPassword => _t('forgotPassword');
  String get logout => _t('logout');
  String get roleAdmin => _t('roleAdmin');
  String get roleResearcher => _t('roleResearcher');
  String get changePassword => _t('changePassword');
  String get currentPassword => _t('currentPassword');
  String get newPassword => _t('newPassword');
  String get repeatPassword => _t('repeatPassword');
  String get passwordRules => _t('passwordRules');
  String get passwordsDiffer => _t('passwordsDiffer');
  String get passwordChanged => _t('passwordChanged');
  String get mustChangePassword => _t('mustChangePassword');
  String get save => _t('save');
  String get devicesTitle => _t('devicesTitle');
  String get devicesHint => _t('devicesHint');
  String get thisDevice => _t('thisDevice');
  String get otherDevice => _t('otherDevice');
  String get resetTitle => _t('resetTitle');
  String get resetIntro => _t('resetIntro');
  String get sendLink => _t('sendLink');
  String get resetSent => _t('resetSent');
  String get chooseNewPassword => _t('chooseNewPassword');
  String get setPasswordAndLogin => _t('setPasswordAndLogin');
  String get inviteTitle => _t('inviteTitle');
  String get linkInvalid => _t('linkInvalid');
  String get errInvalidCredentials => _t('errInvalidCredentials');
  String get errAccountLocked => _t('errAccountLocked');
  String get errTooShort => _t('errTooShort');
  String get errTooLong => _t('errTooLong');
  String get errSameAsEmail => _t('errSameAsEmail');
  String get errWrongPassword => _t('errWrongPassword');
  String get errSamePassword => _t('errSamePassword');
  String get errNetwork => _t('errNetwork');
  String get errInvalidEmail => _t('errInvalidEmail');
  String get errSessionExpired => _t('errSessionExpired');
  String get errGeneric => _t('errGeneric');
  String get fieldRequired => _t('fieldRequired');
  String get navResearch => _t('navResearch');
  String get resTitle => _t('resTitle');
  String get resIntro => _t('resIntro');
  String get resSensors => _t('resSensors');
  String get resChooseSensors => _t('resChooseSensors');
  String get resSearchSensors => _t('resSearchSensors');
  String get resSelectAll => _t('resSelectAll');
  String get resHiddenTag => _t('resHiddenTag');
  String get resNoReadings => _t('resNoReadings');
  String get resAddIndex => _t('resAddIndex');
  String get resAdd => _t('resAdd');
  String get resAddIndexHint => _t('resAddIndexHint');
  String get resBadIndex => _t('resBadIndex');
  String get resNotOurs => _t('resNotOurs');
  String get resDates => _t('resDates');
  String get resFirstDay => _t('resFirstDay');
  String get resLastDay => _t('resLastDay');
  String get resLast7 => _t('resLast7');
  String get resLast30 => _t('resLast30');
  String get resAllData => _t('resAllData');
  String get resDayRule => _t('resDayRule');
  String get avg6h => _t('avg6h');
  String get resTimeZone => _t('resTimeZone');
  String get resTzIsrael => _t('resTzIsrael');
  String get resTzUtc => _t('resTzUtc');
  String get resColumns => _t('resColumns');
  String get resColumnsNote => _t('resColumnsNote');
  String get resRawOnly => _t('resRawOnly');
  String get resAdvanced => _t('resAdvanced');
  String get resExtraFields => _t('resExtraFields');
  String get resExtraFieldsHint => _t('resExtraFieldsHint');
  String get resExtraFieldsBad => _t('resExtraFieldsBad');
  String get resPreview => _t('resPreview');
  String get resDownloadCsv => _t('resDownloadCsv');
  String get resDownloadJson => _t('resDownloadJson');
  String get resDownloadScript => _t('resDownloadScript');
  String get resFilesNote => _t('resFilesNote');
  String get resNeedsScript => _t('resNeedsScript');
  String get resWebOnly => _t('resWebOnly');
  String get resDownloadStarted => _t('resDownloadStarted');
  String get resNeedSensor => _t('resNeedSensor');
  String get resNeedField => _t('resNeedField');
  String get resBadDays => _t('resBadDays');
  String get resMustChangePassword => _t('resMustChangePassword');
  String get resNotFound => _t('resNotFound');
  String get resInvalid => _t('resInvalid');
  String get resRetry => _t('resRetry');
  String get navAdmin => _t('navAdmin');
  String get admTitle => _t('admTitle');
  String get admAllOk => _t('admAllOk');
  String get admNeedsAttention => _t('admNeedsAttention');
  String get admPollerNeverRan => _t('admPollerNeverRan');
  String admPollerRan(String time) => _t('admPollerRan').replaceAll('{time}', _isolate(time));
  String admRunningAt(String time) => _t('admRunningAt').replaceAll('{time}', _isolate(time));
  String admStoppedAt(String time) => _t('admStoppedAt').replaceAll('{time}', _isolate(time));
  String admPollerStopped(String time) => _t('admPollerStopped').replaceAll('{time}', _isolate(time));
  String admSummaryCounts(int sensors, int areas, int failures) => _t('admSummaryCounts').replaceAll('{sensors}', '$sensors').replaceAll('{areas}', '$areas').replaceAll('{failures}', '$failures');
  String admRemainingPoints(String points) => _t('admRemainingPoints').replaceAll('{points}', points);
  String get admNoKeyInUse => _t('admNoKeyInUse');
  String get admStatus => _t('admStatus');
  String get admStatusHint => _t('admStatusHint');
  String get admUsers => _t('admUsers');
  String get admUsersHint => _t('admUsersHint');
  String get admKeys => _t('admKeys');
  String get admKeysHint => _t('admKeysHint');
  String get admAreas => _t('admAreas');
  String get admAreasHint => _t('admAreasHint');
  String get admSensors => _t('admSensors');
  String get admSensorsHint => _t('admSensorsHint');
  String get admSettings => _t('admSettings');
  String get admSettingsHint => _t('admSettingsHint');
  String get admActivity => _t('admActivity');
  String get admActivityHint => _t('admActivityHint');
  String get admPoller => _t('admPoller');
  String get admFailures24h => _t('admFailures24h');
  String get admKeyInUse => _t('admKeyInUse');
  String get admPointsLeft => _t('admPointsLeft');
  String get admReadings => _t('admReadings');
  String get admDatabaseSize => _t('admDatabaseSize');
  String get admCacheSize => _t('admCacheSize');
  String get admRecentPolls => _t('admRecentPolls');
  String get admNoPolls => _t('admNoPolls');
  String get admPollFailed => _t('admPollFailed');
  String admPollResult(int sensors, int inserted) => _t('admPollResult').replaceAll('{sensors}', '$sensors').replaceAll('{inserted}', '$inserted');
  String get admKeyFromEnv => _t('admKeyFromEnv');
  String get admKeyNone => _t('admKeyNone');
  String get admActive => _t('admActive');
  String get admPaused => _t('admPaused');
  String get admFailing => _t('admFailing');
  String get admNotPolledYet => _t('admNotPolledYet');
  String admLastPoll(String time) => _t('admLastPoll').replaceAll('{time}', _isolate(time));
  String admSensorsStored(int n) => _t('admSensorsStored').replaceAll('{n}', '$n');
  String get admNoAreas => _t('admNoAreas');
  String get admInvite => _t('admInvite');
  String get admInviteTitle => _t('admInviteTitle');
  String get admInviteAgain => _t('admInviteAgain');
  String get admInviteExplain => _t('admInviteExplain');
  String get admInviteSent => _t('admInviteSent');
  String get admSendInvite => _t('admSendInvite');
  String get admFullName => _t('admFullName');
  String get admOrganization => _t('admOrganization');
  String get admRoleResearcher => _t('admRoleResearcher');
  String get admRoleAdmin => _t('admRoleAdmin');
  String get admInvited => _t('admInvited');
  String get admDeactivated => _t('admDeactivated');
  String get admYou => _t('admYou');
  String get admNeverLoggedIn => _t('admNeverLoggedIn');
  String admLastLogin(String time) => _t('admLastLogin').replaceAll('{time}', _isolate(time));
  String get admMakeAdmin => _t('admMakeAdmin');
  String get admMakeResearcher => _t('admMakeResearcher');
  String get admDeactivate => _t('admDeactivate');
  String get admDeactivateTitle => _t('admDeactivateTitle');
  String admDeactivateBody(String name) => _t('admDeactivateBody').replaceAll('{name}', name);
  String get admRestore => _t('admRestore');
  String get admSaved => _t('admSaved');
  String get admKeyEnvExplain => _t('admKeyEnvExplain');
  String get admAddKey => _t('admAddKey');
  String get admKeysExplain => _t('admKeysExplain');
  String get admNoStoredKeys => _t('admNoStoredKeys');
  String get admInUse => _t('admInUse');
  String get admKeyFailed => _t('admKeyFailed');
  String admKeyAddedOn(String time) => _t('admKeyAddedOn').replaceAll('{time}', _isolate(time));
  String admKeyChecked(String time) => _t('admKeyChecked').replaceAll('{time}', _isolate(time));
  String get admMore => _t('admMore');
  String get admKeyCheck => _t('admKeyCheck');
  String get admKeyUse => _t('admKeyUse');
  String get admDelete => _t('admDelete');
  String get admDeleted => _t('admDeleted');
  String get admKeyWorks => _t('admKeyWorks');
  String get admKeySwitched => _t('admKeySwitched');
  String get admKeyDeactivateTitle => _t('admKeyDeactivateTitle');
  String get admKeyDeactivateBody => _t('admKeyDeactivateBody');
  String get admKeyDeleteTitle => _t('admKeyDeleteTitle');
  String admKeyDeleteBody(String label) => _t('admKeyDeleteBody').replaceAll('{label}', label);
  String get admAddKeyExplain => _t('admAddKeyExplain');
  String get admKeyLabel => _t('admKeyLabel');
  String get admKeyLabelHint => _t('admKeyLabelHint');
  String get admKeyValue => _t('admKeyValue');
  String get admKeyUseNow => _t('admKeyUseNow');
  String get admCheckAndSave => _t('admCheckAndSave');
  String get admKeyAdded => _t('admKeyAdded');
  String admKeyAddedPoints(String points) => _t('admKeyAddedPoints').replaceAll('{points}', points);
  String get admAddArea => _t('admAddArea');
  String get admEditArea => _t('admEditArea');
  String get admAreasExplain => _t('admAreasExplain');
  String get admEdit => _t('admEdit');
  String get admPause => _t('admPause');
  String get admResume => _t('admResume');
  String get admAreaPaused => _t('admAreaPaused');
  String get admAreaResumed => _t('admAreaResumed');
  String get admAreaDeleteTitle => _t('admAreaDeleteTitle');
  String admAreaDeleteBody(String name) => _t('admAreaDeleteBody').replaceAll('{name}', name);
  String get admAreaName => _t('admAreaName');
  String get admAreaTapFirst => _t('admAreaTapFirst');
  String get admAreaTapSecond => _t('admAreaTapSecond');
  String get admGoToPlace => _t('admGoToPlace');
  String get admNoPlaces => _t('admNoPlaces');
  String admUseOutline(String name) => _t('admUseOutline').replaceAll('{name}', name);
  String get admTypeEdges => _t('admTypeEdges');
  String get admHideEdges => _t('admHideEdges');
  String admAreaSize(String ns, String ew) => _t('admAreaSize').replaceAll('{ns}', ns).replaceAll('{ew}', ew);
  String get admNorth => _t('admNorth');
  String get admSouth => _t('admSouth');
  String get admEast => _t('admEast');
  String get admWest => _t('admWest');
  String get admAreaDraw => _t('admAreaDraw');
  String get admAreaBadShape => _t('admAreaBadShape');
  String get admAreaTooBig => _t('admAreaTooBig');
  String get admAreaNeedsName => _t('admAreaNeedsName');
  String get admEstimate => _t('admEstimate');
  String admEstimateSensors(int n, int stored) => _t('admEstimateSensors').replaceAll('{n}', '$n').replaceAll('{stored}', '$stored');
  String admEstimatePoints(String points) => _t('admEstimatePoints').replaceAll('{points}', points);
  String get admEstimateNote => _t('admEstimateNote');
  String get admSaveArea => _t('admSaveArea');
  String get admAreaSaveNote => _t('admAreaSaveNote');
  String get admDisplayName => _t('admDisplayName');
  String get admDisplayNameHint => _t('admDisplayNameHint');
  String get admHideSensor => _t('admHideSensor');
  String get admHideSensorHint => _t('admHideSensorHint');
  String get admSave => _t('admSave');
  String get admHidden => _t('admHidden');
  String admLastReading(String time) => _t('admLastReading').replaceAll('{time}', _isolate(time));
  String admPurpleAirName(String name) => _t('admPurpleAirName').replaceAll('{name}', name);
  String get admInterval => _t('admInterval');
  String get admIntervalHint => _t('admIntervalHint');
  String admMinutes(int m) => _t('admMinutes').replaceAll('{m}', '$m');
  String admDaysN(int n) => _t('admDaysN').replaceAll('{n}', '$n');
  String get admShown => _t('admShown');
  /// Points from the old value to the new one, in the reading direction.
  String get admArrow => _t('admArrow');
  String get admEdgesChanged => _t('admEdgesChanged');
  String get admNameFromPurpleAir => _t('admNameFromPurpleAir');
  String admKeyEnding(String hint) => _t('admKeyEnding').replaceAll('{hint}', hint);
  String admDetResearch(Object sensors, Object days, Object bucket, Object fields) => _t('admDetResearch')
      .replaceAll('{sensors}', '$sensors').replaceAll('{days}', '$days').replaceAll('{bucket}', '$bucket').replaceAll('{fields}', '$fields');
  String get admRetention => _t('admRetention');
  String get admRetentionHint => _t('admRetentionHint');
  String get admDays => _t('admDays');
  String admRange(int min, int max) => _t('admRange').replaceAll('{min}', '$min').replaceAll('{max}', '$max');
  String get admRetentionLowerNote => _t('admRetentionLowerNote');
  String get admCodeTitle => _t('admCodeTitle');
  String admCodeBody(int days, int minutes) => _t('admCodeBody').replaceAll('{days}', '$days').replaceAll('{minutes}', '$minutes');
  String get admCode => _t('admCode');
  String get admConfirm => _t('admConfirm');
  String get admAllActions => _t('admAllActions');
  String get admSomeone => _t('admSomeone');
  String get admNoActivity => _t('admNoActivity');
  String get admLoadMore => _t('admLoadMore');
  String get admActivityNote => _t('admActivityNote');
  String get admErrNotFound => _t('admErrNotFound');
  String get admErrNotYourself => _t('admErrNotYourself');
  String get admErrLastAdmin => _t('admErrLastAdmin');
  String get admErrAccountExists => _t('admErrAccountExists');
  String get admErrEmailFailed => _t('admErrEmailFailed');
  String get admErrKeyRejected => _t('admErrKeyRejected');
  String get admErrKeyNotRead => _t('admErrKeyNotRead');
  String get admErrKeyInUse => _t('admErrKeyInUse');
  String get admErrPurpleAir => _t('admErrPurpleAir');
  String get admErrEncryptionMissing => _t('admErrEncryptionMissing');
  String get admErrEncryptionChanged => _t('admErrEncryptionChanged');
  String get admErrNoKey => _t('admErrNoKey');
  String get admErrNameTaken => _t('admErrNameTaken');
  String get admErrOutOfRange => _t('admErrOutOfRange');
  String get admErrCodeInvalid => _t('admErrCodeInvalid');
  String get admErrInvalid => _t('admErrInvalid');

  /// An activity-log action from the server's name (unknown ones as sent).
  String auditAction(String action) {
    final key = 'audit_$action';
    return (_values['en']!.containsKey(key)) ? _t(key) : action;
  }
  String resCoverage(String first, String last) =>
      _t('resCoverage').replaceAll('{first}', first).replaceAll('{last}', last);
  String resPreviewRows(int n) => _t('resPreviewRows').replaceAll('{n}', '$n');
  String resPreviewTruncated(int n) => _t('resPreviewTruncated').replaceAll('{n}', '$n');
  String resTooManyExports(int minutes) =>
      _t('resTooManyExports').replaceAll('{minutes}', '$minutes');

  /// A research column group from the server's group name.
  String resGroup(String group) {
    const keys = {
      'pm': 'resGroupPm',
      'pm_channels': 'resGroupPmChannels',
      'pm_cf1': 'resGroupPmCf1',
      'climate': 'resGroupClimate',
      'climate_channels': 'resGroupClimateChannels',
      'counts': 'resGroupCounts',
      'diagnostics': 'resGroupDiagnostics',
    };
    final key = keys[group];
    return key == null ? group : _t(key);
  }
  String deviceTimes(String start, String last) =>
      _t('deviceTimes').replaceAll('{start}', start).replaceAll('{last}', last);
  String inviteGreeting(String name, String email) =>
      _t('inviteGreeting').replaceAll('{name}', name).replaceAll('{email}', email);
  String errRateLimited(int minutes) =>
      _t('errRateLimited').replaceAll('{minutes}', '$minutes');

  /// "3 sensors" in the sensor picker header.
  String sensorsSelected(int n) =>
      locale.languageCode == 'he' ? '$n נבחרו' : '$n selected';

  /// "No update for 23 min" (stale sensors).
  String noUpdateFor(int mins) {
    final text = mins >= 120
        ? (locale.languageCode == 'he' ? '${mins ~/ 60} שעות' : '${mins ~/ 60} h')
        : (locale.languageCode == 'he' ? '$mins דק׳' : '$mins min');
    return locale.languageCode == 'he' ? 'אין עדכון כבר $text' : 'No update for $text';
  }

  /// Label for a parameter: AQI, PM2.5 and PM10 are the same in both languages.
  String parameterLabel(SensorParameter p) {
    switch (p) {
      case SensorParameter.aqi:
        return 'AQI';
      case SensorParameter.pm25:
        return 'PM2.5';
      case SensorParameter.pm10:
        return 'PM10';
      case SensorParameter.temperature:
        return paramTemp;
      case SensorParameter.humidity:
        return paramHumidity;
    }
  }

  /// AQI category name from the server's English name.
  String categoryName(String english) {
    switch (english.toLowerCase()) {
      case 'good':
        return catGood;
      case 'moderate':
        return catModerate;
      case 'unhealthy for sensitive groups':
        return catSensitive;
      case 'unhealthy':
        return catUnhealthy;
      case 'very unhealthy':
        return catVeryUnhealthy;
      case 'hazardous':
        return catHazardous;
      default:
        return catUnknown;
    }
  }

  /// One health reason from the server ({code, ...params}) in this language.
  /// Unknown codes fall back to the server's English text.
  String healthReasonText(Map<String, dynamic> reason) {
    final code = reason['code'];
    String fill(String key, Map<String, Object?> params) {
      var text = _t(key);
      params.forEach((k, v) => text = text.replaceAll('{$k}', '$v'));
      return text;
    }

    switch (code) {
      case 'no_data':
        return rsNoData;
      case 'both_flagged':
        return rsBothFlagged;
      case 'remaining_near_zero':
        return rsRemainingNearZero;
      case 'remaining_no_particles':
        return rsRemainingNoParticles;
      case 'channel_a_missing':
        return rsChannelAMissing;
      case 'channel_b_missing':
        return rsChannelBMissing;
      case 'channel_a_range':
        return rsChannelARange;
      case 'channel_b_range':
        return rsChannelBRange;
      case 'channels_disagree':
        return reason['percent'] == null
            ? fill('rsChannelsDisagree', {}).replaceAll(' ({p}%)', '')
            : fill('rsChannelsDisagree', {'p': reason['percent']});
      case 'low_confidence':
        return fill('rsLowConfidence', {'c': reason['confidence']});
      case 'very_low_confidence':
        return fill('rsVeryLowConfidence', {'c': reason['confidence']});
      case 'reads_near_zero':
        return rsReadsNearZero;
      case 'text':
        return '${reason['text']}';
      default:
        return '';
    }
  }

  /// "Updated 3 min ago" for a reading/refresh time.
  String updatedAgo(DateTime time) {
    final mins = DateTime.now().difference(time).inMinutes;
    final he = locale.languageCode == 'he';
    if (mins < 1) return he ? 'עודכן כרגע' : 'Updated just now';
    if (mins < 60) return he ? 'עודכן לפני $mins דק׳' : 'Updated $mins min ago';
    final hours = mins ~/ 60;
    if (hours < 24) return he ? 'עודכן לפני $hours שע׳' : 'Updated $hours h ago';
    final days = hours ~/ 24;
    return he ? 'עודכן לפני $days ימים' : 'Updated $days d ago';
  }


  // Home tab, home place, install guide (step 5).

  /// [key]'s text with each {name} replaced.
  String _fmt(String key, Map<String, Object?> params) {
    var text = _t(key);
    params.forEach((k, v) => text = text.replaceAll('{$k}', '$v'));
    return text;
  }

  String get navHome => _t('navHome');
  String get homeTitle => _t('homeTitle');
  String get homeChange => _t('homeChange');
  String homeEstimated(Object n) => _fmt('homeEstimated', {'n': n});
  String get homeOneSensor => _t('homeOneSensor');
  String get homeNoCurrent => _t('homeNoCurrent');
  String get homeLoading => _t('homeLoading');
  String get homeTodaySoFar => _t('homeTodaySoFar');
  String homeTodayAqi(Object aqi) => _fmt('homeTodayAqi', {'aqi': aqi});
  String get homeTodayEmpty => _t('homeTodayEmpty');
  String get homeHistoryFailed => _t('homeHistoryFailed');
  String get hourCardTitle => _t('hourCardTitle');
  String hourCardSentence(Object from, Object to, Object n, Object aqi) => _fmt('hourCardSentence', {'from': from, 'to': to, 'n': n, 'aqi': aqi});
  String hourCardDaySentence(Object day, Object from, Object to, Object aqi) => _fmt('hourCardDaySentence', {'day': day, 'from': from, 'to': to, 'aqi': aqi});
  String hourCardNoDay(Object day, Object from, Object to) => _fmt('hourCardNoDay', {'day': day, 'from': from, 'to': to});
  String hourCardNoAverage(Object from, Object to) => _fmt('hourCardNoAverage', {'from': from, 'to': to});
  String hourCardLeftOut(Object n) => _fmt('hourCardLeftOut', {'n': n});
  String get hourCardEmpty => _t('hourCardEmpty');
  String get hourCardMeasured => _t('hourCardMeasured');
  String get hourCardTapHint => _t('hourCardTapHint');
  String get hourCardHour => _t('hourCardHour');
  String pastDays(Object n) => _fmt('pastDays', {'n': n});
  String get pickDay => _t('pickDay');
  String get backToDays => _t('backToDays');
  String unusualHint(Object day) => _fmt('unusualHint', {'day': day});
  String get leaveOut => _t('leaveOut');
  String get dayLeftOut => _t('dayLeftOut');
  String get dayNoData => _t('dayNoData');
  String get nearestSensors => _t('nearestSensors');
  String get unitKm => _t('unitKm');
  String get unitM => _t('unitM');
  String get choosePlaceTitle => _t('choosePlaceTitle');
  String get choosePlaceBody => _t('choosePlaceBody');
  String get useMyLocation => _t('useMyLocation');
  String get searchPlace => _t('searchPlace');
  String get pickOnMap => _t('pickOnMap');
  String get followSensor => _t('followSensor');
  String get placePrivacyNote => _t('placePrivacyNote');
  String get skipWholeArea => _t('skipWholeArea');
  String get locationOnceNote => _t('locationOnceNote');
  String get locationReading => _t('locationReading');
  String locOutside(Object areas) => _fmt('locOutside', {'areas': areas});
  String placeOutside(Object areas) => _fmt('placeOutside', {'areas': areas});
  String get locDenied => _t('locDenied');
  String get locUnavailable => _t('locUnavailable');
  String get locUnsupported => _t('locUnsupported');
  String get myLocationLabel => _t('myLocationLabel');
  String get mapPickTitle => _t('mapPickTitle');
  String get mapPickHint => _t('mapPickHint');
  String get mapPickUse => _t('mapPickUse');
  String get mapPickLabel => _t('mapPickLabel');
  String get cityLabel => _t('cityLabel');
  String get forgetPlace => _t('forgetPlace');
  String wholeArea(Object area) => _fmt('wholeArea', {'area': area});
  String get installBannerTitle => _t('installBannerTitle');
  String get installButton => _t('installButton');
  String get installHide => _t('installHide');
  String get installTitle => _t('installTitle');
  String get installIntro => _t('installIntro');
  String get installWhichDevice => _t('installWhichDevice');
  String get installWhichBrowser => _t('installWhichBrowser');
  String get deviceIphone => _t('deviceIphone');
  String get deviceAndroid => _t('deviceAndroid');
  String get deviceOther => _t('deviceOther');
  String get browserOther => _t('browserOther');
  String get installNow => _t('installNow');
  String get installDone => _t('installDone');
  String get installDontShow => _t('installDontShow');
  String get iosSafari1 => _t('iosSafari1');
  String get iosSafari2 => _t('iosSafari2');
  String get iosAdd => _t('iosAdd');
  String get iosChrome1 => _t('iosChrome1');
  String get iosChrome2 => _t('iosChrome2');
  String get iosOther => _t('iosOther');
  String get androidReady => _t('androidReady');
  String get androidChrome1 => _t('androidChrome1');
  String get androidChrome2 => _t('androidChrome2');
  String get androidChrome3 => _t('androidChrome3');
  String get androidOther1 => _t('androidOther1');
  String get androidOther2 => _t('androidOther2');
  String get androidOther3 => _t('androidOther3');
  String get androidSafari => _t('androidSafari');
  String get desktopChrome => _t('desktopChrome');
  String get desktopSafari => _t('desktopSafari');
  String get desktopOther => _t('desktopOther');
  String get adminOptions => _t('adminOptions');
  String get adminOptionsHint => _t('adminOptionsHint');

  /// All strings, for tests that check both languages are complete.
  static Map<String, Map<String, String>> get debugValues => _values;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      ['en', 'he'].contains(locale.languageCode);

  @override
  Future<AppLocalizations> load(Locale locale) async =>
      AppLocalizations(locale);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

