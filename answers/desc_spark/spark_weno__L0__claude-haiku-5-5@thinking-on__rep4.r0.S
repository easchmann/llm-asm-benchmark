/*
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * Scalar SSE2 implementation (x86-64 SysV, GNU as, AT&T syntax).
 *
 * Register use:
 *   rdi = n, rsi = q, rdx = flat, rcx = qm, r8 = qp
 *   r9  = i (cell index)
 *   r12 = 7*i (element base of cell i)
 *   r13 = v (variable loop counter)
 *   r11 = 7*i + v (element index for the current variable)
 *   smalldens/smallpres and f, 1-f, up are kept in the stack frame.
 *
 * s_k = q[7*(i+k) + v] for k = 0..4, i.e. byte offsets 56*k from (%rsi,%r11,8).
 */

        .text
        .globl  spark_weno
        .type   spark_weno, @function

/* BETA ta, ua : ta = 13/12*ta*ta + 0.25*ua*ua  (result in ta) */
        .macro BETA ta, ua
        mulsd   \ta, \ta
        mulsd   C_13_12(%rip), \ta
        mulsd   \ua, \ua
        mulsd   C_025(%rip), \ua
        addsd   \ua, \ta
        .endm

/* WEIGHT b, tau, tmp : tmp = 1 + tau/(b + 1e-36)  (b is clobbered) */
        .macro WEIGHT b, tau, tmp
        addsd   C_1E36(%rip), \b
        movapd  \tau, \tmp
        divsd   \b, \tmp
        addsd   C_1(%rip), \tmp
        .endm

spark_weno:
        push    %r12
        push    %r13
        sub     $48, %rsp               /* 0: smalldens, 8: smallpres, 16: f, 24: 1-f, 32: up */

        test    %rdi, %rdi
        jle     .Ldone

        movsd   %xmm0, 0(%rsp)
        movsd   %xmm1, 8(%rsp)

        xor     %r9, %r9
        xor     %r12, %r12

.Louter:
        /* f = flat[i], omf = 1 - f */
        movsd   (%rdx,%r9,8), %xmm0
        movsd   %xmm0, 16(%rsp)
        movsd   C_1(%rip), %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, 24(%rsp)

        xor     %r13, %r13
        mov     %r12, %r11

