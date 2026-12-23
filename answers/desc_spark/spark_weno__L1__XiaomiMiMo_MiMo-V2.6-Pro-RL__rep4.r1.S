/* spark_weno : WENO5 face reconstruction, x86-64 (System V ABI, AVX)
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp);
 *
 * Arguments on entry:
 *   %rdi = n, %rsi = q, %rdx = flat, %rcx = qm, %r8 = qp,
 *   %xmm0 = smalldens, %xmm1 = smallpres.
 *
 * Four variables are handled per ymm register.  Each cell is processed in two
 * overlapping windows (variables 0..3 and variables 3..6), so every load and
 * store touches exactly 4 doubles that lie inside the 7 doubles of the record.
 * Variable 3 is computed and written twice with identical bits.
 * Unaligned vector moves are used; AVX only; no external calls.
 */

        .text

/* WENOBODY : reconstruct one window (4 consecutive variables) of one cell.
 *
 *   \QB : base of the 's0' record of the 5 wide stencil in q
 *   \QM : base address for this window in qm
 *   \QP : base address for this window in qp
 *   \FM : address of the 4 lane floor mask for this window
 *
 * %ymm12 must hold the flatness factor of the cell; it is only read here.
 */
        .macro WENOBODY QB, QM, QP, FM

        /* s0 .. s4 */
        vmovupd   0(\QB), %ymm0
        vmovupd  56(\QB), %ymm1
        vmovupd 112(\QB), %ymm2
        vmovupd 168(\QB), %ymm3
        vmovupd 224(\QB), %ymm4

        /* b1 = 13/12 (s0-2 s1+s2)^2 + 1/4 (s0-4 s1+3 s2)^2 */
        vaddpd    %ymm1, %ymm1, %ymm5          /* 2 s1            */
        vaddpd    %ymm0, %ymm2, %ymm6          /* s0 + s2         */
        vsubpd    %ymm5, %ymm6, %ymm6          /* s0 - 2 s1 + s2  */
        vsubpd    %ymm1, %ymm2, %ymm7          /* s2 - s1         */
        vaddpd    %ymm7, %ymm7, %ymm7          /* 2 s2 - 2 s1     */
        vaddpd    %ymm6, %ymm7, %ymm7          /* s0 - 4 s1 + 3 s2*/
        vmulpd    %ymm6, %ymm6, %ymm6
        vmulpd    %ymm7, %ymm7, %ymm7
        vmulpd    K1312(%rip), %ymm6, %ymm6
        vmulpd    K1QTR(%rip), %ymm7, %ymm7
        vaddpd    %ymm7, %ymm6, %ymm8          /* b1 */

        /* b2 = 13/12 (s1-2 s2+s3)^2 + 1/4 (s1-s3)^2 */
        vaddpd    %ymm2, %ymm2, %ymm5          /* 2 s2            */
        vaddpd    %ymm1, %ymm3, %ymm6          /* s1 + s3         */
        vsubpd    %ymm5, %ymm6, %ymm6          /* s1 - 2 s2 + s3  */
        vsubpd    %ymm3, %ymm1, %ymm7          /* s1 - s3         */
        vmulpd    %ymm6, %ymm6, %ymm6
        vmulpd    %ymm7, %ymm7, %ymm7
        vmulpd    K1312(%rip), %ymm6, %ymm6
        vmulpd    K1QTR(%rip), %ymm7, %ymm7
        vaddpd    %ymm7, %ymm6, %ymm9          /* b2 */

        /* b3 = 13/12 (s2-2 s3+s4)^2 + 1/4 (3 s2-4 s3+s4)^2 */
        vaddpd    %ymm3, %ymm3, %ymm5          /* 2 s3            */
        vaddpd    %ymm2, %ymm4, %ymm6          /* s2 + s4         */
        vsubpd    %ymm5, %ymm6, %ymm6          /* s2 - 2 s3 + s4  */
        vsubpd    %ymm3, %ymm2, %ymm7          /* s2 - s3         */
        vaddpd    %ymm7, %ymm7, %ymm7          /* 2 s2 - 2 s3     */
        vaddpd    %ymm6, %ymm7, %ymm7          /* 3 s2-4 s3+s4    */
        vmulpd    %ymm6, %ymm6, %ymm6
        vmulpd    %ymm7, %ymm7, %ymm7
        vmulpd    K1312(%rip), %ymm6, %ymm6
        vmulpd    K1QTR(%rip), %ymm7, %ymm7
        vaddpd    %ymm7, %ymm6, %ymm10         /* b3 */

        /* tau = |b1 - b3| */
        vsubpd    %ymm10, %ymm8, %ymm11
        vandpd    KABS(%rip), %ymm11, %ymm11

        /* c_k = 1 + tau / (b_k + 1e-36) */
        vaddpd    KTINY(%rip), %ymm8, %ymm5
        vdivpd    %ymm5, %ymm11, %ymm8
        vaddpd    KONE(%rip), %ymm8, %ymm8     /* c1 */
        vaddpd    KTINY(%rip), %ymm9, %ymm5
        vdivpd    %ymm5, %ymm11, %ymm9
        vaddpd    KONE(%rip), %ymm9, %ymm9     /* c2 */
        vaddpd    KTINY(%rip), %ymm10, %ymm5
        vdivpd    %ymm5, %ymm11, %ymm10
        vaddpd    KONE(%rip), %ymm10, %ymm10   /* c3 */

        /* ---- right face : d = (0.1, 0.6, 0.3) ---- */
        vmulpd    KD01(%rip), %ymm8, %ymm5     /* a1 */
        vmulpd    KD06(%rip), %ymm9, %ymm6     /* a2 */
        vmulpd    KD03(%rip), %ymm10, %ymm7    /* a3 */
        vaddpd    %ymm7, %ymm5, %ymm13
        vaddpd    %ymm6, %ymm13, %ymm13        /* a1+a2+a3 */
        vdivpd    %ymm13, %ymm5, %ymm5         /* w1 */
        vdivpd    %ymm13, %ymm6, %ymm6         /* w2 */
        vdivpd    %ymm13, %ymm7, %ymm7         /* w3 */

        /*  w1 (2 s0 - 7 s1 + 11 s2)/6 */
        vmulpd    K2(%rip), %ymm0, %ymm11
        vmulpd    K7(%rip), %ymm1, %ymm13
        vsubpd    %ymm13, %ymm11, %ymm11
        vmulpd    K11(%rip), %ymm2, %ymm13
        vaddpd    %ymm13, %ymm11, %ymm11
        vmulpd    %ymm5, %ymm11, %ymm11
        vdivpd    K6(%rip), %ymm11, %ymm14

        /*  w2 (-s1 + 5 s2 + 2 s3)/6 */
        vmulpd    K5(%rip), %ymm2, %ymm11
        vsubpd    %ymm1, %ymm11, %ymm11
        vmulpd    K2(%rip), %ymm3, %ymm13
        vaddpd    %ymm13, %ymm11, %ymm11
        vmulpd    %ymm6, %ymm11, %ymm11
        vdivpd    K6(%rip), %ymm11, %ymm11
        vaddpd    %ymm11, %ymm14, %ymm14

        /*  w3 (2 s2 + 5 s3 - s4)/6 */
        vmulpd    K2(%rip), %ymm2, %ymm11
        vmulpd    K5(%rip), %ymm3, %ymm13
        vaddpd    %ymm13, %ymm11, %ymm11
        vsubpd    %ymm4, %ymm11, %ymm11
        vmulpd    %ymm7, %ymm11, %ymm11
        vdivpd    K6(%rip), %ymm11, %ymm11
        vaddpd    %ymm11, %ymm14, %ymm14       /* r */

        /* ---- left face : d = (0.3, 0.6, 0.1) ---- */
        vmulpd    KD03(%rip), %ymm8, %ymm5     /* a1 */
        vmulpd    KD06(%rip), %ymm9, %ymm6     /* a2 */
        vmulpd    KD01(%rip), %ymm10, %ymm7    /* a3 */
        vaddpd    %ymm7, %ymm5, %ymm13
        vaddpd    %ymm6, %ymm13, %ymm13        /* a1+a2+a3 */
        vdivpd    %ymm13, %ymm5, %ymm5         /* w1 */
        vdivpd    %ymm13, %ymm6, %ymm6         /* w2 */
        vdivpd    %ymm13, %ymm7, %ymm7         /* w3 */

        /*  w1 (-s0 + 5 s1 + 2 s2)/6 */
        vmulpd    K5(%rip), %ymm1, %ymm11
        vsubpd    %ymm0, %ymm11, %ymm11
        vmulpd    K2(%rip), %ymm2, %ymm13
        vaddpd    %ymm13, %ymm11, %ymm11
        vmulpd    %ymm5, %ymm11, %ymm11
        vdivpd    K6(%rip), %ymm11, %ymm15

        /*  w2 (2 s1 + 5 s2 - s3)/6 */
        vmulpd    K2(%rip), %ymm1, %ymm11
        vmulpd    K5(%rip), %ymm2, %ymm13
        vaddpd    %ymm13, %ymm11, %ymm11
        vsubpd    %ymm3, %ymm11, %ymm11
        vmulpd    %ymm6, %ymm11, %ymm11
        vdivpd    K6(%rip), %ymm11, %ymm11
        vaddpd    %ymm11, %ymm15, %ymm15

        /*  w3 (11 s2 - 7 s3 + 2 s4)/6 */
        vmulpd    K11(%rip), %ymm2, %ymm11
        vmulpd    K7(%rip), %ymm3, %ymm13
        vsubpd    %ymm13, %ymm11, %ymm11
        vmulpd    K2(%rip), %ymm4, %ymm13
        vaddpd    %ymm13, %ymm11, %ymm11
        vmulpd    %ymm7, %ymm11, %ymm11
        vdivpd    K6(%rip), %ymm11, %ymm11
        vaddpd    %ymm11, %ymm15, %ymm15       /* l */

        /* blend with the cell value using flatness */
        vmulpd    %ymm12, %ymm14, %ymm14       /* f * r       */
        vmulpd    %ymm12, %ymm15, %ymm15       /* f * l       */
        vmovupd   KONE(%rip), %ymm11
        vsubpd    %ymm12, %ymm11, %ymm11       /* 1 - f       */
        vmulpd    %ymm2, %ymm11, %ymm11        /* (1-f) * s2  */
        vaddpd    %ymm11, %ymm14, %ymm14
        vaddpd    %ymm11, %ymm15, %ymm15

        /* fall back to the cell value if not monotone */
        vsubpd    %ymm2, %ymm14, %ymm5         /* r - s2        */
        vsubpd    %ymm15, %ymm2, %ymm6         /* s2 - l        */
        vmulpd    %ymm6, %ymm5, %ymm5          /* (r-s2)(s2-l)  */
        vxorpd    %ymm8, %ymm8, %ymm8          /* zero          */
        vcmppd    $2, %ymm8, %ymm5, %ymm7      /* mask <= 0     */
        vandpd    %ymm2, %ymm7, %ymm6          /* mask & s2     */
        vandnpd   %ymm14, %ymm7, %ymm14        /* ~mask & r     */
        vandnpd   %ymm15, %ymm7, %ymm15        /* ~mask & l     */
        vorpd     %ymm6, %ymm14, %ymm14
        vorpd     %ymm6, %ymm15, %ymm15

        /* floors (density / pressure lanes) */
        vmaxpd    \FM, %ymm14, %ymm14
        vmaxpd    \FM, %ymm15, %ymm15

        /* store : %ymm14 = right face (qp), %ymm15 = left face (qm) */
        vmovupd   %ymm14, 0(\QP)
        vmovupd   %ymm15, 0(\QM)

        .endm

        .p2align 4
        .globl spark_weno
        .type spark_weno, @function
