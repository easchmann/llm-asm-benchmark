/*
 * void sort8(long n, long *a)
 *
 * System V () cdecl-like : n in %rdi, a in %rsi.
 * n is a positive multiple of 8, n > 0.
 *
 * Each group of 8 consecutive longs is sorted in place with the
 * 19-comparator network
 *   0-1 2-3 4-5 6-7 | 0-2 1-3 4-6 5-7 | 1-2 5-6 | 0-4 3-7 |
 *   1-5 2-6 | 1-4 3-6 | 2-4 3-5 | 3-4
 *
 * Main (AVX2) loop: 4 groups (32 qwords) at a time.  The 8 rows of 4 groups
 * are transposed so that register Zi holds value vi of all 4 groups, then the
 * network is run on the 8 vector registers (lane-wise identical work for all
 * 4 groups), then the transpose is inverted and the rows are stored.
 *
 * Vector register assignment for value indices 0..7:
 *     v0 -> ymm0   v1 -> ymm2   v2 -> ymm4   v3 -> ymm6
 *     v4 -> ymm1   v5 -> ymm3   v6 -> ymm5   v7 -> ymm7
 *              ymm8  = scratch (x+y)
 *              ymm9  = scratch (compare mask)
 *              ymm10, ymm11 = scratch (transpose)
 *
 * Scalar tail (1..3 remaining groups) is done in GPRs:
 *   v0 -> %rax  v1 -> %rbx  v2 -> %rcx  v3 -> %rdi
 *   v4 -> %r8   v5 -> %r9   v6 -> %r10  v7 -> %r11
 *              %r12 = scratch, %rsi = pointer, %rdx = # of groups left
 */

        .text
        .globl  sort8
        .type   sort8, @function

        /* compare-exchange of two 4-lane (256 bit) values x (low index, i.e.
           receives the minimum) and y (high index, receives the maximum). */
        .macro  cvec x, y
        vpcmpgtq  \x, \y, %ymm9        /* ymm9 = (y > x) ? -1 : 0        */
        vpaddq    \y, \x, %ymm8        /* ymm8 = x + y   (mod 2^64)      */
        vpblendvb %ymm9, \x, \y, \y    /* y = max(x, y)                  */
        vpsubq    \y, %ymm8, \x        /* x = (x+y) - max = min          */
        .endm

        /* compare-exchange of two scalar 64-bit values in x / y.
           x is the low index (ends with the minimum), y the high index. */
        .macro  csc x, y
        cmpq      \y, \x
        movq      \x, %r12
        cmovgq    \y, \x
        cmovgq    %r12, \y
        .endm

        .p2align 4
sort8:
        pushq   %rbx                       /* used by the scalar tail    */
        pushq   %r12

        movq    %rdi, %rdx                 /* groups = n / 8             */
        shrq    $3, %rdx
        movq    %rdx, %rcx
        shrq    $2, %rcx                   /* # of 4-group chunks        */
        andq    $3, %rdx                   /* # of remaining groups      */
        testq   %rcx, %rcx
        je      .Ltail

        .p2align 4
