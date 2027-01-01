#!/usr/bin/env ruby
# frozen_string_literal: true

# Inspect or update the Voxglass App Store listing through the App Store
# Connect API. Intended to run from the App Store Listing workflow, which
# supplies the API key through secrets.
#
# Usage:
#   scripts/app_store_listing.rb inspect
#   scripts/app_store_listing.rb apply --screenshots DIR [--locale en-US]
#
# Apply replaces the iPhone and iPad screenshot sets with the dark-first
# ordering and adds the light-mode note to the description.

require "base64"
require "digest"
require "fileutils"
require "json"
require "net/http"
require "openssl"
require "optparse"
require "tmpdir"
require "uri"

API = "https://api.appstoreconnect.apple.com/v1"
BUNDLE_ID = ENV.fetch("APP_BUNDLE_ID", "guru.parso.voxglass")

SCREENSHOT_FILES = {
  "APP_IPHONE_67" => %w[
    iphone-dark-listen.png
    iphone-dark-now-playing.png
    iphone-dark-my-books.png
    iphone-dark-find.png
    iphone-dark-settings.png
    iphone-listen.png
    iphone-now-playing.png
    iphone-my-books.png
    iphone-find.png
    iphone-settings.png
  ],
  "APP_IPAD_PRO_3GEN_129" => %w[
    ipad-dark-listen.png
    ipad-dark-now-playing.png
    ipad-dark-my-books.png
    ipad-dark-find.png
    ipad-dark-settings.png
    ipad-listen.png
    ipad-now-playing.png
    ipad-my-books.png
    ipad-find.png
    ipad-settings.png
  ],
  # watchOS has no light appearance; the light captures are duplicates.
  "APP_WATCH_SERIES_10" => %w[
    watch-dark-home.png
    watch-dark-player.png
  ]
}.freeze

LOCALIZED_SCREENSHOT_FILES = {
  "APP_IPHONE_67" => %w[
    iphone-dark-now-playing.png
    iphone-dark-my-books.png
    iphone-dark-find.png
    iphone-dark-settings.png
    iphone-now-playing.png
    iphone-my-books.png
    iphone-find.png
    iphone-settings.png
  ],
  "APP_IPAD_PRO_3GEN_129" => %w[
    ipad-dark-now-playing.png
    ipad-dark-my-books.png
    ipad-dark-find.png
    ipad-dark-settings.png
    ipad-now-playing.png
    ipad-my-books.png
    ipad-find.png
    ipad-settings.png
  ],
  # watchOS has no light appearance; the light captures are duplicates.
  "APP_WATCH_SERIES_10" => %w[
    watch-dark-home.png
    watch-dark-player.png
  ]
}.freeze

LIGHT_MODE_SENTENCE = "Dark mode first, with full light mode support."

class Api
  def initialize
    key = OpenSSL::PKey.read(File.read(ENV.fetch("ASC_KEY_PATH")))
    header = encode({ alg: "ES256", kid: ENV.fetch("ASC_KEY_ID"), typ: "JWT" })
    payload = encode({
      iss: ENV.fetch("ASC_ISSUER_ID"),
      aud: "appstoreconnect-v1",
      exp: Time.now.to_i + 900
    })
    der = key.sign("SHA256", "#{header}.#{payload}")
    values = OpenSSL::ASN1.decode(der).value.map(&:value)
    raw = values.map { |n| [n.to_s(16).rjust(64, "0")].pack("H*") }.join
    @token = "#{header}.#{payload}.#{encode(raw)}"
  end

  def get(path, params = {})
    uri = URI("#{API}#{path}")
    uri.query = URI.encode_www_form(params) unless params.empty?
    request(Net::HTTP::Get.new(uri))
  end

  def post(path, body)
    uri = URI("#{API}#{path}")
    req = Net::HTTP::Post.new(uri)
    req.body = JSON.generate(body)
    request(req)
  end

  def patch(path, body)
    uri = URI("#{API}#{path}")
    req = Net::HTTP::Patch.new(uri)
    req.body = JSON.generate(body)
    request(req)
  end

  def delete(path)
    uri = URI("#{API}#{path}")
    request(Net::HTTP::Delete.new(uri))
  end

  private

  def encode(value)
    Base64.urlsafe_encode64(value.is_a?(String) ? value : JSON.generate(value), padding: false)
  end

  def request(req)
    req["Authorization"] = "Bearer #{@token}"
    req["Content-Type"] = "application/json"
    uri = req.uri
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: true) { |http| http.request(req) }
    body = response.body.to_s.empty? ? {} : JSON.parse(response.body)
    return body if response.is_a?(Net::HTTPSuccess)

    warn "App Store Connect API #{req.method} #{uri.path} failed: #{response.code} #{response.body}"
    exit 1
  end
