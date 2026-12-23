/* spark_weno: fifth-order WENO-Z reconstruction of 7 primitive variables
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 *   rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
 *   rcx = qm, r8 = qp
 *
 * call-id: 759530
 */

        .section .rodata
        .balign 16
.Labs:                          /* mask that clears the sign bit */
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.Lc1312:                        /* 13/12, exactly rounded */
        .quad   0x3ff1555555555555
.Lcq:
        .double 0.25
.Lone:
        .double 1.0
.Leps:
        .double 1.0e-36
.Lp1:
        .double 0.1
.Lp3:
        .double 0.3
.Lp6:
        .double 0.6
.Lc3:
        .double 3.0
.Lc5:
        .double 5.0
.Lc6:
        .double 6.0
.Lc7:
        .double 7.0
.Lc11:
        .double 11.0

        .text
        .globl  spark_weno
        .type   spark_weno, @function
spark_weno:
        testq   %rdi, %rdi
        jle     .Lret

        subq    $16, %rsp
        movsd   %xmm0, (%rsp)           /* smalldens */
        movsd   %xmm1, 8(%rsp)          /* smallpres */

        movq    %rsi, %r9               /* r9 = &q[7*i]  (cell i-2) */

/* ------------------------------------------------------------------ */
.Lcell:
        movsd   (%rdx), %xmm14          /* f      = flat[i] */
        movsd   .Lone(%rip), %xmm15
        subsd   %xmm14, %xmm15          /* 1 - f  */

        xorl    %r10d, %r10d            /* v = 0 */
