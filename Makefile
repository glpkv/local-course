.PHONY: bootstrap generate test build-macos build-ios release clean

bootstrap:
	./scripts/fetch_cef.sh
	xcodegen generate

generate:
	xcodegen generate

test:
	./scripts/test_protocols.sh

build-macos:
	xcodebuild -project LocalCourse.xcodeproj -scheme LocalCourseMac -configuration Debug -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build

build-ios:
	xcodebuild -project LocalCourse.xcodeproj -scheme LocalCourseiOS -configuration Debug -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build

release:
	./scripts/build_release.sh

clean:
	rm -rf build dist .release-build
