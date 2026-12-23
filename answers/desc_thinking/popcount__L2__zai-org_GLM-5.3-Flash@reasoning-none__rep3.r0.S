#-----------------------------------------------------------------------------
# popcount.S
#
# void popcount(long n, const unsigned long *a, long *counts)
#
# System V AMD64:  rdi = n,  rsi = a,  rdx = counts
#
# counts[i] = popcount(a[i])  for 0 <= i < n
#
# Fast path (AVX2): 4 elements (32 bytes) per iteration.
#   - per-byte popcounts via vpshufb with a nibble lookup table
#   - horizontal sum of the 8 byte counts inside each 64-bit lane
#     via vpsadbw against zero (max sum 64, so the result is exact)
# Remaining n % 4 elements (up to 3) are done with scalar SWAR popcount.
# Requires only SSE2/AVX/AVX2 instructions, no AVX-512, no calls.
#-----------------------------------------------------------------------------

        .text
        .globl  popcount
        .type   popcount, @function
        .balign 16

popcount:
        .cfi_startproc

        mov     %rsi, %r8               # r8 = read pointer  (a)
        mov     %rdx, %r9               # r9 = write pointer (counts)

        mov     %rdi, %r10              # r10 = number of full 4-element blocks
        shr     $2, %r10
        mov     %rdi, %r11              # r11 = leftover elements (0..3)
        and     $3, %r11

        # load constants
        vmovdqa .Llut(%rip), %ymm4      # popcount values for nibbles 0..15
        vmovdqa .Lnibmask(%rip), %ymm5  # 0x0f in every byte
        vpxor   %ymm7, %ymm7, %ymm7     # zero (for vpsadbw)

        test    %r10, %r10
        jz      .Ltail

        # ---------------- AVX2 main loop: 4 elements per iteration ----------
.Lb4:
        vmovups (%r8), %ymm0            # 4 unsigned long elements
        add     $32, %r8
        vpsrlw  $4, %ymm0, %ymm1        # word shift: high nibbles per byte
        vpand   %ymm5, %ymm0, %ymm2     # low nibbles
        vpand   %ymm5, %ymm1, %ymm1     # high nibbles
        vpshufb %ymm2, %ymm4, %ymm2     # popcount(low nibble)  per byte
        vpshufb %ymm1, %ymm4, %ymm1     # popcount(high nibble) per byte
        vpaddb  %ymm1, %ymm2, %ymm2     # popcount(byte) per byte
        vpsadbw %ymm7, %ymm2, %ymm0     # sum 8 byte counts -> 64-bit result
        vmovups %ymm0, (%r9)            # store 4 long counts
        add     $32, %r9
        sub     $1, %r10
        jnz     .Lb4

        # ---------------- scalar SWAR tail: remaining 0..3 elements ---------
.Ltail:
        test    %r11, %r11
        jz      .Ldone

        movabs  $0x5555555555555555, %rdx
        movabs  $0x3333333333333333, %rsi
        movabs  $0x0f0f0f0f0f0f0f0f, %rdi

.Lt1:
        mov     (%r8), %rax
        add     $8, %r8

        mov     %rax, %rcx
        shr     $1, %rcx
        and     %rdx, %rcx
        sub     %rcx, %rax              # 2-bit field counts

        mov     %rax, %rcx
        shr     $2, %rcx
        and     %rsi, %rcx
        and     %rsi, %rax
        add     %rcx, %rax              # 4-bit field counts

        mov     %rax, %rcx
        shr     $4, %rcx
        add     %rcx, %rax
        and     %rdi, %rax              # 8-bit field counts (<= 8)

        mov     %rax, %rcx
        shr     $8, %rcx
        add     %rcx, %rax
        mov     %rax, %rcx
        shr     $16, %rcx
        add     %rcx, %rax
        mov     %rax, %rcx
        shr     $32, %rcx
        add     %rcx, %rax
        and     $127, %rax              # low 7 bits = popcount

        mov     %rax, (%r9)
        add     $8, %r9

        sub     $1, %r11
        jnz     .Lt1

.Ldone:
        vzeroupper
        ret

        .cfi_endproc
        .size   popcount, .-popcount

# ----------------------------- read-only data -------------------------------
        .section .rodata
        .balign 32
.Llut:                                  # popcount of nibbles 0..15, replicated
        .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
        .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

        .balign 32
.Lnibmask:                              # 0x0f in all 32 bytes
        .long   0x0f0f0f0f, 0x0f0f0f0f, 0x0f0f0f0f, 0x0f0f0f0f
        .long   0x0f0f0f0f, 0x0f0f0f0f, 0x0f0f0f0f, 0x0f0f0f0f
