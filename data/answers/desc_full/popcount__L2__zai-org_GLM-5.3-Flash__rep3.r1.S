# popcount(long n, const unsigned long *a, long *counts)
# counts[i] = number of set bits in a[i], for 0 <= i < n
#
# Strategy: process 4 uint64 lanes at a time with AVX2, using the classic
# SWAR (SIMD-within-a-register) bit counting algorithm on 64-bit lanes:
#   x = x - ((x >> 1) & 0x5555...)
#   x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
#   x = (x + (x >> 4)) & 0x0f0f...
# per-byte nibble counts are then summed per 64-bit lane with vpsadbw.
# A scalar tail of up to 3 elements is handled with scalar 64-bit SWAR.

    .text
    .globl popcount
    .type   popcount, @function
popcount:
    # %rdi = n, %rsi = a, %rdx = counts

    movq    %rdi, %rax
    shlq    $3, %rax                    # %rax = n * 8 bytes
    leaq    (%rsi,%rax), %rdi           # %rdi = end pointer of a
    andq    $-32, %rax                  # %rax = vector bytes = (n & ~3) * 8

    # Scalar SWAR constants for the tail loop
    movabs  $0x5555555555555555, %r8
    movabs  $0x3333333333333333, %r9
    movabs  $0x0f0f0f0f0f0f0f0f, %r10

    # Vector constants
    vmovdqa .Lconst55(%rip), %ymm3
    vmovdqa .Lconst33(%rip), %ymm4
    vmovdqa .Lconst0f(%rip), %ymm5
    vpxor   %ymm2, %ymm2, %ymm2         # zero for vpsadbw

    xorl    %r11d, %r11d                # byte offset in vector loop
.Lvloop:
    cmpq    %rax, %r11
    jae     .Ltail

    vmovdqu (%rsi,%r11), %ymm0

    # x = x - ((x >> 1) & 0x5555...)
    vpsrlq  $1, %ymm0, %ymm1
    vpand   %ymm3, %ymm1, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm0

    # x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    vpsrlq  $2, %ymm0, %ymm1
    vpand   %ymm4, %ymm1, %ymm1
    vpand   %ymm4, %ymm0, %ymm0
    vpaddq  %ymm1, %ymm0, %ymm0

    # x = (x + (x >> 4)) & 0x0f0f...
    vpsrlq  $4, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   %ymm5, %ymm0, %ymm0

    # Each byte now holds the popcount of the corresponding input byte.
    # vpsadbw sums the 8 bytes of each 64-bit lane into that lane.
    vpsadbw %ymm2, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx,%r11)
    addq    $32, %r11
    jmp     .Lvloop

    # ---- scalar tail ----
.Ltail:
    movabs  $0x0101010101010101, %r11
    addq    %rax, %rsi                  # %rsi = a + vector bytes
    addq    %rax, %rdx                  # %rdx = counts + vector bytes
.Ltloop:
    cmpq    %rdi, %rsi
    jae     .Ldone

    movq    (%rsi), %rcx

    # x = x - ((x >> 1) & 0x5555...)
    movq    %rcx, %rax
    shrq    $1, %rax
    andq    %r8, %rax
    subq    %rax, %rcx

    # x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    movq    %rcx, %rax
    shrq    $2, %rax
    andq    %r9, %rax
    andq    %r9, %rcx
    addq    %rax, %rcx

    # x = (x + (x >> 4)) & 0x0f0f...
    movq    %rcx, %rax
    shrq    $4, %rax
    addq    %rax, %rcx
    andq    %r10, %rcx

    # total = (x * 0x0101...) >> 56
    imulq   %r11, %rcx
    shrq    $56, %rcx

    movq    %rcx, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    jmp     .Ltloop
.Ldone:
    vzeroupper
    ret
    .size   popcount, . - popcount

    .section .rodata
    .balign 32
.Lconst55:
    .quad   0x5555555555555555, 0x5555555555555555, 0x5555555555555555, 0x5555555555555555
    .balign 32
.Lconst33:
    .quad   0x3333333333333333, 0x3333333333333333, 0x3333333333333333, 0x3333333333333333
    .balign 32
.Lconst0f:
    .quad   0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
