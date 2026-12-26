.section .text
.globl popcount
.type popcount, @function
popcount:
    # void popcount(long n, const unsigned long *a, long *counts)
    # RDI = n, RSI = a, RDX = counts

    testq   %rdi, %rdi
    jle     .Ldone                # n <= 0 (spec says n >= 1, but safe guard)

    # Load constants into vector registers
    vmovdqa .Lpopcnt_table_4bit(%rip), %ymm4   # 4-bit popcount lookup table (duplicated for 256-bit)
    vpxor   %ymm5, %ymm5, %ymm5                # Zero register
    vpbroadcastb .Lmask_0f(%rip), %ymm3        # Broadcast 0x0F for nibble masking

    # Main vector loop: process 4 elements (32 bytes) per iteration
    movq    %rdi, %rcx
    shrq    $2, %rcx                # RCX = n / 4
    je      .Lremainder             # Skip vector loop if n < 4

.Lvector_loop:
    vmovdqu (%rsi), %ymm0           # Load 4 x uint64_t from a
    addq    $32, %rsi               # Advance a pointer

    # --- Popcount for 32 bytes (4 x 64-bit) ---
    # Low nibbles
    vpand   %ymm3, %ymm0, %ymm1     # ymm1 = data & 0x0F (low nibbles)
    vpshufb %ymm1, %ymm4, %ymm1     # ymm1 = popcnt(low_nibble) via lookup (FIXED: swapped args)

    # High nibbles
    vpsrlq  $4, %ymm0, %ymm2        # ymm2 = data >> 4 (high nibbles moved to low)
    vpand   %ymm3, %ymm2, %ymm2     # ymm2 = high_nibble & 0x0F
    vpshufb %ymm2, %ymm4, %ymm2     # ymm2 = popcnt(high_nibble) via lookup (FIXED: swapped args)

    # Sum nibble counts -> byte popcounts
    vpaddb  %ymm2, %ymm1, %ymm1     # ymm1 = popcnt(byte) for all 32 bytes

    # Sum bytes into 64-bit words (vpsadbw vs zero)
    vpsadbw %ymm5, %ymm1, %ymm1     # ymm1 = 4 x 64-bit popcounts (two per 128-bit lane)

    vmovdqu %ymm1, (%rdx)           # Store 4 x long to counts
    addq    $32, %rdx               # Advance counts pointer

    decq    %rcx
    jne     .Lvector_loop

.Lremainder:
    # Handle remaining 0-3 elements (n % 4)
    andq    $3, %rdi
    je      .Ldone

.Lscalar_loop:
    # Scalar popcount using POPCNT instruction (available on all AVX2 CPUs)
    movq    (%rsi), %rax
    popcnt  %rax, %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lscalar_loop

.Ldone:
    vzeroupper                      # Clean upper YMM state for ABI compliance
    ret

.size popcount, .-popcount

.section .rodata
.align 32
# 4-bit popcount lookup table: popcnt(0..15)
# Duplicated for 256-bit vpshufb (operates on two 128-bit lanes independently)
.Lpopcnt_table_4bit:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

.Lmask_0f:
    .byte 0x0f