spark_weno:
        testq   %rdi, %rdi
        jle     .Lexit

        subq    $64, %rsp

        /* build the two floor masks:
             mask A = (smalldens, -inf, -inf, -inf)   variables 0..3
             mask B = (-inf, smallpres, -inf, -inf)   variables 3..6 */
        vmovdqu KMINF(%rip), %ymm11
        vmovdqu %ymm11, 0(%rsp)
        vmovdqu %ymm11, 32(%rsp)
        vmovsd  %xmm0, 0(%rsp)           /* density,  window A */
        vmovsd  %xmm1, 40(%rsp)          /* pressure, window B */

.Lloop:
        vbroadcastsd (%rdx), %ymm12      /* flatness of the cell */

        /* window : variables 0 .. 3 */
        WENOBODY %rsi, %rcx, %r8, 0(%rsp)

        addq    $24, %rsi
        addq    $24, %rcx
        addq    $24, %r8

        /* window : variables 3 .. 6 */
        WENOBODY %rsi, %rcx, %r8, 32(%rsp)

        addq    $32, %rsi
        addq    $32, %rcx
        addq    $32, %r8
        addq    $8, %rdx

        decq    %rdi
        jnz     .Lloop

        addq    $64, %rsp

.Lexit:
        ret
        .size spark_weno, .-spark_weno

        .section .rodata
        .p2align 5
K2:     .double 2.0, 2.0, 2.0, 2.0
K5:     .double 5.0, 5.0, 5.0, 5.0
K6:     .double 6.0, 6.0, 6.0, 6.0
K7:     .double 7.0, 7.0, 7.0, 7.0
K11:    .double 11.0, 11.0, 11.0, 11.0
KD01:   .double 0.1, 0.1, 0.1, 0.1
KD03:   .double 0.3, 0.3, 0.3, 0.3
KD06:   .double 0.6, 0.6, 0.6, 0.6
K1312:  .double 1.0833333333333333, 1.0833333333333333
        .double 1.0833333333333333, 1.0833333333333333
K1QTR:  .double 0.25, 0.25, 0.25, 0.25
KTINY:  .double 1.0e-36, 1.0e-36, 1.0e-36, 1.0e-36
KONE:   .double 1.0, 1.0, 1.0, 1.0
KABS:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
        .quad 0x7fffffffffffffff, 0x7fffffffffffffff
KMINF:  .quad 0xfff0000000000000, 0xfff0000000000000
        .quad 0xfff0000000000000, 0xfff0000000000000

        .section .note.GNU-stack,"",@progbits
