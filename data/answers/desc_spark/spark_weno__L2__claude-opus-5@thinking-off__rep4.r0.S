/* spark_weno: WENO-Z reconstruction, x86-64 AVX implementation */

    .text
    .globl spark_weno
    .type spark_weno, @function

/*
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * rdi = n
 * rsi = q      (points at cell -2, 7 doubles per cell)
 * rdx = flat
 * xmm0 = smalldens
 * xmm1 = smallpres
 * rcx = qm
 * r8  = qp
 */

spark_weno:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone

    /* Save smalldens / smallpres broadcast into high regs */
    vmovsd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm0, -8(%rsp)          /* scratch below frame not needed; keep in regs */
    /* keep smalldens in xmm14, smallpres in xmm15 (scalar) */
    vmovapd %xmm0, %xmm14
    vmovapd %xmm1, %xmm15

    /* Pointers:
     *   r9  = q + 0*7*8  -> cell i-2 base (starts at cell -2 for i=0)
     *   advance by 56 each iteration
     */
    mov     %rsi, %r9                /* base = &q[0] which is cell -2 */
    xor     %r10, %r10               /* i = 0 */
    mov     %rdi, %r11               /* n */

    /* r12 = qm, r13 = qp, r14 = flat */
    mov     %rcx, %r12
    mov     %r8,  %r13
    mov     %rdx, %r14

.Lcell_loop:
    /* load flat_i broadcast */
    vbroadcastsd (%r14), %ymm13      /* f */

    /* variable index loop: v = 0..6, process 4 at a time? Variables are
     * strided by 1 within a cell, cells strided by 56 bytes.
     * We vectorize across variables: load 4 consecutive doubles of each of
     * the 5 cells (v=0..3), then the remaining 3 (v=4..6) with a masked /
     * separate pass using the last 4 (v=3..6) overlapping, writing only 3.
     *
     * Simpler: do two passes. Pass A handles v=0..3 (ymm, 4 lanes).
     * Pass B handles v=3..6 (ymm, 4 lanes) but only stores lanes 1..3
     * (i.e. v=4..6).
     */

    xor     %rbx, %rbx               /* pass counter: 0 then 1 */
    mov     $0, %r15                 /* byte offset of first variable: 0 then 24 */

