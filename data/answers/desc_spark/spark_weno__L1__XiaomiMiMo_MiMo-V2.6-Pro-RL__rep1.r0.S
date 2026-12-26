/*
 * x86-64 implementation (System V AMD64 ABI, GNU assembler, AT&T syntax)
 *
 *   void spark_weno(long n, const double *q, const double *flat,
 *                   double smalldens, double smallpres,
 *                   double *qm, double *qp);
 *
 * arguments: rdi = n, rsi = q, rdx = flat,
 *            xmm0 = smalldens, xmm1 = smallpres, rcx = qm, r8 = qp
 *
 * q holds n+4 cells (-2 .. n+1), 7 doubles per cell:
 *   value v of cell i  ->  q[7*(i+2)+v]
 *
 * Two variables of adjacent cells (v, v+1) are adjacent in memory, so they
 * are processed together with 128-bit loads/stores; the last variable (v = 6)
 * is processed with scalar operations (its neighbours sit past the end of
 * the arrays).
 */

        .text
        .globl  spark_weno
        .type   spark_weno, @function
        .p2align 4
spark_weno:
        subq    $16, %rsp
        vmovsd  %xmm0, 0(%rsp)                 /* smalldens */
        vmovsd  %xmm1, 8(%rsp)                 /* smallpres */

        testq   %rdi, %rdi
        jz      .Ldone

        /* per cell:
         *   rsi = q + 56*i                (cell base of cell i)
         *   rdx = flat + 8*i
         *   rcx = qm + 56*i
         *   r8  = qp + 56*i
         */
.Lcell:
        movq    %rsi, %r9                       /* r9 = rsi + 16*p */
        movl    $3, %r10d                       /* variable pairs (0,1)(2,3)(4,5) */