end

def app_record(api)
  response = api.get("/apps", { "filter[bundleId]" => BUNDLE_ID, "limit" => 1 })
  app = response.fetch("data", []).first
  abort "No App Store Connect app found for #{BUNDLE_ID}" unless app
  app
end

def versions(api, app)
  api.get("/apps/#{app.fetch('id')}/appStoreVersions", {
    "filter[platform]" => "IOS",
    "limit" => 50
  }).fetch("data", []).sort_by { |item| item.dig("attributes", "createdDate").to_s }.reverse
end

def localization(api, version, locale)
  response = api.get("/appStoreVersions/#{version.fetch('id')}/appStoreVersionLocalizations", {
    "limit" => 50
  })
  response.fetch("data", []).find { |item| item.dig("attributes", "locale") == locale }
end

def screenshot_sets(api, localization)
  api.get("/appStoreVersionLocalizations/#{localization.fetch('id')}/appScreenshotSets", {
    "limit" => 50,
    "include" => "appScreenshots"
  })
end

def inspect_listing(api)
  app = app_record(api)
  puts "App: #{app.dig('attributes', 'name')} (#{app.fetch('id')}) bundle=#{BUNDLE_ID}"
  builds = api.get("/builds", {
    "filter[app]" => app.fetch("id"),
    "limit" => 20,
    "sort" => "-uploadedDate"
  })
  puts "  TestFlight builds:"
  builds.fetch("data", []).each do |build|
    attrs = build.fetch("attributes")
    puts "    #{attrs['version']} (#{attrs['buildNumber']}) id=#{build['id']} state=#{attrs['processingState']} uploaded=#{attrs['uploadedDate']} expires=#{attrs['expirationDate']}"
  end
  purchases = api.get("/apps/#{app.fetch('id')}/inAppPurchases", { "limit" => 50 })
  puts "  In-app purchases:"
  purchases.fetch("data", []).each do |purchase|
    attrs = purchase.fetch("attributes")
    puts "    #{attrs['name']} (#{attrs['productId']}) type=#{attrs['inAppPurchaseType']} state=#{attrs['state']}"
  end
  versions(api, app).each do |version|
    attrs = version.fetch("attributes")
    puts "  version #{attrs['versionString']} state=#{attrs['appStoreState']} id=#{version['id']} created=#{attrs['createdDate']}"
    attached = api.get("/appStoreVersions/#{version.fetch('id')}/build")
    attached_build = attached.fetch("data", nil)
    if attached_build
      build_id = attached_build.fetch("id")
      build = builds.fetch("data", []).find { |item| item.fetch("id") == build_id }
      build_attrs = build&.fetch("attributes", {}) || {}
      puts "    build=#{build_attrs['version'] || '?'} (#{build_attrs['buildNumber'] || build_id}) id=#{build_id}"
    else
      puts "    build=none"
    end
    review_detail = api.get("/appStoreVersions/#{version.fetch('id')}/appStoreReviewDetail")
    detail = review_detail.fetch("data", nil)
    if detail
      attrs = detail.fetch("attributes", {})
      puts "    review-detail contact=#{attrs['contactEmail']} demo=#{attrs['demoAccountRequired']} notes=#{attrs['notes'].to_s.length}"
    else
      puts "    review-detail=none"
    end
    localizations = api.get("/appStoreVersions/#{version.fetch('id')}/appStoreVersionLocalizations", { "limit" => 50 })
    localizations.fetch("data", []).each do |localization|
      locale = localization.dig("attributes", "locale")
      description = localization.dig("attributes", "description").to_s
      totals_line = description.lines.find { |line| line.match?(/173[.,\s\u00a0]?201/) }.to_s.strip
      puts "    #{locale}: light-mode-note=#{description.include?('light mode support')} desc=#{description.length} totals=#{totals_line[0, 90].inspect}"
      sets = screenshot_sets(api, localization)
      included = sets.fetch("included", []).to_h { |item| [item.fetch("id"), item.dig("attributes", "fileName")] }
      sets.fetch("data", []).each do |set|
        screenshots = set.dig("relationships", "appScreenshots", "data") || []
        names = screenshots.map { |screenshot| included[screenshot.fetch("id")] || screenshot.fetch("id") }
        puts "      #{set.dig('attributes', 'screenshotDisplayType')} (#{names.length}): #{names.join(' | ')}"
      end
    end
  end
