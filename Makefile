.PHONY: build test app run release clean

build:
	swift build

test:
	swift test

app:
	bash scripts/build_app.sh debug

run:
	bash scripts/build_app.sh debug --run

release:
	bash scripts/build_app.sh release

clean:
	rm -rf .build build