.Lpass_loop:
    /* cell bases: q_{i-2} = r9 + r15, then +56 each */
    lea     (%r9,%r15), %rax
    vmovupd (%rax), %ymm0            /* a = q_{i-2} */
    vmovupd 56(%rax), %ymm1          /* b = q_{i-1} */
    vmovupd 112(%rax), %ymm2         /* c = q_i   */
    vmovupd 168(%rax), %ymm3         /* d = q_{i+1} */
    vmovupd 224(%rax), %ymm4         /* e = q_{i+2} */

    /* ---- smoothness indicators ---- */
    /* t1 = a - 2b + c */
    vaddpd  %ymm1, %ymm1, %ymm5      /* 2b */
    vsubpd  %ymm5, %ymm0, %ymm5      /* a - 2b */
    vaddpd  %ymm2, %ymm5, %ymm5      /* t1 */
    /* t2 = a - 4b + 3c */
    vmulpd  .Lc4(%rip), %ymm1, %ymm6 /* 4b */
    vsubpd  %ymm6, %ymm0, %ymm6      /* a - 4b */
    vmulpd  .Lc3(%rip), %ymm2, %ymm7 /* 3c */
    vaddpd  %ymm7, %ymm6, %ymm6      /* t2 */
    /* beta1 = 13/12 t1^2 + 1/4 t2^2 */
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  .Lc13_12(%rip), %ymm5, %ymm5
    vmulpd  .Lc1_4(%rip), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm8      /* beta1 */

    /* t1 = b - 2c + d */
    vaddpd  %ymm2, %ymm2, %ymm5
    vsubpd  %ymm5, %ymm1, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    /* t2 = b - d */
    vsubpd  %ymm3, %ymm1, %ymm6
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  .Lc13_12(%rip), %ymm5, %ymm5
    vmulpd  .Lc1_4(%rip), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm9      /* beta2 */

    /* t1 = c - 2d + e */
    vaddpd  %ymm3, %ymm3, %ymm5
    vsubpd  %ymm5, %ymm2, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    /* t2 = 3c - 4d + e */
    vmulpd  .Lc3(%rip), %ymm2, %ymm6
    vmulpd  .Lc4(%rip), %ymm3, %ymm7
    vsubpd  %ymm7, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  .Lc13_12(%rip), %ymm5, %ymm5
    vmulpd  .Lc1_4(%rip), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm10     /* beta3 */

    /* tau5 = |beta1 - beta3| */
    vsubpd  %ymm10, %ymm8, %ymm11
    vandpd  .Labsmask(%rip), %ymm11, %ymm11   /* tau5 */

    /* r_k = 1 + tau5/(beta_k + eps) */
    vmovapd .Leps(%rip), %ymm12
    vaddpd  %ymm12, %ymm8, %ymm5     /* beta1+eps */
    vaddpd  %ymm12, %ymm9, %ymm6     /* beta2+eps */
    vaddpd  %ymm12, %ymm10, %ymm7    /* beta3+eps */
    vdivpd  %ymm5, %ymm11, %ymm5     /* tau/b1 */
    vdivpd  %ymm6, %ymm11, %ymm6
    vdivpd  %ymm7, %ymm11, %ymm7
    vmovapd .Lone(%rip), %ymm12
    vaddpd  %ymm12, %ymm5, %ymm5     /* r1 */
    vaddpd  %ymm12, %ymm6, %ymm6     /* r2 */
    vaddpd  %ymm12, %ymm7, %ymm7     /* r3 */

    /* Save r1,r2,r3 : ymm5,ymm6,ymm7 */

    /* ---------- plus side (right face) ---------- */
    /* alpha+ = (0.1, 0.6, 0.3) * r */
    vmulpd  .Lc0_1(%rip), %ymm5, %ymm8
    vmulpd  .Lc0_6(%rip), %ymm6, %ymm9
    vmulpd  .Lc0_3(%rip), %ymm7, %ymm10
    vaddpd  %ymm9, %ymm8, %ymm11
    vaddpd  %ymm10, %ymm11, %ymm11   /* sum */
    /* normalize: divide each by sum -> use reciprocal via one divide */
    vdivpd  %ymm11, %ymm12, %ymm11   /* 1/sum   (ymm12 == 1.0) */
    vmulpd  %ymm11, %ymm8, %ymm8     /* w1 */
    vmulpd  %ymm11, %ymm9, %ymm9     /* w2 */
    vmulpd  %ymm11, %ymm10, %ymm10   /* w3 */

    /* P1 = 1/3 a - 7/6 b + 11/6 c */
    vmulpd  .Lc1_3(%rip), %ymm0, %ymm11
    vmulpd  .Lc7_6(%rip), %ymm1, %ymm12
    vsubpd  %ymm12, %ymm11, %ymm11
    vmulpd  .Lc11_6(%rip), %ymm2, %ymm12
    vaddpd  %ymm12, %ymm11, %ymm11   /* P1 */
    vmulpd  %ymm8, %ymm11, %ymm8     /* w1*P1 */

    /* P2 = -1/6 b + 5/6 c + 1/3 d */
    vmulpd  .Lc1_6(%rip), %ymm1, %ymm11
    vmulpd  .Lc5_6(%rip), %ymm2, %ymm12
    vsubpd  %ymm11, %ymm12, %ymm11
    vmulpd  .Lc1_3(%rip), %ymm3, %ymm12
    vaddpd  %ymm12, %ymm11, %ymm11   /* P2 */
    vmulpd  %ymm9, %ymm11, %ymm9

    /* P3 = 1/3 c + 5/6 d - 1/6 e */
    vmulpd  .Lc1_3(%rip), %ymm2, %ymm11
    vmulpd  .Lc5_6(%rip), %ymm3, %ymm12
    vaddpd  %ymm12, %ymm11, %ymm11
    vmulpd  .Lc1_6(%rip), %ymm4, %ymm12
    vsubpd  %ymm12, %ymm11, %ymm11   /* P3 */
    vmulpd  %ymm10, %ymm11, %ymm10

    vaddpd  %ymm9, %ymm8, %ymm8
    vaddpd  %ymm10, %ymm8, %ymm8     /* sum_k w+_k P_k */

    /* u+ = f*S + (1-f)*c */
    vmovapd .Lone(%rip), %ymm12
    vsubpd  %ymm13, %ymm12, %ymm11   /* 1-f */
    vmulpd  %ymm13, %ymm8, %ymm8
    vmulpd  %ymm11, %ymm2, %ymm11
    vaddpd  %ymm11, %ymm8, %ymm8     /* up  */

    /* ---------- minus side (left face) ---------- */
    vmulpd  .Lc0_3(%rip), %ymm5, %ymm9
    vmulpd  .Lc0_6(%rip), %ymm6, %ymm10
    vmulpd  .Lc0_1(%rip), %ymm7, %ymm7
    vaddpd  %ymm10, %ymm9, %ymm11
    vaddpd  %ymm7, %ymm11, %ymm11
    vdivpd  %ymm11, %ymm12, %ymm11
    vmulpd  %ymm11, %ymm9, %ymm9     /* w1 */
    vmulpd  %ymm11, %ymm10, %ymm10   /* w2 */
    vmulpd  %ymm11, %ymm7, %ymm7     /* w3 */

    /* M1 = -1/6 a + 5/6 b + 1/3 c */
    vmulpd  .Lc5_6(%rip), %ymm1, %ymm11
    vmulpd  .Lc1_6(%rip), %ymm0, %ymm12
    vsubpd  %ymm12, %ymm11, %ymm11
    vmulpd  .Lc1_3(%rip), %ymm2, %ymm12
    vaddpd  %ymm12, %ymm11, %ymm11   /* M1 */
    vmulpd  %ymm9, %ymm11, %ymm9

    /* M2 = 1/3 b + 5/6 c - 1/6 d */
    vmulpd  .Lc1_3(%rip), %ymm1, %ymm11
    vmulpd  .Lc5_6(%rip), %ymm2, %ymm12
    vaddpd  %ymm12, %ymm11, %ymm11
    vmulpd  .Lc1_6(%rip), %ymm3, %ymm12
    vsubpd  %ymm12, %ymm11, %ymm11   /* M2 */
    vmulpd  %ymm10, %ymm11, %ymm10

    /* M3 = 11/6 c - 7/6 d + 1/3 e */
    vmulpd  .Lc11_6(%rip), %ymm2, %ymm11
    vmulpd  .Lc7_6(%rip), %ymm3, %ymm12
    vsubpd  %ymm12, %ymm11, %ymm11
    vmulpd  .Lc1_3(%rip), %ymm4, %ymm12
    vaddpd  %ymm12, %ymm11, %ymm11   /* M3 */
    vmulpd  %ymm7, %ymm11, %ymm7

    vaddpd  %ymm10, %ymm9, %ymm9
    vaddpd  %ymm7, %ymm9, %ymm9      /* sum_k w-_k M_k */

    vmovapd .Lone(%rip), %ymm12
    vsubpd  %ymm13, %ymm12, %ymm11   /* 1-f */
    vmulpd  %ymm13, %ymm9, %ymm9
    vmulpd  %ymm11, %ymm2, %ymm11
    vaddpd  %ymm11, %ymm9, %ymm9     /* um */

    /* monotonicity test: (up - c)*(c - um) <= 0  -> both = c */
    vsubpd  %ymm2, %ymm8, %ymm10     /* up - c */
    vsubpd  %ymm9, %ymm2, %ymm11     /* c - um */
    vmulpd  %ymm11, %ymm10, %ymm10   /* product */
    vxorpd  %ymm11, %ymm11, %ymm11
    /* mask = (product > 0) ? all ones : 0 ; NaN product -> false -> use c */
    vcmppd  $14, %ymm11, %ymm10, %ymm10   /* _CMP_GT_OS : product > 0 */
    vblendvpd %ymm10, %ymm8, %ymm2, %ymm8
    vblendvpd %ymm10, %ymm9, %ymm2, %ymm9

    /* ---- store ---- */
    /* offsets: pass 0 -> store 4 lanes at +0 ; pass 1 -> store lanes 1..3 at +32 */
    test    %rbx, %rbx
    jnz     .Lstore_pass1

    vmovupd %ymm8, (%r13)            /* qp[7i + 0..3] */
    vmovupd %ymm9, (%r12)            /* qm[7i + 0..3] */

    mov     $1, %rbx
    mov     $24, %r15                /* v = 3 .. 6 */
    jmp     .Lpass_loop

