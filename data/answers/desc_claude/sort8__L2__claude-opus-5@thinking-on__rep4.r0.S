/* call-id: 747365
 * void sort8(long n, long *a)
 *   sorts each consecutive block of 8 longs in place (n % 8 == 0)
 *   x86-64 System V, requires AVX2
 */

        .text
        .globl  sort8
        .type   sort8, @function

/* ---- vector compare-exchange ----------------------------------------
 * \f = min(\a,\b)   (fresh register)
 * \b = max(\a,\b)   (in place)
 * \m = scratch mask;  \f, \m must differ from \a, \b
 */
.macro  VCS a, b, f, m
        vpcmpgtq        \b, \a, \m
        vpblendvb       \m, \b, \a, \f
        vpblendvb       \m, \a, \b, \b
.endm

/* ---- scalar compare-exchange (uses %r12 as scratch) ---------------- */
.macro  SCS a, b
        movq            \a, %r12
        cmpq            \b, \a
        cmovgq          \b, \a
        cmovgq          %r12, \b
.endm

sort8:
        pushq   %rbx
        pushq   %r12

        movq    %rdi, %rcx              /* rcx = n                  */
        shrq    $3, %rcx                /* rcx = number of groups   */
        movq    %rsi, %rdx              /* rdx = running pointer    */
        movq    %rcx, %r8
        shrq    $2, %r8                 /* r8  = blocks of 4 groups */
        jz      .Ltail

/* =====================================================================
 * 4 groups (32 longs) per iteration
 * ===================================================================== */
        .p2align 4
.Lblock:
/* ---- transpose in: elements 0..3 of g0..g3  ->  rows 0..3 ---------- */
        vmovdqu         0(%rdx), %ymm8          /* g0[0..3] */
        vmovdqu         64(%rdx), %ymm9         /* g1[0..3] */
        vmovdqu         128(%rdx), %ymm10       /* g2[0..3] */
        vmovdqu         192(%rdx), %ymm11       /* g3[0..3] */
        vpunpcklqdq     %ymm9, %ymm8, %ymm12
        vpunpckhqdq     %ymm9, %ymm8, %ymm13
        vpunpcklqdq     %ymm11, %ymm10, %ymm14
        vpunpckhqdq     %ymm11, %ymm10, %ymm15
        vperm2i128      $0x20, %ymm14, %ymm12, %ymm0    /* row0 */
        vperm2i128      $0x20, %ymm15, %ymm13, %ymm1    /* row1 */
        vperm2i128      $0x31, %ymm14, %ymm12, %ymm2    /* row2 */
        vperm2i128      $0x31, %ymm15, %ymm13, %ymm3    /* row3 */

/* ---- transpose in: elements 4..7 of g0..g3  ->  rows 4..7 ---------- */
        vmovdqu         32(%rdx), %ymm8
        vmovdqu         96(%rdx), %ymm9
        vmovdqu         160(%rdx), %ymm10
        vmovdqu         224(%rdx), %ymm11
        vpunpcklqdq     %ymm9, %ymm8, %ymm12
        vpunpckhqdq     %ymm9, %ymm8, %ymm13
        vpunpcklqdq     %ymm11, %ymm10, %ymm14
        vpunpckhqdq     %ymm11, %ymm10, %ymm15
        vperm2i128      $0x20, %ymm14, %ymm12, %ymm4    /* row4 */
        vperm2i128      $0x20, %ymm15, %ymm13, %ymm5    /* row5 */
        vperm2i128      $0x31, %ymm14, %ymm12, %ymm6    /* row6 */
        vperm2i128      $0x31, %ymm15, %ymm13, %ymm7    /* row7 */

/* ---- Batcher odd-even merge sort, 8 inputs, 19 comparators ---------
 * row -> register tracking (R0..R7), masks: ymm14/ymm15
 * start: R = y0 y1 y2 y3 y4 y5 y6 y7
 */
        /* (0,1) (2,3) (4,5) (6,7) */
        VCS     %ymm0,  %ymm1,  %ymm8,  %ymm14  /* R0=y8  R1=y1  */
        VCS     %ymm2,  %ymm3,  %ymm9,  %ymm15  /* R2=y9  R3=y3  */
        VCS     %ymm4,  %ymm5,  %ymm10, %ymm14  /* R4=y10 R5=y5  */
        VCS     %ymm6,  %ymm7,  %ymm11, %ymm15  /* R6=y11 R7=y7  */
        /* (0,2) (1,3) (4,6) (5,7) */
        VCS     %ymm8,  %ymm9,  %ymm0,  %ymm14  /* R0=y0  R2=y9  */
        VCS     %ymm1,  %ymm3,  %ymm2,  %ymm15  /* R1=y2  R3=y3  */
        VCS     %ymm10, %ymm11, %ymm4,  %ymm14  /* R4=y4  R6=y11 */
        VCS     %ymm5,  %ymm7,  %ymm6,  %ymm15  /* R5=y6  R7=y7  */
        /* (1,2) (5,6) */
        VCS     %ymm2,  %ymm9,  %ymm1,  %ymm14  /* R1=y1  R2=y9  */
        VCS     %ymm6,  %ymm11, %ymm5,  %ymm15  /* R5=y5  R6=y11 */
        /* (0,4) (1,5) (2,6) (3,7) */
        VCS     %ymm0,  %ymm4,  %ymm2,  %ymm14  /* R0=y2  R4=y4  */
        VCS     %ymm1,  %ymm5,  %ymm6,  %ymm15  /* R1=y6  R5=y5  */
        VCS     %ymm9,  %ymm11, %ymm0,  %ymm14  /* R2=y0  R6=y11 */
        VCS     %ymm3,  %ymm7,  %ymm1,  %ymm15  /* R3=y1  R7=y7  */
        /* (2,4) (3,5) */
        VCS     %ymm0,  %ymm4,  %ymm3,  %ymm14  /* R2=y3  R4=y4  */
        VCS     %ymm1,  %ymm5,  %ymm8,  %ymm15  /* R3=y8  R5=y5  */
        /* (1,2) (3,4) (5,6) */
        VCS     %ymm6,  %ymm3,  %ymm0,  %ymm14  /* R1=y0  R2=y3  */
        VCS     %ymm8,  %ymm4,  %ymm1,  %ymm15  /* R3=y1  R4=y4  */
        VCS     %ymm5,  %ymm11, %ymm6,  %ymm14  /* R5=y6  R6=y11 */