end

EDITABLE_STATES = %w[
  PREPARE_FOR_SUBMISSION
  INVALID_BINARY
  REJECTED
  METADATA_REJECTED
  DEVELOPER_REJECTED
].freeze

def editable_version(api, app, requested_version)
  candidates = versions(api, app).select do |version|
    EDITABLE_STATES.include?(version.dig("attributes", "appStoreState"))
  end
  candidates = candidates.select { |v| v.dig("attributes", "versionString") == requested_version } if requested_version
  candidates.first
end

def create_version(api, app, version_string)
  source = versions(api, app).find { |version| version.dig("attributes", "appStoreState") == "READY_FOR_SALE" }
  attributes = {
    platform: "IOS",
    versionString: version_string,
    releaseType: source&.dig("attributes", "releaseType") || "MANUAL"
  }
  copyright = source&.dig("attributes", "copyright")
  attributes[:copyright] = copyright if copyright
  version = api.post("/appStoreVersions", {
    data: {
      type: "appStoreVersions",
      attributes: attributes,
      relationships: {
        app: { data: { type: "apps", id: app.fetch("id") } }
      }
    }
  }).fetch("data")
  puts "Created App Store version #{version_string} (#{version['id']})"
  sleep 3
  version
end

def ensure_localization(api, version, source_version, locale)
  existing = localization(api, version, locale)
  return existing if existing

  source = source_version ? localization(api, source_version, locale) : nil
  attributes = (source&.dig("attributes") || {}).slice(
    "description", "keywords", "promotionalText", "supportUrl", "marketingUrl", "whatsNew"
  )
  attributes[:locale] = locale
  api.post("/appStoreVersionLocalizations", {
    data: {
      type: "appStoreVersionLocalizations",
      attributes: attributes,
      relationships: {
        appStoreVersion: { data: { type: "appStoreVersions", id: version.fetch("id") } }
      }
    }
  }).fetch("data")
end