.Lstore_pass1:
    /* lanes 1,2,3 of ymm8/ymm9 go to indices 4,5,6 */
    vextractf128 $1, %ymm8, %xmm10   /* lanes 2,3 */
    vextractf128 $1, %ymm9, %xmm11
    vpermilpd $1, %xmm8, %xmm12      /* lane1 of ymm8 into low of xmm12 */
    vmovsd  %xmm12, 32(%r13)
    vmovupd %xmm10, 40(%r13)
    vpermilpd $1, %xmm9, %xmm12
    vmovsd  %xmm12, 32(%r12)
    vmovupd %xmm11, 40(%r12)

    /* ---- clamps: rho = max(smalldens, rho) at v=0, p = max(smallpres,p) at v=4 ---- */
    vmovsd  (%r13), %xmm0
    vmaxsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13)
    vmovsd  32(%r13), %xmm0
    vmaxsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r13)

    vmovsd  (%r12), %xmm0
    vmaxsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12)
    vmovsd  32(%r12), %xmm0
    vmaxsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%r12)

    /* advance */
    add     $56, %r9
    add     $8, %r14
    add     $56, %r12
    add     $56, %r13
    inc     %r10
    cmp     %r11, %r10
    jl      .Lcell_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .align 32
.Lone:      .double 1.0, 1.0, 1.0, 1.0
.Lc3:       .double 3.0, 3.0, 3.0, 3.0
.Lc4:       .double 4.0, 4.0, 4.0, 4.0
.Lc13_12:   .double 1.0833333333333333, 1.0833333333333333, 1.0833333333333333, 1.0833333333333333
.Lc1_4:     .double 0.25, 0.25, 0.25, 0.25
.Lc1_3:     .double 0.3333333333333333, 0.3333333333333333, 0.3333333333333333, 0.3333333333333333
.Lc1_6:     .double 0.16666666666666666, 0.16666666666666666, 0.16666666666666666, 0.16666666666666666
.Lc5_6:     .double 0.8333333333333334, 0.8333333333333334, 0.8333333333333334, 0.8333333333333334
.Lc7_6:     .double 1.1666666666666667, 1.1666666666666667, 1.1666666666666667, 1.1666666666666667
.Lc11_6:    .double 1.8333333333333333, 1.8333333333333333, 1.8333333333333333, 1.8333333333333333
.Lc0_1:     .double 0.1, 0.1, 0.1, 0.1
.Lc0_3:     .double 0.3, 0.3, 0.3, 0.3
.Lc0_6:     .double 0.6, 0.6, 0.6, 0.6
.Leps:      .double 1e-36, 1e-36, 1e-36, 1e-36
.Labsmask:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
