    .text
    .globl  popcount
    .type   popcount, @function
    .p2align 4

# void popcount(long n, const unsigned long *a, long *counts);
#   rdi = n, rsi = a, rdx = counts
#
# Strategy:
#   * 8 elements / iteration with AVX2:
#       - nibble-wise bit counts via a 16-byte pshufb lookup table
#       - vpsadbw against zero sums the 8 bytes of each 64-bit lane,
#         giving exactly the popcount of each unsigned long (0..64)
#   * remaining n & 7 elements handled with scalar 64-bit code
popcount:
    movq    %rdi, %rcx          # rcx = n >> 3   (number of 8-element blocks)
    movq    %rdi, %rax
    shrq    $3, %rcx
    andq    $7, %rax            # rax = n & 7    (tail elements)

    testq   %rcx, %rcx
    je      .Ltail

    # constants
    vmovdqu .LC_mask(%rip), %ymm7   # 0x0F in every byte
    vmovdqu .LC_lut(%rip),  %ymm8   # popcount of nibble 0..15, per 128-bit lane
    vpxor   %ymm9, %ymm9, %ymm9     # zero, for vpsadbw

    .p2align 4
.Lblock:
    vmovdqu (%rsi),     %ymm0
    vmovdqu 32(%rsi),   %ymm4
    addq    $64, %rsi

    ---- first 4 elements ----
    vpsrlw  $4, %ymm0, %ymm1        # high nibbles (in low nibble of each byte)
    vpand   %ymm7, %ymm0, %ymm2     # low nibbles
    vpand   %ymm7, %ymm1, %ymm1     # strip cross-byte contamination
    vpshufb %ymm2, %ymm8, %ymm2     # lut[low nibbles]
    vpshufb %ymm1, %ymm8, %ymm1     # lut[high nibbles]
    vpaddb  %ymm1, %ymm2, %ymm0     # bit count of each byte (0..8)
    vpsadbw %ymm9, %ymm0, %ymm0     # sum 8 bytes -> one count per 64-bit element

    ---- next 4 elements ----
    vpsrlw  $4, %ymm4, %ymm5
    vpand   %ymm7, %ymm4, %ymm6
    vpand   %ymm7, %ymm5, %ymm5
    vpshufb %ymm6, %ymm8, %ymm6
    vpshufb %ymm5, %ymm8, %ymm5
    vpaddb  %ymm5, %ymm6, %ymm4
    vpsadbw %ymm9, %ymm4, %ymm4

    vmovdqu %ymm0, (%rdx)
    vmovdqu %ymm4, 32(%rdx)
    addq    $64, %rdx

    decq    %rcx
    jne     .Lblock

    vzeroupper

# --- tail: rax elements, plain 64-bit popcount (no dependencies on AVX) ---
.Ltail:
    testq   %rax, %rax
    je      .Ldone
    .p2align 4
.Ltailloop:
    movq    (%rsi), %r10
    addq    $8, %rsi

    movq    %r10, %r11
    shrq    $1, %r11
    movabs  $0x5555555555555555, %r8
    andq    %r8, %r11
    subq    %r11, %r10              # x = x - ((x >> 1) & 0x55..)

    movq    %r10, %r8
    shrq    $2, %r8
    movabs  $0x3333333333333333, %r11
    andq    %r11, %r10
    andq    %r11, %r8
    addq    %r8, %r10               # 2-bit group counts

    movq    %r10, %r8
    shrq    $4, %r8
    addq    %r10, %r8
    movabs  $0x0F0F0F0F0F0F0F0F, %r11
    andq    %r11, %r8               # byte counts

    movabs  $0x0101010101010101, %r11
    imulq   %r11, %r8               # sum all 8 bytes into the top byte
    shrq    $56, %r8

    movq    %r8, (%rdx)             # counts[i] = popcount(a[i])
    addq    $8, %rdx

    decq    %rax
    jne     .Ltailloop

.Ldone:
    ret
    .size   popcount, .-popcount

    .section .rodata
    .p2align 5
.LC_mask:
    .fill 32, 1, 0x0f
.LC_lut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

    .section .note.GNU-stack,"",@progbits
