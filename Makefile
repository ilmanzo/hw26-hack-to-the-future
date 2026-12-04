# llvm-mos SDK on PATH (the container has it); another compiler: make CC=<path>
CC = mos-nes-unrom-512-clang
PYTHON = python3

# -Oz: optimizes for code size to fit within the 16 KB fixed PRG region ($C000-$FFFF).
# -flto enables full Link-Time Optimization, static stack analysis, and whole-program zero-page allocation.
# -ffunction-sections/-fdata-sections combined with --gc-sections strips unreferenced library code and tables.
CFLAGS = -Oz -flto -ffunction-sections -fdata-sections -Isrc -Iassets
LDFLAGS = -flto -Wl,--gc-sections -Wl,--print-memory-usage -lneslib -lnesdoug -lfamitone2

TARGET = hacktothefuture.nes
TARGET_RELEASE = hacktothefuture-release.nes
# release == without cheats
RELEASE_CFLAGS = $(CFLAGS) -DDEV_LEVEL_SELECT=0 -DDEV_INVULNERABLE=0
CHR_ROM = assets/graphics.chr
ROOMS_H = assets/rooms.h
STREET_H = assets/street.h
TITLE_CHR = assets/title.chr
TITLE_H = assets/title.h

SRCS = $(wildcard src/*.c) assets/chr-rom.s assets/audio.s
AUDIO = $(wildcard assets/audio/*.s assets/audio/*.dmc)
HEADERS = $(wildcard src/*.h)

# Headless tests (Mesen2). libstdc++ preload works around a std::bad_cast abort in MesenCore.so.
MESEN ?= $(HOME)/.local/opt/mesen2/Mesen
MESEN_PRELOAD ?= /usr/lib64/libstdc++.so.6

all: $(TARGET)

$(CHR_ROM): tools/build_chr.py tools/street.py tools/pngart.py assets/street.txt assets/geeko.png
	$(PYTHON) tools/build_chr.py $(CHR_ROM)

# check_rooms.py reads the jump physics from geeko.h: a change there must re-run the reachability check
$(ROOMS_H): tools/build_rooms.py tools/check_rooms.py assets/rooms.txt src/geeko.h src/room.c
	$(PYTHON) tools/build_rooms.py $(ROOMS_H)

$(STREET_H): tools/street.py assets/street.txt
	$(PYTHON) tools/street.py $(STREET_H)

# one run writes both (make 4.2 in the container has no grouped targets)
$(TITLE_CHR): tools/title_art.py assets/title_geeko.png
	$(PYTHON) tools/title_art.py $(TITLE_CHR) $(TITLE_H)
$(TITLE_H): $(TITLE_CHR)

$(TARGET): $(SRCS) $(HEADERS) $(CHR_ROM) $(ROOMS_H) $(STREET_H) $(TITLE_CHR) $(TITLE_H) $(AUDIO)
	@command -v $(CC) >/dev/null || { echo "$(CC) not found: install llvm-mos (PATH or CC=<path>), or use 'make podman'"; exit 1; }
	$(CC) $(CFLAGS) $(SRCS) -o $(TARGET) $(LDFLAGS)
	@echo "[SUCCESS] Built $(TARGET) for NES UNROM 512 (Mapper 30)"

release: $(TARGET_RELEASE)

$(TARGET_RELEASE): $(SRCS) $(HEADERS) $(CHR_ROM) $(ROOMS_H) $(STREET_H) $(TITLE_CHR) $(TITLE_H) $(AUDIO)
	@command -v $(CC) >/dev/null || { echo "$(CC) not found: install llvm-mos (PATH or CC=<path>), or use 'make release-podman'"; exit 1; }
	$(CC) $(RELEASE_CFLAGS) $(SRCS) -o $(TARGET_RELEASE) $(LDFLAGS)
	@echo "[SUCCESS] Built $(TARGET_RELEASE) for NES UNROM 512 (Mapper 30)"

# No local llvm-mos SDK: build inside the Containerfile image.
podman:
	podman build -t llvm-mos -f Containerfile .
	podman run --rm -v "$(CURDIR)":/src:Z llvm-mos make

release-podman:
	podman build -t llvm-mos -f Containerfile .
	podman run --rm -v "$(CURDIR)":/src:Z llvm-mos make release

clean:
	rm -f $(TARGET) $(TARGET_RELEASE) $(CHR_ROM) $(ROOMS_H) $(STREET_H) $(TITLE_CHR) $(TITLE_H) docs/hacktothefuture.nes

web: $(TARGET)
	@echo "Serving browser emulator at http://localhost:8000/docs/ (Ctrl+C to stop)..."
	$(PYTHON) -m http.server 8000

# Needs a built ROM (make, or make podman). Exit code 0 = all passed.
TESTS = tests/smoke.lua tests/frametime.lua tests/room.lua tests/pause.lua tests/rooms.lua tests/map.lua tests/story.lua tests/sprites.lua tests/cameras.lua tests/cheats.lua tests/music.lua tests/boss.lua tests/eggs.lua

test:
	@test -f $(TARGET) || { echo "build $(TARGET) first"; exit 1; }
	@! find src assets tools -type f -not -path "*/__pycache__/*" -newer $(TARGET) | grep -q . || { echo "$(TARGET) is older than its sources: rebuild (make podman)"; exit 1; }
	$(PYTHON) tools/pngart.py --selftest
	$(PYTHON) tools/title_art.py --selftest
	$(PYTHON) tools/check_rooms.py
	mkdir -p tests/out
	@for t in $(TESTS); do \
		echo "== $$t"; \
		ROOT=$(CURDIR) LD_PRELOAD=$(MESEN_PRELOAD) timeout 300 $(MESEN) --testRunner \
			--nes.port1.type=NesController --debug.scriptWindow.allowIoOsAccess=true \
			$(TARGET) $$t || exit 1; \
	done

test-release:
	@test -f $(TARGET_RELEASE) || { echo "build $(TARGET_RELEASE) first (make release-podman)"; exit 1; }
	@! find src assets tools -type f -not -path "*/__pycache__/*" -newer $(TARGET_RELEASE) | grep -q . || { echo "$(TARGET_RELEASE) is older than its sources: rebuild (make release-podman)"; exit 1; }
	mkdir -p tests/out
	@echo "== tests/release.lua"
	@ROOT=$(CURDIR) LD_PRELOAD=$(MESEN_PRELOAD) timeout 300 $(MESEN) --testRunner \
		--nes.port1.type=NesController --debug.scriptWindow.allowIoOsAccess=true \
		$(TARGET_RELEASE) tests/release.lua

.PHONY: all podman clean test release release-podman test-release web