def ensure_app_info_localization(api, app, locale, metadata)
  infos = api.get("/apps/#{app.fetch('id')}/appInfos", { "limit" => 50 }).fetch("data", [])
  abort "No App Info record found for #{BUNDLE_ID}" if infos.empty?
  info = infos.find { |item| item.dig("attributes", "state") == "PREPARE_FOR_SUBMISSION" } || infos.first
  localizations = api.get("/appInfos/#{info.fetch('id')}/appInfoLocalizations", {
    "limit" => 50
  }).fetch("data", [])
  existing = localizations.find { |item| item.dig("attributes", "locale") == locale }
  if existing
    current = existing["attributes"] || {}
    attributes = {}
    attributes[:name] = metadata["name"] if metadata["name"] && metadata["name"] != current["name"]
    attributes[:subtitle] = metadata["subtitle"] if metadata["subtitle"] && metadata["subtitle"] != current["subtitle"]
    attributes[:privacyPolicyUrl] = metadata["privacyPolicyUrl"] if metadata["privacyPolicyUrl"] && metadata["privacyPolicyUrl"] != current["privacyPolicyUrl"]
    unless attributes.empty?
      api.patch("/appInfoLocalizations/#{existing.fetch('id')}", {
        data: {
          type: "appInfoLocalizations",
          id: existing.fetch("id"),
          attributes: attributes
        }
      })
    end
    return existing
  end

  attributes = {
    locale: locale,
    name: metadata["name"] || "Voxglass"
  }
  attributes[:subtitle] = metadata["subtitle"] if metadata["subtitle"]
  attributes[:privacyPolicyUrl] = metadata["privacyPolicyUrl"] if metadata["privacyPolicyUrl"]
  api.post("/appInfoLocalizations", {
    data: {
      type: "appInfoLocalizations",
      attributes: attributes,
      relationships: {
        appInfo: { data: { type: "appInfos", id: info.fetch("id") } }
      }
    }
  }).fetch("data")
end

def ensure_set(api, localization, display_type)
  response = api.get("/appStoreVersionLocalizations/#{localization.fetch('id')}/appScreenshotSets", {
    "filter[screenshotDisplayType]" => display_type,
    "limit" => 50
  })
  set = response.fetch("data", []).first
  return set if set

  api.post("/appScreenshotSets", {
    data: {
      type: "appScreenshotSets",
      attributes: { screenshotDisplayType: display_type },
      relationships: {
        appStoreVersionLocalization: {
          data: { type: "appStoreVersionLocalizations", id: localization.fetch("id") }
        }
      }
    }
  }).fetch("data")
end

def delete_set_screenshots(api, set_id)
  response = api.get("/appScreenshotSets/#{set_id}/appScreenshots", { "limit" => 50 })
  response.fetch("data", []).each do |screenshot|
    api.delete("/appScreenshots/#{screenshot.fetch('id')}")
  end
end

def local_screenshot_path(screenshots_dir, locale, name)
  # English App Store screenshots are stored flat, while localized capture
  # artifacts use one subdirectory per app language.
  if locale == "en-US"
    flat = File.join(screenshots_dir, name)
    return flat if File.file?(flat)
  end

  wanted = [locale, locale.split("-").first].map(&:downcase)
  locale_dirs = Dir.children(screenshots_dir)
                   .select { |entry| File.directory?(File.join(screenshots_dir, entry)) }
                   .select { |entry| wanted.include?(entry.downcase) }
                   .sort_by { |entry| entry.casecmp?(locale) ? 0 : 1 }
  candidates = locale_dirs.map { |entry| File.join(screenshots_dir, entry, name) }
  candidates << File.join(screenshots_dir, name)
  candidates.find { |path| File.file?(path) }
end

def download_url(url, limit = 5)
  abort "Too many redirects downloading #{url}" if limit <= 0

  response = Net::HTTP.get_response(URI(url))
  case response
  when Net::HTTPSuccess
    response.body
  when Net::HTTPRedirection
    download_url(URI.join(url, response.fetch("location")).to_s, limit - 1)
  else
    abort "Download failed: #{response.code} #{url}"
  end
end

def download_existing_screenshot(screenshot, directory)
  attributes = screenshot.fetch("attributes", {})
  asset = attributes["imageAsset"]
  abort "Screenshot #{screenshot.fetch('id')} has no image asset" unless asset

  url = asset.fetch("templateUrl")
             .gsub("{w}", asset.fetch("width").to_s)
             .gsub("{h}", asset.fetch("height").to_s)
             .gsub("{f}", "png")
  name = attributes["fileName"].to_s
  name = "#{screenshot.fetch('id')}.png" if name.empty?
  path = File.join(directory, name)
  File.binwrite(path, download_url(url))
  path
end