.Lchunk:
        /* ---- load 4 groups: 8 rows of 4 qwords -------------------------- */
        vmovdqu   0(%rsi), %ymm0           /* R0 = g0[v0..v3]           */
        vmovdqu  32(%rsi), %ymm1           /* R1 = g0[v4..v7]           */
        vmovdqu  64(%rsi), %ymm2           /* R2 = g1[v0..v3]           */
        vmovdqu  96(%rsi), %ymm3           /* R3 = g1[v4..v7]           */
        vmovdqu 128(%rsi), %ymm4           /* R4 = g2[v0..v3]           */
        vmovdqu 160(%rsi), %ymm5           /* R5 = g2[v4..v7]           */
        vmovdqu 192(%rsi), %ymm6           /* R6 = g3[v0..v3]           */
        vmovdqu 224(%rsi), %ymm7           /* R7 = g3[v4..v7]           */

        /* ---- transpose: value v_i of the 4 groups in register Zi -------- */
        vunpcklpd  %ymm2, %ymm0, %ymm8     /* (R0[0],R2[0],R0[2],R2[2]) */
        vunpckhpd  %ymm2, %ymm0, %ymm9     /* (R0[1],R2[1],R0[3],R2[3]) */
        vunpcklpd  %ymm6, %ymm4, %ymm10    /* (R4[0],R6[0],R4[2],R6[2]) */
        vunpckhpd  %ymm6, %ymm4, %ymm11    /* (R4[1],R6[1],R4[3],R6[3]) */
        vperm2f128 $0x00, %ymm10, %ymm8, %ymm0   /* Z0 (v0) -> ymm0     */
        vperm2f128 $0x11, %ymm10, %ymm8, %ymm4   /* Z2 (v2) -> ymm4     */
        vperm2f128 $0x00, %ymm11, %ymm9, %ymm2   /* Z1 (v1) -> ymm2     */
        vperm2f128 $0x11, %ymm11, %ymm9, %ymm6   /* Z3 (v3) -> ymm6     */

        vunpcklpd  %ymm3, %ymm1, %ymm8     /* (R1[0],R3[0],R1[2],R3[2]) */
        vunpckhpd  %ymm3, %ymm1, %ymm9     /* (R1[1],R3[1],R1[3],R3[3]) */
        vunpcklpd  %ymm7, %ymm5, %ymm10    /* (R5[0],R7[0],R5[2],R7[2]) */
        vunpckhpd  %ymm7, %ymm5, %ymm11    /* (R5[1],R7[1],R5[3],R7[3]) */
        vperm2f128 $0x00, %ymm10, %ymm8, %ymm1   /* Z4 (v4) -> ymm1     */
        vperm2f128 $0x11, %ymm10, %ymm8, %ymm5   /* Z6 (v6) -> ymm5     */
        vperm2f128 $0x00, %ymm11, %ymm9, %ymm3   /* Z5 (v5) -> ymm3     */
        vperm2f128 $0x11, %ymm11, %ymm9, %ymm7   /* Z7 (v7) -> ymm7     */

        /* ---- 19 compare-exchange operations -------------
           index -> register: 0=ymm0 1=ymm2 2=ymm4 3=ymm6 4=ymm1 5=ymm3
                               6=ymm5 7=ymm7
           cvec reg_i, reg_j : min goes to reg_i, max to reg_j */
        cvec %ymm0, %ymm2                       /* (0,1) */
        cvec %ymm4, %ymm6                       /* (2,3) */
        cvec %ymm1, %ymm3                       /* (4,5) */
        cvec %ymm5, %ymm7                       /* (6,7) */
        cvec %ymm0, %ymm4                       /* (0,2) */
        cvec %ymm2, %ymm6                       /* (1,3) */
        cvec %ymm1, %ymm5                       /* (4,6) */
        cvec %ymm3, %ymm7                       /* (5,7) */
        cvec %ymm2, %ymm4                       /* (1,2) */
        cvec %ymm3, %ymm5                       /* (5,6) */
        cvec %ymm0, %ymm1                       /* (0,4) */
        cvec %ymm6, %ymm7                       /* (3,7) */
        cvec %ymm2, %ymm3                       /* (1,5) */
        cvec %ymm4, %ymm5                       /* (2,6) */
        cvec %ymm2, %ymm1                       /* (1,4) */
        cvec %ymm6, %ymm5                       /* (3,6) */
        cvec %ymm4, %ymm1                       /* (2,4) */
        cvec %ymm6, %ymm3                       /* (3,5) */
        cvec %ymm6, %ymm1                       /* (3,4) */

        /* ---- transpose back and store: values v0..v3 -------------------- */
        vunpcklpd  %ymm2, %ymm0, %ymm8         /* (A0[0],A1[0],A0[2],A1[2]) */
        vunpcklpd  %ymm6, %ymm4, %ymm9         /* (A2[0],A3[0],A2[2],A3[2]) */
        vunpckhpd  %ymm2, %ymm0, %ymm10        /* (A0[1],A1[1],A0[3],A1[3]) */
        vunpckhpd  %ymm6, %ymm4, %ymm11        /* (A2[1],A3[1],A2[3],A3[3]) */
        vperm2f128 $0x00, %ymm9, %ymm8, %ymm0   /* g0[v0..v3] */
        vmovdqu   %ymm0,   0(%rsi)
        vperm2f128 $0x11, %ymm9, %ymm8, %ymm0   /* g2[v0..v3] */
        vmovdqu   %ymm0, 128(%rsi)
        vperm2f128 $0x00, %ymm11, %ymm10, %ymm0 /* g1[v0..v3] */
        vmovdqu   %ymm0,  64(%rsi)
        vperm2f128 $0x11, %ymm11, %ymm10, %ymm0 /* g3[v0..v3] */
        vmovdqu   %ymm0, 192(%rsi)

        /* ---- transpose back and store: values v4..v7 -------------------- */
        vunpcklpd  %ymm3, %ymm1, %ymm8         /* (A4[0],A5[0],A4[2],A5[2]) */
        vunpcklpd  %ymm7, %ymm5, %ymm9         /* (A6[0],A7[0],A6[2],A7[2]) */
        vunpckhpd  %ymm3, %ymm1, %ymm10        /* (A4[1],A5[1],A4[3],A5[3]) */
        vunpckhpd  %ymm7, %ymm5, %ymm11        /* (A6[1],A7[1],A6[3],A7[3]) */
        vperm2f128 $0x00, %ymm9, %ymm8, %ymm0   /* g0[v4..v7] */
        vmovdqu   %ymm0,  32(%rsi)
        vperm2f128 $0x11, %ymm9, %ymm8, %ymm0   /* g2[v4..v7] */
        vmovdqu   %ymm0, 160(%rsi)
        vperm2f128 $0x00, %ymm11, %ymm10, %ymm0 /* g1[v4..v7] */
        vmovdqu   %ymm0,  96(%rsi)
        vperm2f128 $0x11, %ymm11, %ymm10, %ymm0 /* g3[v4..v7] */
        vmovdqu   %ymm0, 224(%rsi)

        addq    $256, %rsi                   /* 4 groups * 8 * 8 bytes    */
        decq    %rcx
        jnz     .Lchunk

        .p2align 4