.Linner:
        /* load s0..s4 */
        movsd   (%rsi,%r11,8), %xmm2        /* s0 */
        movsd   56(%rsi,%r11,8), %xmm3      /* s1 */
        movsd   112(%rsi,%r11,8), %xmm4     /* s2 */
        movsd   168(%rsi,%r11,8), %xmm5     /* s3 */
        movsd   224(%rsi,%r11,8), %xmm6     /* s4 */

        /* b1 : t = s0 - 2 s1 + s2 ; u = s0 - 4 s1 + 3 s2 */
        movapd  %xmm3, %xmm7
        mulsd   C_2(%rip), %xmm7
        movapd  %xmm2, %xmm8
        subsd   %xmm7, %xmm8
        addsd   %xmm4, %xmm8
        movapd  %xmm3, %xmm7
        mulsd   C_4(%rip), %xmm7
        movapd  %xmm2, %xmm9
        subsd   %xmm7, %xmm9
        movapd  %xmm4, %xmm7
        mulsd   C_3(%rip), %xmm7
        addsd   %xmm7, %xmm9
        BETA    %xmm8, %xmm9                /* xmm8 = b1 */

        /* b2 : t = s1 - 2 s2 + s3 ; u = s1 - s3 */
        movapd  %xmm4, %xmm7
        mulsd   C_2(%rip), %xmm7
        movapd  %xmm3, %xmm10
        subsd   %xmm7, %xmm10
        addsd   %xmm5, %xmm10
        movapd  %xmm3, %xmm11
        subsd   %xmm5, %xmm11
        BETA    %xmm10, %xmm11              /* xmm10 = b2 */

        /* b3 : t = s2 - 2 s3 + s4 ; u = 3 s2 - 4 s3 + s4 */
        movapd  %xmm5, %xmm7
        mulsd   C_2(%rip), %xmm7
        movapd  %xmm4, %xmm12
        subsd   %xmm7, %xmm12
        addsd   %xmm6, %xmm12
        movapd  %xmm4, %xmm11
        mulsd   C_3(%rip), %xmm11
        movapd  %xmm5, %xmm7
        mulsd   C_4(%rip), %xmm7
        subsd   %xmm7, %xmm11
        addsd   %xmm6, %xmm11
        BETA    %xmm12, %xmm11              /* xmm12 = b3 */

        /* tau = |b1 - b3| */
        movapd  %xmm8, %xmm13
        subsd   %xmm12, %xmm13
        andpd   ABSMASK(%rip), %xmm13

        /* W1 = 1 + tau/(b1+eps) -> xmm14 ; W2 -> xmm9 ; W3 -> xmm7 */
        WEIGHT  %xmm8, %xmm13, %xmm14
        WEIGHT  %xmm10, %xmm13, %xmm9
        WEIGHT  %xmm12, %xmm13, %xmm7

        /* ---------- up ---------- */
        movapd  %xmm14, %xmm8
        mulsd   C_01(%rip), %xmm8           /* a1 = 0.1*W1 */
        movapd  %xmm9, %xmm10
        mulsd   C_06(%rip), %xmm10          /* a2 = 0.6*W2 */
        movapd  %xmm7, %xmm11
        mulsd   C_03(%rip), %xmm11          /* a3 = 0.3*W3 */
        movapd  %xmm8, %xmm13
        addsd   %xmm10, %xmm13
        addsd   %xmm11, %xmm13              /* sum */
        movsd   C_1(%rip), %xmm12
        divsd   %xmm13, %xmm12              /* inv */
        mulsd   %xmm12, %xmm8               /* inv*a1 */
        mulsd   %xmm12, %xmm10              /* inv*a2 */
        mulsd   %xmm12, %xmm11              /* inv*a3 */

        /* P1 = 2/6 s0 - 7/6 s1 + 11/6 s2 */
        movapd  %xmm2, %xmm12
        mulsd   C_2_6(%rip), %xmm12
        movapd  %xmm3, %xmm15
        mulsd   C_7_6(%rip), %xmm15
        subsd   %xmm15, %xmm12
        movapd  %xmm4, %xmm15
        mulsd   C_11_6(%rip), %xmm15
        addsd   %xmm15, %xmm12
        mulsd   %xmm8, %xmm12               /* T1 */

        /* P2 = -1/6 s1 + 5/6 s2 + 2/6 s3 */
        movapd  %xmm4, %xmm0
        mulsd   C_5_6(%rip), %xmm0
        movapd  %xmm3, %xmm15
        mulsd   C_1_6(%rip), %xmm15
        subsd   %xmm15, %xmm0
        movapd  %xmm5, %xmm15
        mulsd   C_2_6(%rip), %xmm15
        addsd   %xmm15, %xmm0
        mulsd   %xmm10, %xmm0               /* T2 */

        /* P3 = 2/6 s2 + 5/6 s3 - 1/6 s4 */
        movapd  %xmm4, %xmm1
        mulsd   C_2_6(%rip), %xmm1
        movapd  %xmm5, %xmm15
        mulsd   C_5_6(%rip), %xmm15
        addsd   %xmm15, %xmm1
        movapd  %xmm6, %xmm15
        mulsd   C_1_6(%rip), %xmm15
        subsd   %xmm15, %xmm1
        mulsd   %xmm11, %xmm1               /* T3 */

        addsd   %xmm0, %xmm12
        addsd   %xmm1, %xmm12               /* up_raw */
        mulsd   16(%rsp), %xmm12            /* f*up_raw */
        movapd  %xmm4, %xmm0
        mulsd   24(%rsp), %xmm0             /* (1-f)*s2 */
        addsd   %xmm0, %xmm12               /* up */
        movsd   %xmm12, 32(%rsp)            /* save up */

        /* ---------- um ---------- */
        movapd  %xmm14, %xmm8
        mulsd   C_03(%rip), %xmm8           /* a1 = 0.3*W1 */
        movapd  %xmm9, %xmm10
        mulsd   C_06(%rip), %xmm10          /* a2 = 0.6*W2 */
        movapd  %xmm7, %xmm11
        mulsd   C_01(%rip), %xmm11          /* a3 = 0.1*W3 */
        movapd  %xmm8, %xmm13
        addsd   %xmm10, %xmm13
        addsd   %xmm11, %xmm13              /* sum */
        movsd   C_1(%rip), %xmm12
        divsd   %xmm13, %xmm12              /* inv */
        mulsd   %xmm12, %xmm8
        mulsd   %xmm12, %xmm10
        mulsd   %xmm12, %xmm11

        /* Q1 = -1/6 s0 + 5/6 s1 + 2/6 s2 */
        movapd  %xmm3, %xmm0
        mulsd   C_5_6(%rip), %xmm0
        movapd  %xmm2, %xmm15
        mulsd   C_1_6(%rip), %xmm15
        subsd   %xmm15, %xmm0
        movapd  %xmm4, %xmm15
        mulsd   C_2_6(%rip), %xmm15
        addsd   %xmm15, %xmm0
        mulsd   %xmm8, %xmm0                /* T1 */

        /* Q2 = 2/6 s1 + 5/6 s2 - 1/6 s3 */
        movapd  %xmm3, %xmm1
        mulsd   C_2_6(%rip), %xmm1
        movapd  %xmm4, %xmm15
        mulsd   C_5_6(%rip), %xmm15
        addsd   %xmm15, %xmm1
        movapd  %xmm5, %xmm15
        mulsd   C_1_6(%rip), %xmm15
        subsd   %xmm15, %xmm1
        mulsd   %xmm10, %xmm1               /* T2 */

        /* Q3 = 11/6 s2 - 7/6 s3 + 2/6 s4 */
        movapd  %xmm4, %xmm15
        mulsd   C_11_6(%rip), %xmm15
        movapd  %xmm5, %xmm2
        mulsd   C_7_6(%rip), %xmm2
        subsd   %xmm2, %xmm15
        movapd  %xmm6, %xmm2
        mulsd   C_2_6(%rip), %xmm2
        addsd   %xmm2, %xmm15
        mulsd   %xmm11, %xmm15              /* T3 */

        addsd   %xmm1, %xmm0
        addsd   %xmm15, %xmm0               /* um_raw */
        mulsd   16(%rsp), %xmm0             /* f*um_raw */
        movapd  %xmm4, %xmm1
        mulsd   24(%rsp), %xmm1             /* (1-f)*s2 */
        addsd   %xmm1, %xmm0                /* um */

        /* monotonicity limiter: if ((up - s2)*(s2 - um) <= 0) up = um = s2 */
        movsd   32(%rsp), %xmm12            /* up */
        movapd  %xmm12, %xmm1
        subsd   %xmm4, %xmm1                /* up - s2 */
        movapd  %xmm4, %xmm2
        subsd   %xmm0, %xmm2                /* s2 - um */
        mulsd   %xmm2, %xmm1                /* product */
        xorpd   %xmm2, %xmm2
        comisd  %xmm1, %xmm2                /* 0 vs product */
        jb      2f                          /* 0 < product: keep values */
        movapd  %xmm4, %xmm12
        movapd  %xmm4, %xmm0