# Replace one display type while preserving the current screenshot order and
# carrying forward any screenshots that were not regenerated. This lets the
# iPad layout refresh upload without touching the iPhone or Watch sets.
def apply_display_type(api, localization, display_type, screenshots_dir, locale)
  set = ensure_set(api, localization, display_type)
  response = api.get("/appScreenshotSets/#{set.fetch('id')}/appScreenshots", { "limit" => 50 })
  existing = response.fetch("data", [])

  Dir.mktmpdir("voxglass-asc-") do |tmp|
    entries =
      if existing.empty?
        # A locale can have metadata but no screenshot set yet. Build it from
        # the longest complete local set for this display type.
        names = [SCREENSHOT_FILES, LOCALIZED_SCREENSHOT_FILES]
                .map { |list| list.fetch(display_type, []) }
                .sort_by { |list| -list.length }
                .find do |list|
                  !list.empty? && list.all? { |name| local_screenshot_path(screenshots_dir, locale, name) }
                end
        abort "No existing #{display_type} screenshots and no complete local set for #{locale}" unless names
        puts "Creating #{display_type} screenshots for #{locale} from local captures"
        names.map { |name| local_screenshot_path(screenshots_dir, locale, name) }
      else
        existing.map do |screenshot|
          attributes = screenshot.fetch("attributes", {})
          name = attributes["fileName"].to_s
          name = "#{screenshot.fetch('id')}.png" if name.empty?
          local = local_screenshot_path(screenshots_dir, locale, name)
          path = local || download_existing_screenshot(screenshot, tmp)
          puts "#{local ? 'Replacing' : 'Keeping'} #{display_type} #{name}"
          path
        end
      end

    delete_set_screenshots(api, set.fetch("id"))
    entries.each { |path| upload_screenshot(api, set.fetch("id"), path) }
  end
  puts "#{display_type} screenshots updated for #{locale}"
end

def upload_screenshot(api, set_id, path)
  bytes = File.binread(path)
  reservation = api.post("/appScreenshots", {
    data: {
      type: "appScreenshots",
      attributes: {
        fileName: File.basename(path),
        fileSize: bytes.bytesize
      },
      relationships: {
        appScreenshotSet: {
          data: { type: "appScreenshotSets", id: set_id }
        }
      }
    }
  }).fetch("data")
  screenshot_id = reservation.fetch("id")
  operations = reservation.dig("attributes", "uploadOperations") || []

  operations.each do |operation|
    offset = operation.fetch("offset")
    length = operation.fetch("length")
    uri = URI(operation.fetch("url"))
    req = Net::HTTPGenericRequest.new(operation.fetch("method"), true, true, uri.request_uri)
    operation.fetch("requestHeaders", []).each { |header| req[header.fetch("name")] = header.fetch("value") }
    req.body = bytes.byteslice(offset, length)
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https") { |http| http.request(req) }
    unless response.is_a?(Net::HTTPSuccess)
      abort "Upload of #{File.basename(path)} failed: #{response.code} #{response.body}"
    end
  end

  api.patch("/appScreenshots/#{screenshot_id}", {
    data: {
      type: "appScreenshots",
      id: screenshot_id,
      attributes: {
        uploaded: true,
        sourceFileChecksum: Digest::MD5.hexdigest(bytes)
      }
    }
  })

  deadline = Time.now + 120
  loop do
    state = api.get("/appScreenshots/#{screenshot_id}").dig("data", "attributes", "assetDeliveryState", "state")
    return if state == "COMPLETE"
    abort "Screenshot #{File.basename(path)} processing failed: #{state}" if %w[FAILED INVALID].include?(state)
    abort "Timed out waiting for #{File.basename(path)} to finish processing" if Time.now > deadline
    sleep 2
  end
end

