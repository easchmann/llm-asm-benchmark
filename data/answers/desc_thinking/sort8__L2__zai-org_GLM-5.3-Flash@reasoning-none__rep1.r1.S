/*
 * sort8.S -- sort every consecutive group of 8 longs into ascending order.
 *
 *      void sort8(long n, long *a)
 *
 * GNU assembler, AT&T syntax, x86-64 System V ABI (Linux).
 *      %rdi = n   (positive multiple of 8)
 *      %rsi = a   (n signed 64-bit values, sorted in place)
 *
 * For every g in [0, n/8):  a[8g] <= a[8g+1] <= ... <= a[8g+7].
 *
 * Strategy:
 *   - 8 elements need only 19 compare-exchange operations
 *     (Batcher's odd-even merge sorting network).
 *   - Fast path (AVX2): 4 groups per iteration.  The 4x8 block is
 *     transposed so that ymm r holds element r of all four groups
 *     (lane g <-> group 4i+g); the network is applied lane-wise, so
 *     one vector compare-exchange sorts the same element pair of all
 *     four groups at once.  Rows are transposed back for the stores.
 *   - Tail: the leftover (T mod 4) groups, T = n/8, are sorted by a
 *     scalar loop whose compare-exchanges use cmov (branchless).
 *
 * Callee-saved registers %r12-%r15 are used by the scalar tail, so
 * they are pushed on entry and popped before returning.  No calls,
 * no AVX-512.
 */

        .text
        .globl  sort8
        .type   sort8, @function

/* CE a, b : ascending compare-exchange of two GPRs (signed), temp %rcx */
.macro  CE a, b
        mov     \a, %rcx
        cmp     \b, \a                  /* flags = a - b  */
        cmovg   \b, \a                  /* a = min(a, b)  */
        cmovg   %rcx, \b                /* b = max(a, b)  */
.endm

/* VCE a, b : lane-wise ascending compare-exchange of two YMMs
 * (signed 64-bit lanes), temps %ymm8 (mask) and %ymm9 (spill) */
.macro  VCE a, b
        vpcmpgtq  \b, \a, %ymm8         /* mask = (a > b), per 64-bit lane */
        vblendvpd %ymm8, \b, \a, %ymm9  /* %ymm9 = min(a, b)              */
        vblendvpd %ymm8, \a, \b, \b     /* b = max(old a, b)              */
        vmovdqa   %ymm9, \a             /* a = min(a, b)                  */
.endm

        .p2align 4
sort8:
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %rax
        shr     $3, %rax                /* %rax = number of groups T = n/8 */
        mov     %rax, %rdx
        and     $3, %rdx                /* %rdx = leftover groups T & 3    */
        shr     $2, %rax                /* %rax = number of 4-group blocks */

        test    %rax, %rax
        jz      .Ltail

        .p2align 4
