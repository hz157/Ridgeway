.PHONY: build test icon demo screenshots clean format lint

build:
	./scripts/build-app.sh

test:
	./scripts/test.sh

icon:
	python3 scripts/make-icon.py

demo: build
	./scripts/run-demo.sh

screenshots: build
	./scripts/capture-screenshots.sh

clean:
	rm -rf .build .build-cache dist

format:
	xcrun swift-format format --configuration .swift-format -i --recursive --parallel --ignore-unparsable-files Sources Tests Package.swift

lint:
	xcrun swift-format lint --configuration .swift-format --recursive Sources Tests Package.swift
