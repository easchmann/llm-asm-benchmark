/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64 ABI, GNU assembler, AT&T syntax.
 * Uses AVX2 (vpbroadcastq/vpsadbw on YMM) plus scalar SWAR for the tail.
 * No AVX-512, no external calls, no POPCNT instruction.
 *
 * rdi = n   (>= 1)
 * rsi = a
 * rdx = counts
 */

    .text
    .globl  popcount
    .type   popcount, @function
    .align  16
popcount:
    /* rcx = q = n >> 2  (number of full 4-element vector iterations) */
    mov     %rdi, %rcx
    shr     $2, %rcx
    /* rdi = t = n & 3  (number of scalar tail elements, 0..3) */
    and     $3, %rdi

    /* ---------- main AVX2 vector loop (4 elements, 32 bytes/iter) ---- */
    test    %rcx, %rcx
    jz      .Ltail_prep

    vpbroadcastq .Lc55(%rip), %ymm1     /* 0x5555555555555555 per lane */
    vpbroadcastq .Lc33(%rip), %ymm2     /* 0x3333333333333333 per lane */
    vpbroadcastq .Lc0f(%rip), %ymm3     /* 0x0f0f0f0f0f0f0f0f per lane */
    vpxor    %ymm4, %ymm4, %ymm4        /* zero vector for vpsadbw */

.Lvec_loop:
    vmovdqu (%rsi), %ymm0

    /* x = x - ((x >> 1) & 0x5555...)  : 2-bit field counts */
    vpsrlq  $1, %ymm0, %ymm5
    vpand   %ymm1, %ymm5, %ymm5
    vpsubq  %ymm5, %ymm0, %ymm0

    /* x = (x & 0x3333...) + ((x >> 2) & 0x3333...) : 4-bit field counts */
    vpsrlq  $2, %ymm0, %ymm5
    vpand   %ymm2, %ymm5, %ymm5
    vpand   %ymm2, %ymm0, %ymm0
    vpaddq  %ymm5, %ymm0, %ymm0

    /* x = (x + (x >> 4)) & 0x0f0f... : byte-wise counts (0..8) */
    vpsrlq  $4, %ymm0, %ymm5
    vpaddq  %ymm5, %ymm0, %ymm0
    vpand   %ymm3, %ymm0, %ymm0

    /* sum the 8 bytes of each 64-bit lane -> final popcount per lane */
    vpsadbw %ymm4, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx)

    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvec_loop

    /* ---------- scalar tail (0..3 elements) -------------------------- */
    /* rsi/rdx already point at element 4*q */
.Ltail_prep:
    movabs  $0x5555555555555555, %r8
    movabs  $0x3333333333333333, %r9
    movabs  $0x0f0f0f0f0f0f0f0f, %r10
    movabs  $0x0101010101010101, %r11

    test    %rdi, %rdi
    jz      .Ldone

    .align  16
.Ltail_loop:
    mov     (%rsi), %rax
    mov     %rax, %rcx
    shr     $1, %rcx
    and     %r8, %rcx
    sub     %rcx, %rax              /* 2-bit field counts */

    mov     %rax, %rcx
    shr     $2, %rcx
    and     %r9, %rcx
    and     %r9, %rax
    add     %rcx, %rax              /* 4-bit field counts */

    mov     %rax, %rcx
    shr     $4, %rcx
    add     %rcx, %rax
    and     %r10, %rax              /* byte-wise counts (0..8) */

    imul    %r11, %rax              /* sum bytes */
    shr     $56, %rax               /* 0..64 */

    mov     %rax, (%rdx)

    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size   popcount, .-popcount

    .section .rodata
    .align  8
.Lc55:  .quad 0x5555555555555555
.Lc33:  .quad 0x3333333333333333
.Lc0f:  .quad 0x0f0f0f0f0f0f0f0f
