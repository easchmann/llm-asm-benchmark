/* sort8: sorting network (19 comparators) applied to each group of 8 longs.
 *
 * void sort8(long n, long *a)
 *   rdi = n (positive multiple of 8), rsi = a
 *
 * Main loop: process 4 groups (32 longs) at a time.  The 4 groups are
 * transposed with AVX so that ymm register i holds element i of each of the
 * 4 groups; then every comparator of the network becomes a branch-free
 * vector min/max (vpcmpgtq + 2x vblendvpd).  The result is transposed back.
 *
 * Tail: 0..3 remaining groups are handled with a scalar cmov network.
 */

    .text
    .globl  sort8
    .type   sort8, @function

/* vector compare-exchange: \x = min(\x,\y), \y = max(\x,\y)  (lane-wise) */
.macro VCE x, y
    vpcmpgtq    \y, \x, %ymm8          /* mask = (x > y) */
    vblendvpd   %ymm8, \y, \x, %ymm9   /* tmp = mask ? y : x = min */
    vblendvpd   %ymm8, \x, \y, \y      /* y   = mask ? x : y = max */
    vmovapd     %ymm9, \x
.endm

/* scalar compare-exchange using rax as scratch */
.macro SCE x, y
    movq    \x, %rax
    cmpq    \y, \x
    cmovg   \y, \x
    cmovg   %rax, \y
.endm

sort8:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    movq    %rdi, %rcx
    shrq    $5, %rcx                   /* rcx = n/32 = number of 4-group blocks */
    jz      .Ltail

    .p2align 4
.Lloop4:
    /* ---- transpose rows (elements 0..3 of the 4 groups) -> ymm0..ymm3 ---- */
    vmovupd   0(%rsi), %ymm10
    vmovupd  64(%rsi), %ymm11
    vmovupd 128(%rsi), %ymm12
    vmovupd 192(%rsi), %ymm13
    vunpcklpd %ymm11, %ymm10, %ymm14
    vunpckhpd %ymm11, %ymm10, %ymm15
    vunpcklpd %ymm13, %ymm12, %ymm8
    vunpckhpd %ymm13, %ymm12, %ymm9
    vperm2f128 $0x20, %ymm8,  %ymm14, %ymm0
    vperm2f128 $0x31, %ymm8,  %ymm14, %ymm2
    vperm2f128 $0x20, %ymm9,  %ymm15, %ymm1
    vperm2f128 $0x31, %ymm9,  %ymm15, %ymm3

    /* ---- transpose rows (elements 4..7 of the 4 groups) -> ymm4..ymm7 ---- */
    vmovupd  32(%rsi), %ymm10
    vmovupd  96(%rsi), %ymm11
    vmovupd 160(%rsi), %ymm12
    vmovupd 224(%rsi), %ymm13
    vunpcklpd %ymm11, %ymm10, %ymm14
    vunpckhpd %ymm11, %ymm10, %ymm15
    vunpcklpd %ymm13, %ymm12, %ymm8
    vunpckhpd %ymm13, %ymm12, %ymm9
    vperm2f128 $0x20, %ymm8,  %ymm14, %ymm4
    vperm2f128 $0x31, %ymm8,  %ymm14, %ymm6
    vperm2f128 $0x20, %ymm9,  %ymm15, %ymm5
    vperm2f128 $0x31, %ymm9,  %ymm15, %ymm7

    /* ---- the 19-comparator network ---- */
    VCE %ymm0, %ymm1
    VCE %ymm2, %ymm3
    VCE %ymm4, %ymm5
    VCE %ymm6, %ymm7

    VCE %ymm0, %ymm2
    VCE %ymm1, %ymm3
    VCE %ymm4, %ymm6
    VCE %ymm5, %ymm7

    VCE %ymm1, %ymm2
    VCE %ymm5, %ymm6

    VCE %ymm0, %ymm4
    VCE %ymm3, %ymm7

    VCE %ymm1, %ymm5
    VCE %ymm2, %ymm6

    VCE %ymm1, %ymm4
    VCE %ymm3, %ymm6

    VCE %ymm2, %ymm4
    VCE %ymm3, %ymm5

    VCE %ymm3, %ymm4

    /* ---- transpose back ymm0..ymm3 -> rows at 0,64,128,192 ---- */
    vunpcklpd %ymm1, %ymm0, %ymm10
    vunpckhpd %ymm1, %ymm0, %ymm11
    vunpcklpd %ymm3, %ymm2, %ymm12
    vunpckhpd %ymm3, %ymm2, %ymm13
    vperm2f128 $0x20, %ymm12, %ymm10, %ymm14
    vperm2f128 $0x20, %ymm13, %ymm11, %ymm15
    vperm2f128 $0x31, %ymm12, %ymm10, %ymm8
    vperm2f128 $0x31, %ymm13, %ymm11, %ymm9
    vmovupd %ymm14,   0(%rsi)
    vmovupd %ymm15,  64(%rsi)
    vmovupd %ymm8,  128(%rsi)
    vmovupd %ymm9,  192(%rsi)

    /* ---- transpose back ymm4..ymm7 -> rows at 32,96,160,224 ---- */
    vunpcklpd %ymm5, %ymm4, %ymm10
    vunpckhpd %ymm5, %ymm4, %ymm11
    vunpcklpd %ymm7, %ymm6, %ymm12
    vunpckhpd %ymm7, %ymm6, %ymm13
    vperm2f128 $0x20, %ymm12, %ymm10, %ymm14
    vperm2f128 $0x20, %ymm13, %ymm11, %ymm15
    vperm2f128 $0x31, %ymm12, %ymm10, %ymm8
    vperm2f128 $0x31, %ymm13, %ymm11, %ymm9
    vmovupd %ymm14,  32(%rsi)
    vmovupd %ymm15,  96(%rsi)
    vmovupd %ymm8,  160(%rsi)
    vmovupd %ymm9,  224(%rsi)

    addq    $256, %rsi
    decq    %rcx
    jnz     .Lloop4

.Ltail:
    andq    $31, %rdi                  /* leftover elements: 0, 8, 16 or 24 */
    shrq    $3, %rdi                   /* leftover groups: 0..3 */
    jz      .Ldone

    .p2align 4
.Lloop1:
    movq   0(%rsi), %r8
    movq   8(%rsi), %r9
    movq  16(%rsi), %r10
    movq  24(%rsi), %r11
    movq  32(%rsi), %rbx
    movq  40(%rsi), %rbp
    movq  48(%rsi), %r12
    movq  56(%rsi), %r13

    SCE %r8,  %r9
    SCE %r10, %r11
    SCE %rbx, %rbp
    SCE %r12, %r13

    SCE %r8,  %r10
    SCE %r9,  %r11
    SCE %rbx, %r12
    SCE %rbp, %r13

    SCE %r9,  %r10
    SCE %rbp, %r12

    SCE %r8,  %rbx
    SCE %r11, %r13

    SCE %r9,  %rbp
    SCE %r10, %r12

    SCE %r9,  %rbx
    SCE %r11, %r12

    SCE %r10, %rbx
    SCE %r11, %rbp

    SCE %r11, %rbx

    movq  %r8,   0(%rsi)
    movq  %r9,   8(%rsi)
    movq  %r10, 16(%rsi)
    movq  %r11, 24(%rsi)
    movq  %rbx, 32(%rsi)
    movq  %rbp, 40(%rsi)
    movq  %r12, 48(%rsi)
    movq  %r13, 56(%rsi)

    addq    $64, %rsi
    decq    %rdi
    jnz     .Lloop1

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   sort8, .-sort8
    .section .note.GNU-stack,"",@progbits