.Lblk:
        /* one iteration handles groups 4i..4i+3 (256 bytes at %rsi) */

        vmovdqu     (%rsi),    %ymm0    /* g0[0..3] */
        vmovdqu     64(%rsi),  %ymm1    /* g1[0..3] */
        vmovdqu     128(%rsi), %ymm2    /* g2[0..3] */
        vmovdqu     192(%rsi), %ymm3    /* g3[0..3] */
        vmovdqu     32(%rsi),  %ymm4    /* g0[4..7] */
        vmovdqu     96(%rsi),  %ymm5    /* g1[4..7] */
        vmovdqu     160(%rsi), %ymm6    /* g2[4..7] */
        vmovdqu     224(%rsi), %ymm7    /* g3[4..7] */

        /* transpose 4x4: rows(groups) -> columns(element index), elements 0..3 */
        vpunpcklqdq %ymm1, %ymm0, %ymm8   /* [g0e0 g1e0 | g0e2 g1e2] */
        vpunpckhqdq %ymm1, %ymm0, %ymm9   /* [g0e1 g1e1 | g0e3 g1e3] */
        vpunpcklqdq %ymm3, %ymm2, %ymm10  /* [g2e0 g3e0 | g2e2 g3e2] */
        vpunpckhqdq %ymm3, %ymm2, %ymm11  /* [g2e1 g3e1 | g2e3 g3e3] */
        vperm2i128  $0x20, %ymm10, %ymm8, %ymm0   /* ymm0 = e0, lanes = groups */
        vperm2i128  $0x31, %ymm10, %ymm8, %ymm2   /* ymm2 = e2                 */
        vperm2i128  $0x20, %ymm11, %ymm9, %ymm1   /* ymm1 = e1                 */
        vperm2i128  $0x31, %ymm11, %ymm9, %ymm3   /* ymm3 = e3                 */

        /* elements 4..7 */
        vpunpcklqdq %ymm5, %ymm4, %ymm8
        vpunpckhqdq %ymm5, %ymm4, %ymm9
        vpunpcklqdq %ymm7, %ymm6, %ymm10
        vpunpckhqdq %ymm7, %ymm6, %ymm11
        vperm2i128  $0x20, %ymm10, %ymm8, %ymm4   /* ymm4 = e4 */
        vperm2i128  $0x31, %ymm10, %ymm8, %ymm6   /* ymm6 = e6 */
        vperm2i128  $0x20, %ymm11, %ymm9, %ymm5   /* ymm5 = e5 */
        vperm2i128  $0x31, %ymm11, %ymm9, %ymm7   /* ymm7 = e7 */

        /* 19-comparator Batcher network; lane g sorts group g */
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
        VCE %ymm1, %ymm5
        VCE %ymm2, %ymm6
        VCE %ymm3, %ymm7

        VCE %ymm2, %ymm4
        VCE %ymm3, %ymm5

        VCE %ymm1, %ymm2
        VCE %ymm3, %ymm4
        VCE %ymm5, %ymm6

        /* transpose back: columns -> rows, elements 0..3 */
        vpunpcklqdq %ymm1, %ymm0, %ymm8
        vpunpckhqdq %ymm1, %ymm0, %ymm9
        vpunpcklqdq %ymm3, %ymm2, %ymm10
        vpunpckhqdq %ymm3, %ymm2, %ymm11
        vperm2i128  $0x20, %ymm10, %ymm8, %ymm0   /* g0[0..3] */
        vperm2i128  $0x31, %ymm10, %ymm8, %ymm2   /* g2[0..3] */
        vperm2i128  $0x20, %ymm11, %ymm9, %ymm1   /* g1[0..3] */
        vperm2i128  $0x31, %ymm11, %ymm9, %ymm3   /* g3[0..3] */

        /* elements 4..7 */
        vpunpcklqdq %ymm5, %ymm4, %ymm8
        vpunpckhqdq %ymm5, %ymm4, %ymm9
        vpunpcklqdq %ymm7, %ymm6, %ymm10
        vpunpckhqdq %ymm7, %ymm6, %ymm11
        vperm2i128  $0x20, %ymm10, %ymm8, %ymm4   /* g0[4..7] */
        vperm2i128  $0x31, %ymm10, %ymm8, %ymm6   /* g2[4..7] */
        vperm2i128  $0x20, %ymm11, %ymm9, %ymm5   /* g1[4..7] */
        vperm2i128  $0x31, %ymm11, %ymm9, %ymm7   /* g3[4..7] */

        vmovdqu     %ymm0, (%rsi)
        vmovdqu     %ymm4, 32(%rsi)
        vmovdqu     %ymm1, 64(%rsi)
        vmovdqu     %ymm5, 96(%rsi)
        vmovdqu     %ymm2, 128(%rsi)
        vmovdqu     %ymm6, 160(%rsi)
        vmovdqu     %ymm3, 192(%rsi)
        vmovdqu     %ymm7, 224(%rsi)

        add         $256, %rsi
        dec         %rax
        jnz         .Lblk

.Ltail:
        test    %rdx, %rdx
        jz      .Ldone

        .p2align 4
.Lsca:
        /* one remaining group (64 bytes at %rsi), same network, scalar */

        mov     (%rsi),  %r8
        mov     8(%rsi),  %r9
        mov     16(%rsi), %r10
        mov     24(%rsi), %r11
        mov     32(%rsi), %r12
        mov     40(%rsi), %r13
        mov     48(%rsi), %r14
        mov     56(%rsi), %r15

        CE %r8,  %r9
        CE %r10, %r11
        CE %r12, %r13
        CE %r14, %r15

        CE %r8,  %r10
        CE %r9,  %r11
        CE %r12, %r14
        CE %r13, %r15

        CE %r9,  %r10
        CE %r13, %r14

        CE %r8,  %r12
        CE %r9,  %r13
        CE %r10, %r14
        CE %r11, %r15

        CE %r10, %r12
        CE %r11, %r13

        CE %r9,  %r10
        CE %r11, %r12
        CE %r13, %r14

        mov     %r8,  (%rsi)
        mov     %r9,  8(%rsi)
        mov     %r10, 16(%rsi)
        mov     %r11, 24(%rsi)
        mov     %r12, 32(%rsi)
        mov     %r13, 40(%rsi)
        mov     %r14, 48(%rsi)
        mov     %r15, 56(%rsi)

        add     $64, %rsi
        dec     %rdx
        jnz     .Lsca

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        vzeroupper
        ret

        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