/* ======================= two variables at once ======================= */
.Lpair:
        vmovupd  (%r9), %xmm0                   /* s0 */
        vmovupd  56(%r9), %xmm1                 /* s1 */
        vmovupd  112(%r9), %xmm2                /* s2 */
        vmovupd  168(%r9), %xmm3                /* s3 */
        vmovupd  224(%r9), %xmm4                /* s4 */

        /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
        vmulpd  c2(%rip), %xmm1, %xmm5          /* 2*s1            */
        vsubpd  %xmm5, %xmm0, %xmm6             /* s0 - 2*s1       */
        vaddpd  %xmm2, %xmm6, %xmm6             /* T1              */
        vmulpd  %xmm6, %xmm6, %xmm6             /* T1^2            */
        vmulpd  c1312(%rip), %xmm6, %xmm5       /* 13/12 * T1^2    */
        vmulpd  c4(%rip), %xmm1, %xmm7          /* 4*s1            */
        vsubpd  %xmm7, %xmm0, %xmm8             /* s0 - 4*s1       */
        vmulpd  c3(%rip), %xmm2, %xmm9          /* 3*s2            */
        vaddpd  %xmm9, %xmm8, %xmm8             /* T2              */
        vmulpd  %xmm8, %xmm8, %xmm8             /* T2^2            */
        vmulpd  c14(%rip), %xmm8, %xmm8         /* 1/4 * T2^2      */
        vaddpd  %xmm8, %xmm5, %xmm5             /* b1              */

        /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
        vmulpd  c2(%rip), %xmm2, %xmm6          /* 2*s2            */
        vsubpd  %xmm6, %xmm1, %xmm7             /* s1 - 2*s2       */
        vaddpd  %xmm3, %xmm7, %xmm7             /* T3              */
        vmulpd  %xmm7, %xmm7, %xmm7
        vmulpd  c1312(%rip), %xmm7, %xmm7
        vsubpd  %xmm3, %xmm1, %xmm8             /* T4 = s1 - s3    */
        vmulpd  %xmm8, %xmm8, %xmm8
        vmulpd  c14(%rip), %xmm8, %xmm8
        vaddpd  %xmm8, %xmm7, %xmm7             /* b2              */

        /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
        vmulpd  c2(%rip), %xmm3, %xmm6          /* 2*s3            */
        vsubpd  %xmm6, %xmm2, %xmm8             /* s2 - 2*s3       */
        vaddpd  %xmm4, %xmm8, %xmm8             /* T5              */
        vmulpd  %xmm8, %xmm8, %xmm8
        vmulpd  c1312(%rip), %xmm8, %xmm8       /* 13/12 * T5^2    */
        vmulpd  c3(%rip), %xmm2, %xmm9          /* 3*s2            */
        vmulpd  c4(%rip), %xmm3, %xmm10         /* 4*s3            */
        vsubpd  %xmm10, %xmm9, %xmm9            /* 3*s2 - 4*s3     */
        vaddpd  %xmm4, %xmm9, %xmm9             /* T6              */
        vmulpd  %xmm9, %xmm9, %xmm9
        vmulpd  c14(%rip), %xmm9, %xmm9
        vaddpd  %xmm9, %xmm8, %xmm8             /* b3              */

        /* tau = |b1 - b3| */
        vsubpd  %xmm8, %xmm5, %xmm9             /* b1 - b3         */
        vandpd  cabs(%rip), %xmm9, %xmm9        /* tau             */

        /* ck = 1 + tau/(bk + 1e-36) */
        vaddpd  ceps(%rip), %xmm5, %xmm6
        vdivpd  %xmm6, %xmm9, %xmm6
        vaddpd  cone(%rip), %xmm6, %xmm10       /* c1 */
        vaddpd  ceps(%rip), %xmm7, %xmm6
        vdivpd  %xmm6, %xmm9, %xmm6
        vaddpd  cone(%rip), %xmm6, %xmm11       /* c2 */
        vaddpd  ceps(%rip), %xmm8, %xmm6
        vdivpd  %xmm6, %xmm9, %xmm6
        vaddpd  cone(%rip), %xmm6, %xmm12       /* c3 */

        /* ---- right-face weights : d = (0.1, 0.6, 0.3) ---- */
        vmulpd  c010(%rip), %xmm10, %xmm5       /* a1 */
        vmulpd  c060(%rip), %xmm11, %xmm6       /* a2 */
        vmulpd  c030(%rip), %xmm12, %xmm7       /* a3 */
        vaddpd  %xmm6, %xmm5, %xmm8
        vaddpd  %xmm7, %xmm8, %xmm8             /* a1+a2+a3 */
        vdivpd  %xmm8, %xmm5, %xmm5             /* w1 */
        vdivpd  %xmm8, %xmm6, %xmm6             /* w2 */
        vdivpd  %xmm8, %xmm7, %xmm7             /* w3 */

        /* r = w1*(2s0-7s1+11s2)/6 + w2*(-s1+5s2+2s3)/6 + w3*(2s2+5s3-s4)/6 */
        vmulpd  c2(%rip), %xmm0, %xmm9          /* 2*s0 */
        vmulpd  c7(%rip), %xmm1, %xmm13         /* 7*s1 */
        vsubpd  %xmm13, %xmm9, %xmm13           /* 2s0 - 7s1 */
        vmulpd  c11(%rip), %xmm2, %xmm9         /* 11*s2 */
        vaddpd  %xmm9, %xmm13, %xmm13           /* p1 */
        vmulpd  %xmm5, %xmm13, %xmm13
        vdivpd  c6(%rip), %xmm13, %xmm13        /* term1 */

        vmulpd  c5(%rip), %xmm2, %xmm9          /* 5*s2 */
        vsubpd  %xmm1, %xmm9, %xmm9             /* -s1 + 5s2 */
        vmulpd  c2(%rip), %xmm3, %xmm14         /* 2*s3 */
        vaddpd  %xmm14, %xmm9, %xmm9            /* p2 */
        vmulpd  %xmm6, %xmm9, %xmm9
        vdivpd  c6(%rip), %xmm9, %xmm9
        vaddpd  %xmm9, %xmm13, %xmm13           /* term1 + term2 */

        vmulpd  c2(%rip), %xmm2, %xmm9          /* 2*s2 */
        vmulpd  c5(%rip), %xmm3, %xmm14         /* 5*s3 */
        vaddpd  %xmm14, %xmm9, %xmm9            /* 2s2 + 5s3 */
        vsubpd  %xmm4, %xmm9, %xmm9             /* p3 */
        vmulpd  %xmm7, %xmm9, %xmm9
        vdivpd  c6(%rip), %xmm9, %xmm9
        vaddpd  %xmm9, %xmm13, %xmm13           /* r (unmixed) */

        /* r = f*r + (1-f)*s2 */
        vmovddup (%rdx), %xmm15                 /* f */
        vmovupd  cone(%rip), %xmm14
        vsubpd   %xmm15, %xmm14, %xmm14         /* 1-f */
        vmulpd   %xmm15, %xmm13, %xmm13         /* f*r */
        vmulpd   %xmm14, %xmm2, %xmm9           /* (1-f)*s2 */
        vaddpd   %xmm9, %xmm13, %xmm13

        /* ---- left-face weights : d = (0.3, 0.6, 0.1) ---- */
        vmulpd  c030(%rip), %xmm10, %xmm5       /* a1 */
        vmulpd  c060(%rip), %xmm11, %xmm6       /* a2 */
        vmulpd  c010(%rip), %xmm12, %xmm7       /* a3 */
        vaddpd  %xmm6, %xmm5, %xmm8
        vaddpd  %xmm7, %xmm8, %xmm8
        vdivpd  %xmm8, %xmm5, %xmm5             /* w1 */
        vdivpd  %xmm8, %xmm6, %xmm6             /* w2 */
        vdivpd  %xmm8, %xmm7, %xmm7             /* w3 */

        /* l = w1*(-s0+5s1+2s2)/6 + w2*(2s1+5s2-s3)/6 + w3*(11s2-7s3+2s4)/6 */
        vmulpd  c5(%rip), %xmm1, %xmm10         /* 5*s1 */
        vsubpd  %xmm0, %xmm10, %xmm10           /* -s0 + 5s1 */
        vmulpd  c2(%rip), %xmm2, %xmm11         /* 2*s2 */
        vaddpd  %xmm11, %xmm10, %xmm10          /* p1 */
        vmulpd  %xmm5, %xmm10, %xmm10
        vdivpd  c6(%rip), %xmm10, %xmm10        /* term1 */

        vmulpd  c2(%rip), %xmm1, %xmm11         /* 2*s1 */
        vmulpd  c5(%rip), %xmm2, %xmm12         /* 5*s2 */
        vaddpd  %xmm12, %xmm11, %xmm11          /* 2s1 + 5s2 */
        vsubpd  %xmm3, %xmm11, %xmm11           /* p2 */
        vmulpd  %xmm6, %xmm11, %xmm11
        vdivpd  c6(%rip), %xmm11, %xmm11
        vaddpd  %xmm11, %xmm10, %xmm10          /* term1 + term2 */

        vmulpd  c11(%rip), %xmm2, %xmm11        /* 11*s2 */
        vmulpd  c7(%rip), %xmm3, %xmm12         /* 7*s3 */
        vsubpd  %xmm12, %xmm11, %xmm11          /* 11s2 - 7s3 */
        vmulpd  c2(%rip), %xmm4, %xmm12         /* 2*s4 */
        vaddpd  %xmm12, %xmm11, %xmm11          /* p3 */
        vmulpd  %xmm7, %xmm11, %xmm11
        vdivpd  c6(%rip), %xmm11, %xmm11
        vaddpd  %xmm11, %xmm10, %xmm10          /* l (unmixed) */

        /* l = f*l + (1-f)*s2 */
        vmovddup (%rdx), %xmm15
        vmovupd  cone(%rip), %xmm14
        vsubpd   %xmm15, %xmm14, %xmm14
        vmulpd   %xmm15, %xmm10, %xmm10
        vmulpd   %xmm14, %xmm2, %xmm9
        vaddpd   %xmm9, %xmm10, %xmm10

        /* if ((r-s2)*(s2-l) <= 0) { r = s2; l = s2; } */
        vsubpd   %xmm2, %xmm13, %xmm11          /* r - s2 */
        vsubpd   %xmm10, %xmm2, %xmm12          /* s2 - l */
        vmulpd   %xmm12, %xmm11, %xmm11
        vcmppd   $2, czero(%rip), %xmm11, %xmm11        /* <= 0 ? */
        vblendvpd %xmm11, %xmm2, %xmm13, %xmm13
        vblendvpd %xmm11, %xmm2, %xmm10, %xmm10

        vmovupd  %xmm13, (%r8)                  /* qp */
        vmovupd  %xmm10, (%rcx)                 /* qm */

        addq    $16, %r9
        addq    $16, %rcx
        addq    $16, %r8
        decl    %r10d
        jnz     .Lpair

