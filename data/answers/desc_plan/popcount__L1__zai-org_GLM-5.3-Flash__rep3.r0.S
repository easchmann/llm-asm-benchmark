# popcount(long n, const unsigned long *a, long *counts)
# System V AMD64, GNU assembler, AT&T syntax.
#
#   n      : RDI (elements left; also used as remainder counter)
#   a      : RSI (moving read pointer)
#   counts : RDX (moving write pointer)
#   RCX    : trip counters (vector blocks, then tail elements)
#   RAX/R8/R9 : scalar tail scratch
#   YMM0/YMM1 : SWAR data / temp
#   YMM2   : zero vector for vpsadbw
#
# Main loop processes 4 elements per iteration with the classic
# SWAR bit-count reduction (no popcnt instruction needed for the
# vector path; the scalar tail also uses pure SWAR so that only
# SSE2/AVX/AVX2 instructions are used).
#
# No callee-saved registers are touched, no stack frame needed.

    .text
    .globl popcount
    .type popcount, @function
    .align 16
popcount:
    # RCX = number of full 4-element blocks = n >> 2
    mov     rcx, rdi
    shr     rcx, 2

    # YMM2 = 0 (second operand of vpsadbw)
    vpxor   ymm2, ymm2, ymm2

    test    rcx, rcx
    je      .Ltail_setup

.Lvec_loop:
    # ymm0 = a[4i .. 4i+3]  (32 bytes, unaligned load)
    vmovdqu ymm0, [rsi]

    # Step 1: per 64-bit lane,
    #   ymm1 = (x >> 1) & 0x5555...;  x = x - ymm1
    # -> each 2-bit group now holds the popcount of the original pair (0..2)
    vpsrlq  ymm1, ymm0, 1
    vpand   ymm1, ymm1, .Lm55(%rip)
    vpsubq  ymm0, ymm0, ymm1

    # Step 2: per 64-bit lane,
    #   ymm1 = (x >> 2) & 0x3333...;  x = (x & 0x3333...) + ymm1
    # -> each nibble holds the popcount of its 4 original bits (0..4)
    vpsrlq  ymm1, ymm0, 2
    vpand   ymm1, ymm1, .Lm33(%rip)
    vpand   ymm0, ymm0, .Lm33(%rip)
    vpaddq  ymm0, ymm0, ymm1

    # Step 3: per 64-bit lane,
    #   ymm1 = x >> 4;  x = (x + ymm1) & 0x0F0F...
    # -> each byte of each 64-bit lane holds the popcount of the
    #    corresponding byte of the original element (0..8)
    vpsrlq  ymm1, ymm0, 4
    vpaddq  ymm0, ymm0, ymm1
    vpand   ymm0, ymm0, .Lm0F(%rip)

    # Horizontal byte sum inside each 8-byte group:
    # vpsadbw (YMM) works independently on bytes 0..7 and 8..15 of each
    # 128-bit lane, i.e. exactly one 64-bit total per element. Each
    # 64-bit lane of ymm0 now equals popcount(a[i]) as a long.
    vpsadbw ymm0, ymm0, ymm2

    # counts[4i .. 4i+3] = results (32 bytes, unaligned store)
    vmovdqu [rdx], ymm0

    add     rsi, 32
    add     rdx, 32
    dec     rcx
    jne     .Lvec_loop

.Ltail_setup:
    # Remaining elements = n mod 4 (0..3). RDI still holds n, and the
    # mask is correct both after a full vector pass and when the vector
    # loop was skipped entirely (n < 4).
    and     rdi, 3
    mov     rcx, rdi
    test    rcx, rcx
    je      .Ldone

    # Iteration count is at most 3, so the movabs constants inside the
    # loop are cheap enough; kept inline for simplicity. (Deliberately
    # not using the POPCNT instruction, which is not part of the allowed
    # SSE2/AVX/AVX2 instruction sets.)
.Ltail_loop:
    mov     rax, [rsi]

    # scalar SWAR popcount of RAX
    mov     r8, rax
    shr     r8, 1
    movabs  r9, 0x5555555555555555
    and     r8, r9
    sub     rax, r8                  # 2-bit pair counts

    mov     r8, rax
    shr     r8, 2
    movabs  r9, 0x3333333333333333
    and     r8, r9
    and     rax, r9
    add     rax, r8                  # nibble counts (0..4)

    mov     r8, rax
    shr     r8, 4
    add     rax, r8
    movabs  r9, 0x0F0F0F0F0F0F0F0F
    and     rax, r9                  # byte counts (0..8)

    movabs  r9, 0x0101010101010101
    imul    rax, r9
    shr     rax, 56                  # total popcount in bits 7..0

    mov     [rdx], rax

    add     rsi, 8
    add     rdx, 8
    dec     rcx
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    xor     eax, eax
    ret
    .size popcount, . - popcount

    .section .rodata
    .balign 32
.Lm55:
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
.Lm33:
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
.Lm0F:
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
