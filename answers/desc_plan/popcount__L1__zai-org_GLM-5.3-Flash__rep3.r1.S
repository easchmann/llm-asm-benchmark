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
    mov     %rdi, %rcx
    shr     $2, %rcx

    # YMM2 = 0 (second operand of vpsadbw)
    vpxor   %ymm2, %ymm2, %ymm2

    test    %rcx, %rcx
    je      .Ltail_setup

.Lvec_loop:
    # ymm0 = a[4i .. 4i+3]  (32 bytes, unaligned load)
    vmovdqu (%rsi), %ymm0

    # Step 1: per 64-bit lane,
    #   ymm1 = (x >> 1) & 0x5555...;  x = x - ymm1
    # -> each 2-bit group now holds the popcount of the original pair (0..2)
    vpsrlq  $1, %ymm0, %ymm1
    vpand   .Lm55(%rip), %ymm1, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm0

    # Step 2: per 64-bit lane,
    #   ymm1 = (x >> 2) & 0x3333...;  x = (x & 0x3333...) + ymm1
    # -> each nibble holds the popcount of its 4 original bits (0..4)
    vpsrlq  $2, %ymm0, %ymm1
    vpand   .Lm33(%rip), %ymm1, %ymm1
    vpand   .Lm33(%rip), %ymm0, %ymm0
    vpaddq  %ymm1, %ymm0, %ymm0

    # Step 3: per 64-bit lane,
    #   ymm1 = x >> 4;  x = (x + ymm1) & 0x0F0F...
    # -> each byte of each 64-bit lane holds the popcount of the
    #    corresponding byte of the original element (0..8)
    vpsrlq  $4, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   .Lm0F(%rip), %ymm0, %ymm0

    # Horizontal byte sum inside each 8-byte group:
    # vpsadbw (YMM) works independently on bytes 0..7 and 8..15 of each
    # 128-bit lane, i.e. exactly one 64-bit total per element. Each
    # 64-bit lane of ymm0 now equals popcount(a[i]) as a long.
    vpsadbw %ymm2, %ymm0, %ymm0

    # counts[4i .. 4i+3] = results (32 bytes, unaligned store)
    vmovdqu %ymm0, (%rdx)

    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jne     .Lvec_loop

.Ltail_setup:
    # Remaining elements = n mod 4 (0..3). RDI still holds n, and the
    # mask is correct both after a full vector pass and when the vector
    # loop was skipped entirely (n < 4).
    and     $3, %rdi
    mov     %rdi, %rcx
    test    %rcx, %rcx
    je      .Ldone

    # Iteration count is at most 3, so the movabs constants inside the
    # loop are cheap enough; kept inline for simplicity. (Deliberately
    # not using the POPCNT instruction, which is not part of the allowed
    # SSE2/AVX/AVX2 instruction sets.)
.Ltail_loop:
    mov     (%rsi), %rax

    # scalar SWAR popcount of RAX
    mov     %rax, %r8
    shr     $1, %r8
    movabs  $0x5555555555555555, %r9
    and     %r9, %r8
    sub     %r8, %rax               # 2-bit pair counts

    mov     %rax, %r8
    shr     $2, %r8
    movabs  $0x3333333333333333, %r9
    and     %r9, %r8
    and     %r9, %rax
    add     %r8, %rax               # nibble counts (0..4)

    mov     %rax, %r8
    shr     $4, %r8
    add     %r8, %rax
    movabs  $0x0F0F0F0F0F0F0F0F, %r9
    and     %r9, %rax               # byte counts (0..8)

    movabs  $0x0101010101010101, %r9
    imul    %r9, %rax
    shr     $56, %rax               # total popcount in bits 7..0

    mov     %rax, (%rdx)

    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    xor     %eax, %eax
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