def apply_listing(
  api,
  screenshots_dir,
  locale,
  requested_version,
  create_version_string,
  metadata,
  localized,
  metadata_only,
  display_type,
  screenshots_only
)
  file_list = localized ? LOCALIZED_SCREENSHOT_FILES : SCREENSHOT_FILES
  unless metadata_only || display_type
    required = file_list.values.flatten
    missing = required.reject { |name| File.file?(File.join(screenshots_dir, name)) }
    abort "Missing screenshots: #{missing.join(', ')}" unless missing.empty?
  end

  app = app_record(api)
  source_version = versions(api, app).find { |version| version.dig("attributes", "appStoreState") == "READY_FOR_SALE" }
  version = editable_version(api, app, requested_version)
  if version.nil?
    abort "No editable App Store version found for #{BUNDLE_ID}; pass --create-version VERSION" unless create_version_string
    version = create_version(api, app, create_version_string)
  end
  puts "Updating version #{version.dig('attributes', 'versionString')} (#{version['id']})"
  # App Information owns the localized app name. Create it before adding the
  # version localization: otherwise App Store Connect auto-creates the
  # version localization with the primary name and rejects the request with a
  # duplicate-name conflict (seen for en-GB "Voxglass").
  if metadata && (metadata["name"] || metadata["subtitle"] || metadata["privacyPolicyUrl"])
    ensure_app_info_localization(api, app, locale, metadata)
    puts "Updated #{locale} App Information"
  end
  localization = ensure_localization(api, version, source_version, locale)
  abort "No #{locale} localization found" unless localization

  if screenshots_only
    puts "Skipping metadata update"
  elsif metadata
    attributes = metadata.slice(
      "description", "keywords", "promotionalText", "supportUrl", "marketingUrl", "whatsNew"
    ).compact
    unless attributes.empty?
      api.patch("/appStoreVersionLocalizations/#{localization.fetch('id')}", {
        data: {
          type: "appStoreVersionLocalizations",
          id: localization.fetch("id"),
          attributes: attributes
        }
      })
      puts "Updated #{locale} version metadata"
    end
  else
    description = localization.dig("attributes", "description").to_s
    unless description.include?("light mode support")
      insertion = "No ads, no account, no tracking."
      description = if description.include?(insertion)
                      description.sub(insertion, "#{LIGHT_MODE_SENTENCE} #{insertion}")
                    else
                      "#{LIGHT_MODE_SENTENCE}\n\n#{description}"
                    end
      api.patch("/appStoreVersionLocalizations/#{localization.fetch('id')}", {
        data: {
          type: "appStoreVersionLocalizations",
          id: localization.fetch("id"),
          attributes: { description: description }
        }
      })
      puts "Updated #{locale} description with light-mode note"
    end
  end

  unless metadata_only
    if display_type
      display_type.split(",").each do |type|
        apply_display_type(api, localization, type, screenshots_dir, locale)
      end
    else
      file_list.each do |type, files|
        set = ensure_set(api, localization, type)
        delete_set_screenshots(api, set.fetch("id"))
        files.each do |name|
          puts "Uploading #{type} #{name}"
          upload_screenshot(api, set.fetch("id"), File.join(screenshots_dir, name))
        end
      end
      puts "App Store screenshots updated"
    end
  end
end

def remove_listing(api, locale, confirmation)
  abort "Type UPDATE in confirm to remove a localization" unless confirmation == "UPDATE"
  app = app_record(api)
  version = editable_version(api, app, nil)
  abort "No editable App Store version found for #{BUNDLE_ID}" unless version

  localization = localization(api, version, locale)
  if localization
    api.delete("/appStoreVersionLocalizations/#{localization.fetch('id')}")
    puts "Deleted #{locale} version localization"
  else
    puts "No #{locale} version localization"
  end

  infos = api.get("/apps/#{app.fetch('id')}/appInfos", { "limit" => 50 }).fetch("data", [])
  infos.each do |info|
    localizations = api.get("/appInfos/#{info.fetch('id')}/appInfoLocalizations", {
      "limit" => 50
    }).fetch("data", [])
    app_info = localizations.find { |item| item.dig("attributes", "locale") == locale }
    next unless app_info
    api.delete("/appInfoLocalizations/#{app_info.fetch('id')}")
    puts "Deleted #{locale} App Information localization"
  end
end