.Ltail:
        /* ---- 1..3 groups left: scalar network ------------- */
        testq   %rdx, %rdx
        je      .Ldone

.Lgroup:
        movq   0(%rsi), %rax
        movq   8(%rsi), %rbx
        movq  16(%rsi), %rcx
        movq  24(%rsi), %rdi
        movq  32(%rsi), %r8
        movq  40(%rsi), %r9
        movq  48(%rsi), %r10
        movq  56(%rsi), %r11

        /* index -> register: 0=rax 1=rbx 2=rcx 3=rdi
                             4=r8  5=r9  6=r10 7=r11 */
        csc %rax, %rbx                       /* (0,1) */
        csc %rcx, %rdi                       /* (2,3) */
        csc %r8,  %r9                        /* (4,5) */
        csc %r10, %r11                       /* (6,7) */
        csc %rax, %rcx                       /* (0,2) */
        csc %rbx, %rdi                       /* (1,3) */
        csc %r8,  %r10                       /* (4,6) */
        csc %r9,  %r11                       /* (5,7) */
        csc %rbx, %rcx                       /* (1,2) */
        csc %r9,  %r10                       /* (5,6) */
        csc %rax, %r8                        /* (0,4) */
        csc %rdi, %r11                       /* (3,7) */
        csc %rbx, %r9                        /* (1,5) */
        csc %rcx, %r10                       /* (2,6) */
        csc %rbx, %r8                        /* (1,4) */
        csc %rdi, %r10                       /* (3,6) */
        csc %rcx, %r8                        /* (2,4) */
        csc %rdi, %r9                        /* (3,5) */
        csc %rdi, %r8                        /* (3,4) */

        movq    %rax,  0(%rsi)
        movq    %rbx,  8(%rsi)
        movq    %rcx, 16(%rsi)
        movq    %rdi, 24(%rsi)
        movq    %r8,  32(%rsi)
        movq    %r9,  40(%rsi)
        movq    %r10, 48(%rsi)
        movq    %r11, 56(%rsi)

        addq    $64, %rsi
        decq    %rdx
        jnz     .Lgroup

.Ldone:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret

        .size   sort8, .-sort8