/* ================== last variable (v = 6), scalar ================== */
.Ltail:                                          /* r9 -> variable 6 of cell */
        vmovsd  (%r9), %xmm0
        vmovsd  56(%r9), %xmm1
        vmovsd  112(%r9), %xmm2
        vmovsd  168(%r9), %xmm3
        vmovsd  224(%r9), %xmm4

        /* b1 */
        vmulsd  c2(%rip), %xmm1, %xmm5
        vsubsd  %xmm5, %xmm0, %xmm6
        vaddsd  %xmm2, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  c1312(%rip), %xmm6, %xmm5
        vmulsd  c4(%rip), %xmm1, %xmm7
        vsubsd  %xmm7, %xmm0, %xmm8
        vmulsd  c3(%rip), %xmm2, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        vmulsd  %xmm8, %xmm8, %xmm8
        vmulsd  c14(%rip), %xmm8, %xmm8
        vaddsd  %xmm8, %xmm5, %xmm5

        /* b2 */
        vmulsd  c2(%rip), %xmm2, %xmm6
        vsubsd  %xmm6, %xmm1, %xmm7
        vaddsd  %xmm3, %xmm7, %xmm7
        vmulsd  %xmm7, %xmm7, %xmm7
        vmulsd  c1312(%rip), %xmm7, %xmm7
        vsubsd  %xmm3, %xmm1, %xmm8
        vmulsd  %xmm8, %xmm8, %xmm8
        vmulsd  c14(%rip), %xmm8, %xmm8
        vaddsd  %xmm8, %xmm7, %xmm7

        /* b3 */
        vmulsd  c2(%rip), %xmm3, %xmm6
        vsubsd  %xmm6, %xmm2, %xmm8
        vaddsd  %xmm4, %xmm8, %xmm8
        vmulsd  %xmm8, %xmm8, %xmm8
        vmulsd  c1312(%rip), %xmm8, %xmm8
        vmulsd  c3(%rip), %xmm2, %xmm9
        vmulsd  c4(%rip), %xmm3, %xmm10
        vsubsd  %xmm10, %xmm9, %xmm9
        vaddsd  %xmm4, %xmm9, %xmm9
        vmulsd  %xmm9, %xmm9, %xmm9
        vmulsd  c14(%rip), %xmm9, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8

        /* tau */
        vsubsd  %xmm8, %xmm5, %xmm9
        vandpd  cabs(%rip), %xmm9, %xmm9

        /* ck */
        vaddsd  ceps(%rip), %xmm5, %xmm6
        vdivsd  %xmm6, %xmm9, %xmm6
        vaddsd  cone(%rip), %xmm6, %xmm10
        vaddsd  ceps(%rip), %xmm7, %xmm6
        vdivsd  %xmm6, %xmm9, %xmm6
        vaddsd  cone(%rip), %xmm6, %xmm11
        vaddsd  ceps(%rip), %xmm8, %xmm6
        vdivsd  %xmm6, %xmm9, %xmm6
        vaddsd  cone(%rip), %xmm6, %xmm12

        /* right face */
        vmulsd  c010(%rip), %xmm10, %xmm5
        vmulsd  c060(%rip), %xmm11, %xmm6
        vmulsd  c030(%rip), %xmm12, %xmm7
        vaddsd  %xmm6, %xmm5, %xmm8
        vaddsd  %xmm7, %xmm8, %xmm8
        vdivsd  %xmm8, %xmm5, %xmm5
        vdivsd  %xmm8, %xmm6, %xmm6
        vdivsd  %xmm8, %xmm7, %xmm7

        vmulsd  c2(%rip), %xmm0, %xmm9
        vmulsd  c7(%rip), %xmm1, %xmm13
        vsubsd  %xmm13, %xmm9, %xmm13
        vmulsd  c11(%rip), %xmm2, %xmm9
        vaddsd  %xmm9, %xmm13, %xmm13
        vmulsd  %xmm5, %xmm13, %xmm13
        vdivsd  c6(%rip), %xmm13, %xmm13

        vmulsd  c5(%rip), %xmm2, %xmm9
        vsubsd  %xmm1, %xmm9, %xmm9
        vmulsd  c2(%rip), %xmm3, %xmm14
        vaddsd  %xmm14, %xmm9, %xmm9
        vmulsd  %xmm6, %xmm9, %xmm9
        vdivsd  c6(%rip), %xmm9, %xmm9
        vaddsd  %xmm9, %xmm13, %xmm13

        vmulsd  c2(%rip), %xmm2, %xmm9
        vmulsd  c5(%rip), %xmm3, %xmm14
        vaddsd  %xmm14, %xmm9, %xmm9
        vsubsd  %xmm4, %xmm9, %xmm9
        vmulsd  %xmm7, %xmm9, %xmm9
        vdivsd  c6(%rip), %xmm9, %xmm9
        vaddsd  %xmm9, %xmm13, %xmm13

        /* r = f*r + (1-f)*s2 */
        vmovsd  (%rdx), %xmm15
        vmovsd  cone(%rip), %xmm14
        vsubsd  %xmm15, %xmm14, %xmm14
        vmulsd  %xmm15, %xmm13, %xmm13
        vmulsd  %xmm14, %xmm2, %xmm9
        vaddsd  %xmm9, %xmm13, %xmm13

        /* left face */
        vmulsd  c030(%rip), %xmm10, %xmm5
        vmulsd  c060(%rip), %xmm11, %xmm6
        vmulsd  c010(%rip), %xmm12, %xmm7
        vaddsd  %xmm6, %xmm5, %xmm8
        vaddsd  %xmm7, %xmm8, %xmm8
        vdivsd  %xmm8, %xmm5, %xmm5
        vdivsd  %xmm8, %xmm6, %xmm6
        vdivsd  %xmm8, %xmm7, %xmm7

        vmulsd  c5(%rip), %xmm1, %xmm10
        vsubsd  %xmm0, %xmm10, %xmm10
        vmulsd  c2(%rip), %xmm2, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vmulsd  %xmm5, %xmm10, %xmm10
        vdivsd  c6(%rip), %xmm10, %xmm10

        vmulsd  c2(%rip), %xmm1, %xmm11
        vmulsd  c5(%rip), %xmm2, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm11
        vsubsd  %xmm3, %xmm11, %xmm11
        vmulsd  %xmm6, %xmm11, %xmm11
        vdivsd  c6(%rip), %xmm11, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10

        vmulsd  c11(%rip), %xmm2, %xmm11
        vmulsd  c7(%rip), %xmm3, %xmm12
        vsubsd  %xmm12, %xmm11, %xmm11
        vmulsd  c2(%rip), %xmm4, %xmm12
        vaddsd  %xmm12, %xmm11, %xmm11
        vmulsd  %xmm7, %xmm11, %xmm11
        vdivsd  c6(%rip), %xmm11, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10

        /* l = f*l + (1-f)*s2 */
        vmovsd  (%rdx), %xmm15
        vmovsd  cone(%rip), %xmm14
        vsubsd  %xmm15, %xmm14, %xmm14
        vmulsd  %xmm15, %xmm10, %xmm10
        vmulsd  %xmm14, %xmm2, %xmm9
        vaddsd  %xmm9, %xmm10, %xmm10

        /* if ((r-s2)*(s2-l) <= 0) { r = s2; l = s2; } */
        vsubsd  %xmm2, %xmm13, %xmm11
        vsubsd  %xmm10, %xmm2, %xmm12
        vmulsd  %xmm12, %xmm11, %xmm11
        vcmppd  $2, czero(%rip), %xmm11, %xmm11
        vblendvpd %xmm11, %xmm2, %xmm13, %xmm13
        vblendvpd %xmm11, %xmm2, %xmm10, %xmm10

        vmovsd  %xmm13, (%r8)                   /* qp */
        vmovsd  %xmm10, (%rcx)                  /* qm */

        /* density / pressure floors (rcx, r8 now point one past the cell) */
        vmovsd  -56(%rcx), %xmm0
        vmaxsd  0(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, -56(%rcx)
        vmovsd  -56(%r8), %xmm0
        vmaxsd  0(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, -56(%r8)

        vmovsd  -24(%rcx), %xmm0               /* pressure = offset 32 */
        vmaxsd  8(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, -24(%rcx)
        vmovsd  -24(%r8), %xmm0
        vmaxsd  8(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, -24(%r8)

        addq    $56, %rsi
        addq    $8, %rdx
        addq    $56, %rcx
        addq    $56, %r8
        decq    %rdi
        jnz     .Lcell

.Ldone:
        addq    $16, %rsp
        ret
        .size   spark_weno, .-spark_weno

/* ------------------------- constants (2 lanes) ------------------------- */
        .section .rodata
        .p2align 4
c2:     .double 2.0, 2.0
c3:     .double 3.0, 3.0
c4:     .double 4.0, 4.0
c5:     .double 5.0, 5.0
c6:     .double 6.0, 6.0
c7:     .double 7.0, 7.0
c11:    .double 11.0, 11.0
c1312:  .quad 0x3FF1555555555555, 0x3FF1555555555555   /* 13/12 */
c14:    .double 0.25, 0.25
cone:   .double 1.0, 1.0
czero:  .double 0.0, 0.0
ceps:   .double 1e-36, 1e-36
c010:   .double 0.1, 0.1
c030:   .double 0.3, 0.3
c060:   .double 0.6, 0.6
cabs:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
