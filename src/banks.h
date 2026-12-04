#ifndef BANKS_H
#define BANKS_H

// PRG layout of the UNROM 512 ROM (mapper 30), 64 KB: 16 KB at $C000 never moves, one of three 16 KB banks at
// $8000 is switched. The fixed region holds the engine, the race, the HUD and the DPCM samples (the APU reads
// them only from $C000 up); everything else sits in a bank, next to the data it reads. Numbers = the
// .prg_rom_N sections (and the pragmas below). Free: audio 4.1 KB, CHR 2.8 KB, screens + rooms 0.9 KB.
#define BANK_AUDIO    0   // the six music tracks (assets/audio.s), 12.2 KB
#define BANK_CHR      1   // graphics.chr and title.chr, copied to CHR-RAM at boot (chr.c), the story screens
                          // and their text (story.c) and the time map (map.c), 13.1 KB ...
#define BANK_SCREENS  2   // screens.c, the street and title pictures, 15.1 KB ...
#define BANK_ROOM     2   // ... and room.c, room_geeko.c, boss.c and the room data: they never call each other
#define BANK_MAP      1   // map.c: the CHR bank had the room (bank 2 is full)

// A whole .c file goes into bank N when it starts with
//     #pragma clang section text=".prg_rom_N.text" rodata=".prg_rom_N.rodata"
// (before its #includes, so that the tables of the headers follow), and ends its bank code with
//     #pragma clang section text="" rodata=""
// Below that comes the file's fixed-region entry points, the only code others may call: BANK_FN functions
// (noinline, so that LTO keeps them in the bank) run inside IN_BANK(). String literals stay in the fixed
// region (clang puts them in .rodata.str*, whatever the pragma says): write them with TEXT_LIT() / TEXT_AT() (gfx.h).
// The bank is switched back also when the call itself came from another bank.
#define BANK_FN            static __attribute__((noinline))
#define IN_BANK(bank, call) do { \
        unsigned char old_bank_ = get_prg_bank(); \
        set_prg_bank(bank); \
        call; \
        set_prg_bank(old_bank_); \
    } while (0)

#endif // BANKS_H