2:
        movsd   %xmm12, (%r8,%r11,8)        /* qp */
        movsd   %xmm0, (%rcx,%r11,8)        /* qm */

        add     $1, %r11
        add     $1, %r13
        cmp     $7, %r13
        jb      .Linner

        /* clamp density and pressure of qp and qm (cell i, base r12) */
        movsd   (%r8,%r12,8), %xmm0
        maxsd   0(%rsp), %xmm0
        movsd   %xmm0, (%r8,%r12,8)

        movsd   32(%r8,%r12,8), %xmm0
        maxsd   8(%rsp), %xmm0
        movsd   %xmm0, 32(%r8,%r12,8)

        movsd   (%rcx,%r12,8), %xmm0
        maxsd   0(%rsp), %xmm0
        movsd   %xmm0, (%rcx,%r12,8)

        movsd   32(%rcx,%r12,8), %xmm0
        maxsd   8(%rsp), %xmm0
        movsd   %xmm0, 32(%rcx,%r12,8)

        add     $1, %r9
        add     $7, %r12
        cmp     %rdi, %r9
        jl      .Louter

.Ldone:
        add     $48, %rsp
        pop     %r13
        pop     %r12
        ret

        .size   spark_weno, .-spark_weno

/* ---------------- constants ---------------- */
        .section .rodata
        .p2align 4
ABSMASK:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
C_13_12:  .double 1.0833333333333333
C_025:    .double 0.25
C_1E36:   .double 1.0e-36
C_1:      .double 1.0
C_2:      .double 2.0
C_3:      .double 3.0
C_4:      .double 4.0
C_01:     .double 0.1
C_06:     .double 0.6
C_03:     .double 0.3
C_1_6:    .double 0.16666666666666666
C_2_6:    .double 0.3333333333333333
C_5_6:    .double 0.8333333333333334
C_7_6:    .double 1.1666666666666667
C_11_6:   .double 1.8333333333333333

        .section .note.GNU-stack,"",@progbits