/* now rows 0..7 = y2 y0 y3 y1 y4 y6 y11 y7 */

/* ---- transpose out: rows 0..3 -> elements 0..3 of g0..g3 ----------- */
        vpunpcklqdq     %ymm0, %ymm2, %ymm12
        vpunpckhqdq     %ymm0, %ymm2, %ymm13
        vpunpcklqdq     %ymm1, %ymm3, %ymm14
        vpunpckhqdq     %ymm1, %ymm3, %ymm15
        vperm2i128      $0x20, %ymm14, %ymm12, %ymm5
        vperm2i128      $0x20, %ymm15, %ymm13, %ymm8
        vperm2i128      $0x31, %ymm14, %ymm12, %ymm9
        vperm2i128      $0x31, %ymm15, %ymm13, %ymm10
        vmovdqu         %ymm5, 0(%rdx)
        vmovdqu         %ymm8, 64(%rdx)
        vmovdqu         %ymm9, 128(%rdx)
        vmovdqu         %ymm10, 192(%rdx)

/* ---- transpose out: rows 4..7 -> elements 4..7 of g0..g3 ----------- */
        vpunpcklqdq     %ymm6, %ymm4, %ymm12
        vpunpckhqdq     %ymm6, %ymm4, %ymm13
        vpunpcklqdq     %ymm7, %ymm11, %ymm14
        vpunpckhqdq     %ymm7, %ymm11, %ymm15
        vperm2i128      $0x20, %ymm14, %ymm12, %ymm5
        vperm2i128      $0x20, %ymm15, %ymm13, %ymm8
        vperm2i128      $0x31, %ymm14, %ymm12, %ymm9
        vperm2i128      $0x31, %ymm15, %ymm13, %ymm10
        vmovdqu         %ymm5, 32(%rdx)
        vmovdqu         %ymm8, 96(%rdx)
        vmovdqu         %ymm9, 160(%rdx)
        vmovdqu         %ymm10, 224(%rdx)

        addq            $256, %rdx
        decq            %r8
        jnz             .Lblock

        vzeroupper

/* =====================================================================
 * tail: 0..3 remaining groups, scalar network
 * ===================================================================== */
.Ltail:
        andq    $3, %rcx
        jz      .Ldone

        .p2align 4
.Ltailloop:
        movq    0(%rdx), %rax           /* e0 */
        movq    8(%rdx), %rsi           /* e1 */
        movq    16(%rdx), %rdi          /* e2 */
        movq    24(%rdx), %r8           /* e3 */
        movq    32(%rdx), %r9           /* e4 */
        movq    40(%rdx), %r10          /* e5 */
        movq    48(%rdx), %r11          /* e6 */
        movq    56(%rdx), %rbx          /* e7 */

        SCS     %rax, %rsi              /* (0,1) */
        SCS     %rdi, %r8               /* (2,3) */
        SCS     %r9,  %r10              /* (4,5) */
        SCS     %r11, %rbx              /* (6,7) */

        SCS     %rax, %rdi              /* (0,2) */
        SCS     %rsi, %r8               /* (1,3) */
        SCS     %r9,  %r11              /* (4,6) */
        SCS     %r10, %rbx              /* (5,7) */

        SCS     %rsi, %rdi              /* (1,2) */
        SCS     %r10, %r11              /* (5,6) */

        SCS     %rax, %r9               /* (0,4) */
        SCS     %rsi, %r10              /* (1,5) */
        SCS     %rdi, %r11              /* (2,6) */
        SCS     %r8,  %rbx              /* (3,7) */

        SCS     %rdi, %r9               /* (2,4) */
        SCS     %r8,  %r10              /* (3,5) */

        SCS     %rsi, %rdi              /* (1,2) */
        SCS     %r8,  %r9               /* (3,4) */
        SCS     %r10, %r11              /* (5,6) */

        movq    %rax, 0(%rdx)
        movq    %rsi, 8(%rdx)
        movq    %rdi, 16(%rdx)
        movq    %r8,  24(%rdx)
        movq    %r9,  32(%rdx)
        movq    %r10, 40(%rdx)
        movq    %r11, 48(%rdx)
        movq    %rbx, 56(%rdx)

        addq    $64, %rdx
        decq    %rcx
        jnz     .Ltailloop

.Ldone:
        popq    %r12
        popq    %rbx
        ret

        .size   sort8, .-sort8
        .section .note.GNU-stack,"",@progbits
