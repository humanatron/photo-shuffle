require 'xcodeproj'
root = ARGV[0]
Dir.chdir(root)
path = 'PhotoShuffle.xcodeproj'
FileUtils.rm_rf(path)
project = Xcodeproj::Project.new(path)

# Project-wide settings: change BUNDLE_ID_PREFIX once and everything follows.
project.build_configurations.each do |c|
  c.build_settings['BUNDLE_ID_PREFIX'] = 'com.example'
  # Must match the App Group registered at developer.apple.com exactly (it was saved with a capital C).
  c.build_settings['APP_GROUP_ID'] = 'group.Com.humanatron.photoshuffle'
  c.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
  c.build_settings['SWIFT_VERSION'] = '5.0'
  c.build_settings['CLANG_ENABLE_MODULES'] = 'YES'
end

app = project.new_target(:application, 'PhotoShuffle', :ios, '17.0')
widget = project.new_target(:app_extension, 'PhotoShuffleWidget', :ios, '17.0')

shared_group = project.main_group.new_group('Shared', 'Shared')
app_group = project.main_group.new_group('App', 'App')
views_group = app_group.new_group('Views', 'Views')
widget_group = project.main_group.new_group('Widget', 'Widget')

Dir['Shared/*.swift'].sort.each do |f|
  ref = shared_group.new_file(File.basename(f))
  app.add_file_references([ref])
  widget.add_file_references([ref])
end
Dir['App/*.swift'].sort.each { |f| app.add_file_references([app_group.new_file(File.basename(f))]) }
Dir['App/Views/*.swift'].sort.each { |f| app.add_file_references([views_group.new_file(File.basename(f))]) }
assets = app_group.new_file('Assets.xcassets')
app.add_resources([assets, app_group.new_file('PrivacyInfo.xcprivacy')])
app_group.new_file('Info.plist')
app_group.new_file('PhotoShuffle.entitlements')
Dir['Widget/*.swift'].sort.each { |f| widget.add_file_references([widget_group.new_file(File.basename(f))]) }
widget_group.new_file('Info.plist')
widget.add_resources([widget_group.new_file('PrivacyInfo.xcprivacy')])
widget_group.new_file('PhotoShuffleWidget.entitlements')

common = {
  'CODE_SIGN_STYLE' => 'Automatic',
  'DEVELOPMENT_TEAM' => '',
  'TARGETED_DEVICE_FAMILY' => '1,2',
  'IPHONEOS_DEPLOYMENT_TARGET' => '17.0',
  'SWIFT_VERSION' => '5.0',
  'MARKETING_VERSION' => '1.0',
  'CURRENT_PROJECT_VERSION' => '1',
  'GENERATE_INFOPLIST_FILE' => 'YES',
  'INFOPLIST_KEY_NSPhotoLibraryUsageDescription' => 'Photo Shuffle shows your photos in its widget and lets you favourite them, add them to albums, and mark them for deletion.',
  'SWIFT_EMIT_LOC_STRINGS' => 'YES',
}

app.build_configurations.each do |c|
  s = c.build_settings
  s.merge!(common)
  s['PRODUCT_NAME'] = '$(TARGET_NAME)'
  s['PRODUCT_BUNDLE_IDENTIFIER'] = '$(BUNDLE_ID_PREFIX).photoshuffle'
  s['INFOPLIST_FILE'] = 'App/Info.plist'
  s['CODE_SIGN_ENTITLEMENTS'] = 'App/PhotoShuffle.entitlements'
  s['INFOPLIST_KEY_CFBundleDisplayName'] = 'Photo Shuffle'
  s['INFOPLIST_KEY_UIApplicationSceneManifest_Generation'] = 'YES'
  s['INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents'] = 'YES'
  s['INFOPLIST_KEY_UILaunchScreen_Generation'] = 'YES'
  s['INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone'] = 'UIInterfaceOrientationPortrait'
  s['INFOPLIST_KEY_UISupportedInterfaceOrientations_iPad'] = 'UIInterfaceOrientationPortrait UIInterfaceOrientationPortraitUpsideDown UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight'
  s['INFOPLIST_KEY_ITSAppUsesNonExemptEncryption'] = 'NO'
  s['ASSETCATALOG_COMPILER_APPICON_NAME'] = 'AppIcon'
  s['ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME'] = 'AccentColor'
  s['ENABLE_PREVIEWS'] = 'YES'
  # Empty locally (automatic signing); CI fills these in for manual App Store signing.
  s['PROVISIONING_PROFILE_SPECIFIER'] = '$(APP_PROFILE_NAME)' if c.name == 'Release'
  s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks']
end

widget.build_configurations.each do |c|
  s = c.build_settings
  s.merge!(common)
  s['PRODUCT_NAME'] = '$(TARGET_NAME)'
  s['PRODUCT_BUNDLE_IDENTIFIER'] = '$(BUNDLE_ID_PREFIX).photoshuffle.widgetext'
  s['INFOPLIST_FILE'] = 'Widget/Info.plist'
  s['CODE_SIGN_ENTITLEMENTS'] = 'Widget/PhotoShuffleWidget.entitlements'
  s['INFOPLIST_KEY_CFBundleDisplayName'] = 'Photo Shuffle Widget'
  s['SKIP_INSTALL'] = 'YES'
  s['PROVISIONING_PROFILE_SPECIFIER'] = '$(WIDGET_PROFILE_NAME)' if c.name == 'Release'
  s['APPLICATION_EXTENSION_API_ONLY'] = 'YES'
  s['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks']
end

# Embed the widget in the app.
app.add_dependency(widget)
embed = app.new_copy_files_build_phase('Embed Foundation Extensions')
embed.symbol_dst_subfolder_spec = :plug_ins
bf = embed.add_file_reference(widget.product_reference, true)
bf.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }

# Drop the default Foundation.framework links the gem adds; Swift autolinks what it imports.
[app, widget].each do |t|
  t.frameworks_build_phase.files.dup.each { |f| t.frameworks_build_phase.remove_build_file(f) }
end

project.root_object.attributes['TargetAttributes'] = {
  app.uuid => { 'CreatedOnToolsVersion' => '16.0' },
  widget.uuid => { 'CreatedOnToolsVersion' => '16.0' },
}

project.save

# A shared scheme so the app shows up ready to run.
scheme = Xcodeproj::XCScheme.new
scheme.add_build_target(app)
scheme.add_build_target(widget, false)
scheme.set_launch_target(app)
scheme.save_as(path, 'PhotoShuffle', true)
puts "ok"