def submit_version(api, app, version_string, build_number, confirm)
  abort "Type SUBMIT in --confirm to submit for review" unless confirm == "SUBMIT"
  version = editable_version(api, app, version_string)
  abort "No editable App Store version found for #{version_string}" unless version
  version_id = version.fetch("id")
  state = version.dig("attributes", "appStoreState")
  puts "Version #{version_string} (#{version_id}) state=#{state}"

  builds = api.get("/builds", {
    "filter[app]" => app.fetch("id"),
    "limit" => 50,
    "sort" => "-uploadedDate"
  }).fetch("data", [])
  build = builds.find do |item|
    attrs = item.fetch("attributes", {})
    [attrs["version"], attrs["buildNumber"]].compact.map(&:to_s).include?(build_number.to_s)
  end
  abort "No TestFlight build #{build_number} found for #{BUNDLE_ID}" unless build
  unless build.dig("attributes", "processingState") == "VALID"
    abort "Build #{build_number} is #{build.dig('attributes', 'processingState')}, not VALID"
  end
  attached = api.get("/appStoreVersions/#{version_id}/build").fetch("data", nil)
  if attached && attached["id"] == build["id"]
    puts "Build #{build_number} already attached"
  else
    api.patch("/appStoreVersions/#{version_id}", {
      data: {
        type: "appStoreVersions",
        id: version_id,
        relationships: {
          build: { data: { type: "builds", id: build.fetch("id") } }
        }
      }
    })
    puts "Attached build #{build_number} (#{build.fetch('id')})"
  end

  detail = api.get("/appStoreVersions/#{version_id}/appStoreReviewDetail").fetch("data", nil)
  notes = detail&.dig("attributes", "notes").to_s
  abort "App Review notes are empty; complete the submission packet before submitting" if notes.strip.empty?
  puts "App Review notes present (#{notes.length} characters)"

  open = api.get("/reviewSubmissions", {
    "filter[app]" => app.fetch("id"),
    "filter[state]" => "READY_FOR_REVIEW",
    "limit" => 10
  }).fetch("data", [])
  submission = open.first
  if submission
    puts "Reusing open review submission #{submission.fetch('id')}"
  else
    submission = api.post("/reviewSubmissions", {
      data: {
        type: "reviewSubmissions",
        attributes: { platform: "IOS" },
        relationships: {
          app: { data: { type: "apps", id: app.fetch("id") } }
        }
      }
    }).fetch("data")
    puts "Created review submission #{submission.fetch('id')}"
  end

  items = api.get("/reviewSubmissions/#{submission.fetch('id')}/items", { "limit" => 50 }).fetch("data", [])
  has_version = items.any? do |item|
    item.dig("relationships", "appStoreVersion", "data", "id") == version_id
  end
  unless has_version
    api.post("/reviewSubmissionItems", {
      data: {
        type: "reviewSubmissionItems",
        relationships: {
          reviewSubmission: { data: { type: "reviewSubmissions", id: submission.fetch("id") } },
          appStoreVersion: { data: { type: "appStoreVersions", id: version_id } }
        }
      }
    })
    puts "Added #{version_string} to review submission"
  end

  result = api.patch("/reviewSubmissions/#{submission.fetch('id')}", {
    data: {
      type: "reviewSubmissions",
      id: submission.fetch("id"),
      attributes: { submitted: true }
    }
  }).fetch("data", {})
  puts "Submitted #{version_string} for review: state=#{result.dig('attributes', 'state')}"
end

