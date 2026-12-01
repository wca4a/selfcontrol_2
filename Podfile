source 'https://cdn.cocoapods.org/'

minVersion = '12.0'

platform :osx, minVersion

# cocoapods-prune-localizations doesn't appear to auto-detect pods properly, so using a manual list
supported_locales = ['Base', 'da', 'de', 'en', 'es', 'fr', 'it', 'ja', 'ko', 'nl', 'pt-BR', 'sv', 'tr', 'zh-Hans']
plugin 'cocoapods-prune-localizations', { :localizations => supported_locales } if ENV['SC_PRUNE_LOCALIZATIONS'] == '1'

target "SelfControl" do
    use_frameworks! :linkage => :static
    pod 'MASPreferences', '~> 1.1.4'
    pod 'FormatterKit/TimeIntervalFormatter', '~> 1.8.0'
    pod 'LetsMove', '~> 1.24'
    
    # Add test target
    target 'SelfControlTests' do
        inherit! :complete
    end
end

target "SelfControl Killer" do
    use_frameworks! :linkage => :static
end

# The command-line tools do not need external dependencies.
target "SCKillerHelper" do
end

post_integrate do |installer|
    # CocoaPods 1.16 generates an iOS-style resource path for this old macOS pod.
    Dir.glob('Pods/Target Support Files/Pods-*/**/*.{sh,xcfilelist}').each do |path|
        contents = File.read(path)
        fixed = contents.gsub('MASPreferences.framework/en.lproj/', 'MASPreferences.framework/Resources/en.lproj/')
        File.write(path, fixed) if fixed != contents
    end
end
target "selfcontrol-cli" do
end
target "org.eyebeam.selfcontrold" do
end

post_install do |pi|
   pi.pods_project.targets.each do |t|
       t.build_configurations.each do |bc|
           if Gem::Version.new(bc.build_settings['MACOSX_DEPLOYMENT_TARGET']) < Gem::Version.new(minVersion)
#            if bc.build_settings['MACOSX_DEPLOYMENT_TARGET'] == '8.0'
               bc.build_settings['MACOSX_DEPLOYMENT_TARGET'] = minVersion
           end
       end
   end
end