.Lvar:
        leaq    (%r9,%r10,8), %r11
        movsd   0(%r11),   %xmm0        /* s0 */
        movsd   56(%r11),  %xmm1        /* s1 */
        movsd   112(%r11), %xmm2        /* s2 */
        movsd   168(%r11), %xmm3        /* s3 */
        movsd   224(%r11), %xmm4        /* s4 */

        /* ---------- b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2 -- */
        movapd  %xmm1, %xmm8
        addsd   %xmm8, %xmm8            /* 2 s1 */
        movapd  %xmm0, %xmm10
        subsd   %xmm8, %xmm10
        addsd   %xmm2, %xmm10           /* t */
        addsd   %xmm8, %xmm8            /* 4 s1 */
        movapd  %xmm0, %xmm11
        subsd   %xmm8, %xmm11
        movapd  %xmm2, %xmm9
        mulsd   .Lc3(%rip), %xmm9       /* 3 s2 */
        addsd   %xmm9, %xmm11           /* u */
        mulsd   %xmm10, %xmm10
        mulsd   %xmm11, %xmm11
        mulsd   .Lc1312(%rip), %xmm10
        mulsd   .Lcq(%rip), %xmm11
        addsd   %xmm11, %xmm10
        movapd  %xmm10, %xmm5           /* b1 */

        /* ---------- b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2 ------- */
        movapd  %xmm2, %xmm8
        addsd   %xmm8, %xmm8            /* 2 s2 */
        movapd  %xmm1, %xmm10
        subsd   %xmm8, %xmm10
        addsd   %xmm3, %xmm10           /* t */
        movapd  %xmm1, %xmm11
        subsd   %xmm3, %xmm11           /* u */
        mulsd   %xmm10, %xmm10
        mulsd   %xmm11, %xmm11
        mulsd   .Lc1312(%rip), %xmm10
        mulsd   .Lcq(%rip), %xmm11
        addsd   %xmm11, %xmm10
        movapd  %xmm10, %xmm6           /* b2 */

        /* ---------- b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2 -- */
        movapd  %xmm3, %xmm8
        addsd   %xmm8, %xmm8            /* 2 s3 */
        movapd  %xmm2, %xmm10
        subsd   %xmm8, %xmm10
        addsd   %xmm4, %xmm10           /* t */
        addsd   %xmm8, %xmm8            /* 4 s3 */
        movapd  %xmm2, %xmm11
        mulsd   .Lc3(%rip), %xmm11      /* 3 s2 */
        subsd   %xmm8, %xmm11
        addsd   %xmm4, %xmm11           /* u */
        mulsd   %xmm10, %xmm10
        mulsd   %xmm11, %xmm11
        mulsd   .Lc1312(%rip), %xmm10
        mulsd   .Lcq(%rip), %xmm11
        addsd   %xmm11, %xmm10
        movapd  %xmm10, %xmm7           /* b3 */

        /* ---------- tau = |b1 - b3| ; c_k = 1 + tau/(b_k + eps) ---- */
        movapd  %xmm5, %xmm8
        subsd   %xmm7, %xmm8
        andpd   .Labs(%rip), %xmm8      /* tau */
        movsd   .Leps(%rip), %xmm10
        addsd   %xmm10, %xmm5
        addsd   %xmm10, %xmm6
        addsd   %xmm10, %xmm7
        movapd  %xmm8, %xmm9
        divsd   %xmm5, %xmm9
        movapd  %xmm8, %xmm10
        divsd   %xmm6, %xmm10
        divsd   %xmm7, %xmm8
        movsd   .Lone(%rip), %xmm11
        addsd   %xmm11, %xmm9
        addsd   %xmm11, %xmm10
        addsd   %xmm11, %xmm8
        movapd  %xmm9,  %xmm5           /* c1 */
        movapd  %xmm10, %xmm6           /* c2 */
        movapd  %xmm8,  %xmm7           /* c3 */

        /* ================= right face ============================= */
        movapd  %xmm5, %xmm8
        mulsd   .Lp1(%rip), %xmm8       /* w1 = 0.1 c1 */
        movapd  %xmm6, %xmm9
        mulsd   .Lp6(%rip), %xmm9       /* w2 = 0.6 c2 */
        movapd  %xmm7, %xmm10
        mulsd   .Lp3(%rip), %xmm10      /* w3 = 0.3 c3 */
        movapd  %xmm8, %xmm11
        addsd   %xmm9,  %xmm11
        addsd   %xmm10, %xmm11
        mulsd   .Lc6(%rip), %xmm11      /* 6 * (w1+w2+w3) */

        /* P1 = 2 s0 - 7 s1 + 11 s2 */
        movapd  %xmm0, %xmm12
        addsd   %xmm12, %xmm12
        movapd  %xmm1, %xmm13
        mulsd   .Lc7(%rip), %xmm13
        subsd   %xmm13, %xmm12
        movapd  %xmm2, %xmm13
        mulsd   .Lc11(%rip), %xmm13
        addsd   %xmm13, %xmm12
        mulsd   %xmm12, %xmm8           /* acc = w1*P1 */

        /* P2 = -s1 + 5 s2 + 2 s3 */
        movapd  %xmm2, %xmm12
        mulsd   .Lc5(%rip), %xmm12
        subsd   %xmm1, %xmm12
        movapd  %xmm3, %xmm13
        addsd   %xmm13, %xmm13
        addsd   %xmm13, %xmm12
        mulsd   %xmm12, %xmm9
        addsd   %xmm9, %xmm8

        /* P3 = 2 s2 + 5 s3 - s4 */
        movapd  %xmm2, %xmm12
        addsd   %xmm12, %xmm12
        movapd  %xmm3, %xmm13
        mulsd   .Lc5(%rip), %xmm13
        addsd   %xmm13, %xmm12
        subsd   %xmm4, %xmm12
        mulsd   %xmm12, %xmm10
        addsd   %xmm10, %xmm8

        divsd   %xmm11, %xmm8           /* right face value */

        /* ================= left face ============================== */
        movapd  %xmm5, %xmm9
        mulsd   .Lp3(%rip), %xmm9       /* u1 = 0.3 c1 */
        movapd  %xmm6, %xmm10
        mulsd   .Lp6(%rip), %xmm10      /* u2 = 0.6 c2 */
        movapd  %xmm7, %xmm11
        mulsd   .Lp1(%rip), %xmm11      /* u3 = 0.1 c3 */
        movapd  %xmm9, %xmm5
        addsd   %xmm10, %xmm5
        addsd   %xmm11, %xmm5
        mulsd   .Lc6(%rip), %xmm5       /* 6 * (u1+u2+u3) */

        /* M1 = -s0 + 5 s1 + 2 s2 */
        movapd  %xmm1, %xmm12
        mulsd   .Lc5(%rip), %xmm12
        subsd   %xmm0, %xmm12
        movapd  %xmm2, %xmm13
        addsd   %xmm13, %xmm13
        addsd   %xmm13, %xmm12
        mulsd   %xmm12, %xmm9           /* acc = u1*M1 */

        /* M2 = 2 s1 + 5 s2 - s3 */
        movapd  %xmm1, %xmm12
        addsd   %xmm12, %xmm12
        movapd  %xmm2, %xmm13
        mulsd   .Lc5(%rip), %xmm13
        addsd   %xmm13, %xmm12
        subsd   %xmm3, %xmm12
        mulsd   %xmm12, %xmm10
        addsd   %xmm10, %xmm9

        /* M3 = 11 s2 - 7 s3 + 2 s4 */
        movapd  %xmm2, %xmm12
        mulsd   .Lc11(%rip), %xmm12
        movapd  %xmm3, %xmm13
        mulsd   .Lc7(%rip), %xmm13
        subsd   %xmm13, %xmm12
        movapd  %xmm4, %xmm13
        addsd   %xmm13, %xmm13
        addsd   %xmm13, %xmm12
        mulsd   %xmm12, %xmm11
        addsd   %xmm11, %xmm9

        divsd   %xmm5, %xmm9            /* left face value */

        /* ================= flattening ============================= */
        movapd  %xmm2, %xmm12
        mulsd   %xmm15, %xmm12          /* (1-f) * s2 */
        mulsd   %xmm14, %xmm8
        addsd   %xmm12, %xmm8           /* right */
        mulsd   %xmm14, %xmm9
        addsd   %xmm12, %xmm9           /* left  */

        /* ---- monotonicity check: (right-s2)*(s2-left) <= 0 ? ----- */
        movapd  %xmm8, %xmm12
        subsd   %xmm2, %xmm12
        movapd  %xmm2, %xmm13
        subsd   %xmm9, %xmm13
        mulsd   %xmm13, %xmm12
        xorpd   %xmm13, %xmm13
        ucomisd %xmm13, %xmm12
        ja      1f
        movapd  %xmm2, %xmm8
        movapd  %xmm2, %xmm9
