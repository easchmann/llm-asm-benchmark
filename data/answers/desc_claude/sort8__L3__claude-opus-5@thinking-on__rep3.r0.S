/* call-id: 711278
 * void sort8(long n, long *a)
 *   Sorts each consecutive group of 8 longs of a[] in ascending order, in place.
 *
 *   Main loop: 4 groups (32 longs) at a time.  The 4 groups are loaded as
 *   8 rows of 4 elements, transposed with two 4x4 64-bit transposes so that
 *   ymmI holds element I of all 4 groups, then a 19-comparator sorting
 *   network (Batcher odd-even merge for n=8) is applied with signed 64-bit
 *   min/max built from vpcmpgtq + vblendvpd, then transposed back.
 *
 *   Tail (< 4 groups left): scalar network using cmov.
 */

        .text

/* ---- vector compare-exchange: x := min(x,y), y := max(x,y) ------------- */
.macro  VCX x, y, m, t
        vpcmpgtq   \y, \x, \m          /* m = (x > y) */
        vblendvpd  \m, \x, \y, \t      /* t = m ? x : y  = max */
        vblendvpd  \m, \y, \x, \x      /* x = m ? y : x  = min */
        vmovapd    \t, \y
.endm

/* ---- 4x4 transpose of 64-bit elements --------------------------------- */
.macro  T4 r0, r1, r2, r3, t0, t1, t2, t3
        vunpcklpd  \r1, \r0, \t0
        vunpckhpd  \r1, \r0, \t1
        vunpcklpd  \r3, \r2, \t2
        vunpckhpd  \r3, \r2, \t3
        vperm2f128 $0x20, \t2, \t0, \r0
        vperm2f128 $0x20, \t3, \t1, \r1
        vperm2f128 $0x31, \t2, \t0, \r2
        vperm2f128 $0x31, \t3, \t1, \r3
.endm

/* ---- scalar compare-exchange (uses %rbp as scratch) ------------------- */
.macro  SCX x, y
        movq    \x, %rbp
        cmpq    \y, \x
        cmovg   \y, \x
        cmovg   %rbp, \y
.endm

        .globl  sort8
        .type   sort8, @function
sort8:
        pushq   %rbx
        pushq   %rbp

        testq   %rdi, %rdi
        jle     .Ldone
        leaq    (%rsi,%rdi,8), %rdi        /* rdi = end pointer */

/* ======================= vector loop: 4 groups ======================== */
.Lvloop:
        movq    %rdi, %rax
        subq    %rsi, %rax
        cmpq    $256, %rax
        jb      .Lscalar

        vmovupd   0(%rsi), %ymm0           /* g0[0..3] */
        vmovupd  64(%rsi), %ymm1           /* g1[0..3] */
        vmovupd 128(%rsi), %ymm2           /* g2[0..3] */
        vmovupd 192(%rsi), %ymm3           /* g3[0..3] */
        vmovupd  32(%rsi), %ymm4           /* g0[4..7] */
        vmovupd  96(%rsi), %ymm5           /* g1[4..7] */
        vmovupd 160(%rsi), %ymm6           /* g2[4..7] */
        vmovupd 224(%rsi), %ymm7           /* g3[4..7] */

        /* ymmI  <-  element I of each of the 4 groups */
        T4 %ymm0,%ymm1,%ymm2,%ymm3, %ymm8,%ymm9,%ymm10,%ymm11
        T4 %ymm4,%ymm5,%ymm6,%ymm7, %ymm8,%ymm9,%ymm10,%ymm11

        /* ---- sorting network (19 comparators) ---- */
        VCX %ymm0,%ymm1,%ymm8,%ymm9
        VCX %ymm2,%ymm3,%ymm10,%ymm11
        VCX %ymm4,%ymm5,%ymm12,%ymm13
        VCX %ymm6,%ymm7,%ymm14,%ymm15

        VCX %ymm0,%ymm2,%ymm8,%ymm9
        VCX %ymm1,%ymm3,%ymm10,%ymm11
        VCX %ymm4,%ymm6,%ymm12,%ymm13
        VCX %ymm5,%ymm7,%ymm14,%ymm15

        VCX %ymm1,%ymm2,%ymm8,%ymm9
        VCX %ymm5,%ymm6,%ymm10,%ymm11

        VCX %ymm0,%ymm4,%ymm8,%ymm9
        VCX %ymm1,%ymm5,%ymm10,%ymm11
        VCX %ymm2,%ymm6,%ymm12,%ymm13
        VCX %ymm3,%ymm7,%ymm14,%ymm15

        VCX %ymm2,%ymm4,%ymm8,%ymm9
        VCX %ymm3,%ymm5,%ymm10,%ymm11

        VCX %ymm1,%ymm2,%ymm8,%ymm9
        VCX %ymm3,%ymm4,%ymm10,%ymm11
        VCX %ymm5,%ymm6,%ymm12,%ymm13

        /* transpose back to row (group) order */
        T4 %ymm0,%ymm1,%ymm2,%ymm3, %ymm8,%ymm9,%ymm10,%ymm11
        T4 %ymm4,%ymm5,%ymm6,%ymm7, %ymm8,%ymm9,%ymm10,%ymm11

        vmovupd %ymm0,   0(%rsi)
        vmovupd %ymm1,  64(%rsi)
        vmovupd %ymm2, 128(%rsi)
        vmovupd %ymm3, 192(%rsi)
        vmovupd %ymm4,  32(%rsi)
        vmovupd %ymm5,  96(%rsi)
        vmovupd %ymm6, 160(%rsi)
        vmovupd %ymm7, 224(%rsi)

        addq    $256, %rsi
        jmp     .Lvloop

/* =================== scalar tail: one group at a time ================== */
.Lscalar:
        cmpq    %rdi, %rsi
        jae     .Ldone
.Lsloop:
        movq     0(%rsi), %rax            /* 0 */
        movq     8(%rsi), %rcx            /* 1 */
        movq    16(%rsi), %rdx            /* 2 */
        movq    24(%rsi), %r8             /* 3 */
        movq    32(%rsi), %r9             /* 4 */
        movq    40(%rsi), %r10            /* 5 */
        movq    48(%rsi), %r11            /* 6 */
        movq    56(%rsi), %rbx            /* 7 */

        SCX %rax,%rcx
        SCX %rdx,%r8
        SCX %r9,%r10
        SCX %r11,%rbx

        SCX %rax,%rdx
        SCX %rcx,%r8
        SCX %r9,%r11
        SCX %r10,%rbx

        SCX %rcx,%rdx
        SCX %r10,%r11

        SCX %rax,%r9
        SCX %rcx,%r10
        SCX %rdx,%r11
        SCX %r8,%rbx

        SCX %rdx,%r9
        SCX %r8,%r10

        SCX %rcx,%rdx
        SCX %r8,%r9
        SCX %r10,%r11

        movq    %rax,  0(%rsi)
        movq    %rcx,  8(%rsi)
        movq    %rdx, 16(%rsi)
        movq    %r8,  24(%rsi)
        movq    %r9,  32(%rsi)
        movq    %r10, 40(%rsi)
        movq    %r11, 48(%rsi)
        movq    %rbx, 56(%rsi)

        addq    $64, %rsi
        cmpq    %rdi, %rsi
        jb      .Lsloop

.Ldone:
        vzeroupper
        popq    %rbp
        popq    %rbx
        ret

        .size   sort8, .-sort8
        .section .note.GNU-stack,"",@progbits