def cancel_submission(api, app, version_string, confirm)
  abort "Type CANCEL in --confirm to cancel the review submission" unless confirm == "CANCEL"
  version = versions(api, app).find do |item|
    item.dig("attributes", "versionString") == version_string
  end
  abort "No App Store version #{version_string} found for #{BUNDLE_ID}" unless version
  version_id = version.fetch("id")
  puts "Version #{version_string} (#{version_id}) state=#{version.dig('attributes', 'appStoreState')}"

  submissions = api.get("/reviewSubmissions", {
    "filter[app]" => app.fetch("id"),
    "limit" => 50
  }).fetch("data", [])
  puts "Review submissions: #{submissions.length}"
  target = nil
  open_submissions = []
  submissions.each do |submission|
    state = submission.dig("attributes", "state")
    puts "  #{submission.fetch('id')} state=#{state} submitted=#{submission.dig('attributes', 'submittedDate')}"
    items = api.get("/reviewSubmissions/#{submission.fetch('id')}/items", {
      "limit" => 50
    }).fetch("data", [])
    puts "    items=#{items.length}"
    open_submissions << submission if %w[READY_FOR_REVIEW WAITING_FOR_REVIEW IN_REVIEW].include?(state) && !items.empty?
    items.each do |item|
      item_version = item.dig("relationships", "appStoreVersion", "data", "id")
      puts "      #{item.fetch('id')} state=#{item.dig('attributes', 'state')} version=#{item_version || '-'}"
      if item_version == version_id && %w[READY_FOR_REVIEW WAITING_FOR_REVIEW IN_REVIEW].include?(state)
        target = submission
      end
    end
  end
  if target.nil? && open_submissions.length == 1
    target = open_submissions.first
    puts "Using the only open review submission #{target.fetch('id')}"
  end

  if target
    puts "Canceling review submission #{target.fetch('id')} (state=#{target.dig('attributes', 'state')})"
    api.patch("/reviewSubmissions/#{target.fetch('id')}", {
      data: {
        type: "reviewSubmissions",
        id: target.fetch("id"),
        attributes: { canceled: true }
      }
    })
  else
    puts "No open review submission contains #{version_string}"
  end

  30.times do
    current = versions(api, app).find { |item| item.fetch("id") == version_id }
    state = current&.dig("attributes", "appStoreState")
    if state && state != "WAITING_FOR_REVIEW"
      puts "Version #{version_string} is now #{state}"
      return
    end
    sleep 2
  end
  puts "Version #{version_string} is still WAITING_FOR_REVIEW; cancellation may still be processing"
end

options = {
  locale: "en-US",
  version: nil,
  build: nil,
  screenshots: nil,
  create_version: nil,
  metadata: nil,
  localized: false,
  display_type: nil,
  screenshots_only: false,
  confirm: nil
}
command = ARGV.shift
OptionParser.new do |parser|
  parser.on("--screenshots DIR") { |value| options[:screenshots] = value }
  parser.on("--locale LOCALE") { |value| options[:locale] = value }
  parser.on("--version VERSION") { |value| options[:version] = value }
  parser.on("--build BUILD") { |value| options[:build] = value }
  parser.on("--create-version VERSION") { |value| options[:create_version] = value }
  parser.on("--metadata FILE") { |value| options[:metadata] = value }
  parser.on("--localized") { options[:localized] = true }
  parser.on("--display-type TYPE") { |value| options[:display_type] = value }
  parser.on("--screenshots-only") { options[:screenshots_only] = true }
  parser.on("--metadata-only") { options[:metadata_only] = true }
  parser.on("--confirm WORD") { |value| options[:confirm] = value }
end.parse!

api = Api.new

case command
when "inspect"
  inspect_listing(api)
when "apply"
  abort "--screenshots is required for apply" unless options[:screenshots]
  metadata = options[:metadata] ? JSON.parse(File.read(options[:metadata])) : nil
  apply_listing(
    api,
    options[:screenshots],
    options[:locale],
    options[:version],
    options[:create_version],
    metadata,
    options[:localized],
    options[:metadata_only],
    options[:display_type],
    options[:screenshots_only]
  )
when "submit"
  abort "--version and --build are required for submit" unless options[:version] && options[:build]
  submit_version(api, app_record(api), options[:version], options[:build], options[:confirm])
when "cancel"
  abort "--version is required for cancel" unless options[:version]
  cancel_submission(api, app_record(api), options[:version], options[:confirm])
when "remove"
  remove_listing(api, options[:locale], options[:confirm])
else
  abort "Usage: #{$PROGRAM_NAME} inspect|apply|submit|cancel|remove ..."
end