1:
        movsd   %xmm9, (%rcx,%r10,8)    /* qm[7*i+v] */
        movsd   %xmm8, (%r8,%r10,8)     /* qp[7*i+v] */

        incq    %r10
        cmpq    $7, %r10
        jb      .Lvar

        /* ---------- floors on density (v=0) and pressure (v=4) ---- */
        movsd   (%rsp), %xmm0           /* smalldens */
        movsd   8(%rsp), %xmm1          /* smallpres */

        movsd   (%rcx), %xmm2
        maxsd   %xmm0, %xmm2
        movsd   %xmm2, (%rcx)
        movsd   32(%rcx), %xmm2
        maxsd   %xmm1, %xmm2
        movsd   %xmm2, 32(%rcx)

        movsd   (%r8), %xmm2
        maxsd   %xmm0, %xmm2
        movsd   %xmm2, (%r8)
        movsd   32(%r8), %xmm2
        maxsd   %xmm1, %xmm2
        movsd   %xmm2, 32(%r8)

        addq    $56, %r9
        addq    $56, %rcx
        addq    $56, %r8
        addq    $8, %rdx
        decq    %rdi
        jne     .Lcell

        addq    $16, %rsp
.Lret:
        ret
        .size   spark_weno, .-spark_weno
        .section .note.GNU-stack,"",@progbits
