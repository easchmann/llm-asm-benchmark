/*
 * x86-64 implementation of
 *
 *   void spark_weno(long n, const double *q, const double *flat,
 *                   double smalldens, double smallpres,
 *                   double *qm, double *qp);
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI.
 *
 * arguments:
 *   rdi = n
 *   rsi = q        (cells -2 .. n+1, 7 doubles per cell;
 *                   cell j's variable v is at q[7*(j+2)+v])
 *   rdx = flat     (n elements)
 *   xmm0 = smalldens, xmm1 = smallpres
 *   rcx = qm       (7*n doubles)
 *   r8  = qp       (7*n doubles)
 *
 * Registers used:
 *   rsi  = q + 56*i            (base of cell i-2)
 *   rdx  = &flat[i]
 *   rcx  = qm + 56*i           (base of the output cell i)
 *   r8   = qp + 56*i
 *   r11  = running qm write pointer inside cell i
 *   rax  = running qp write pointer inside cell i
 *   r9   = running read pointer (cell i-2 .. variable 6 of it)
 *
 * Variables 0,1 / 2,3 / 4,5 of a cell are processed two at a time with
 * packed doubles; variable 6 uses the same kernel with scalars.
 */

        .text

/* =====================================================================
 * WENO_MIX
 *
 * In : %xmm0..%xmm4 = s0..s4 (2 doubles wide),
 *      %rdx = &flat[i]
 * Out: %xmm14 = r   (right face -> qp)
 *      %xmm13 = l   (left  face -> qm)
 *      both already limited against s2 = %xmm2
 * Clobbers: %xmm5..%xmm12, %xmm15
 * ===================================================================== */
        .macro  WENO_MIX

        /* beta1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2 */
        vmulpd  c2(%rip), %xmm1, %xmm5          /* 2 s1                */
        vsubpd  %xmm5, %xmm0, %xmm6             /* s0 - 2 s1           */
        vaddpd  %xmm2, %xmm6, %xmm6             /* s0-2s1+s2           */
        vmulpd  %xmm6, %xmm6, %xmm6
        vmulpd  c1312(%rip), %xmm6, %xmm5       /* 13/12 * ...         */
        vmulpd  c4(%rip), %xmm1, %xmm6          /* 4 s1                */
        vsubpd  %xmm6, %xmm0, %xmm7             /* s0 - 4 s1           */
        vmulpd  c3(%rip), %xmm2, %xmm8          /* 3 s2                */
        vaddpd  %xmm8, %xmm7, %xmm7             /* s0-4s1+3s2          */
        vmulpd  %xmm7, %xmm7, %xmm7
        vmulpd  c14(%rip), %xmm7, %xmm7         /* 1/4 * ...           */
        vaddpd  %xmm7, %xmm5, %xmm5             /* beta1               */

        /* beta2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2 */
        vmulpd  c2(%rip), %xmm2, %xmm7          /* 2 s2                */
        vsubpd  %xmm7, %xmm1, %xmm8             /* s1 - 2 s2           */
        vaddpd  %xmm3, %xmm8, %xmm8             /* s1-2s2+s3           */
        vmulpd  %xmm8, %xmm8, %xmm8
        vmulpd  c1312(%rip), %xmm8, %xmm6
        vsubpd  %xmm3, %xmm1, %xmm7             /* s1 - s3             */
        vmulpd  %xmm7, %xmm7, %xmm7
        vmulpd  c14(%rip), %xmm7, %xmm7
        vaddpd  %xmm7, %xmm6, %xmm6             /* beta2               */

        /* beta3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2 */
        vmulpd  c2(%rip), %xmm3, %xmm8          /* 2 s3                */
        vsubpd  %xmm8, %xmm2, %xmm8             /* s2 - 2 s3           */
        vaddpd  %xmm4, %xmm8, %xmm8             /* s2-2s3+s4           */
        vmulpd  %xmm8, %xmm8, %xmm8
        vmulpd  c1312(%rip), %xmm8, %xmm7       /* 13/12 * ...         */
        vmulpd  c3(%rip), %xmm2, %xmm8          /* 3 s2                */
        vmulpd  c4(%rip), %xmm3, %xmm9          /* 4 s3                */
        vsubpd  %xmm9, %xmm8, %xmm8             /* 3 s2 - 4 s3         */
        vaddpd  %xmm4, %xmm8, %xmm8             /* 3s2-4s3+s4          */
        vmulpd  %xmm8, %xmm8, %xmm8
        vmulpd  c14(%rip), %xmm8, %xmm8         /* 1/4 * ...           */
        vaddpd  %xmm8, %xmm7, %xmm7             /* beta3               */

        /* tau = |beta1 - beta3| */
        vsubpd  %xmm7, %xmm5, %xmm8
        vandpd  cmask(%rip), %xmm8, %xmm8

        /* ck = 1 + tau / (bk + 1e-36) */
        vaddpd  ceps(%rip), %xmm5, %xmm9
        vdivpd  %xmm9, %xmm8, %xmm9
        vaddpd  cone(%rip), %xmm9, %xmm10       /* c1                  */
        vaddpd  ceps(%rip), %xmm6, %xmm9
        vdivpd  %xmm9, %xmm8, %xmm9
        vaddpd  cone(%rip), %xmm9, %xmm11       /* c2                  */
        vaddpd  ceps(%rip), %xmm7, %xmm9
        vdivpd  %xmm9, %xmm8, %xmm9
        vaddpd  cone(%rip), %xmm9, %xmm12       /* c3                  */

        /* ---- right face: d = (0.1, 0.6, 0.3) ---- */
        vmulpd  c01(%rip), %xmm10, %xmm5        /* a1                  */
        vmulpd  c06(%rip), %xmm11, %xmm6        /* a2                  */
        vmulpd  c03(%rip), %xmm12, %xmm7        /* a3                  */
        vaddpd  %xmm6, %xmm5, %xmm8
        vaddpd  %xmm7, %xmm8, %xmm8             /* a1+a2+a3            */
        vdivpd  %xmm8, %xmm5, %xmm5             /* w1                  */
        vdivpd  %xmm8, %xmm6, %xmm6             /* w2                  */
        vdivpd  %xmm8, %xmm7, %xmm7             /* w3                  */

        /* r = w1*(2s0-7s1+11s2)/6 + w2*(-s1+5s2+2s3)/6 + w3*(2s2+5s3-s4)/6 */
        vmulpd  c2(%rip), %xmm0, %xmm8          /* 2 s0                */
        vmulpd  c7(%rip), %xmm1, %xmm9          /* 7 s1                */
        vsubpd  %xmm9, %xmm8, %xmm8             /* 2s0 - 7s1           */
        vmulpd  c11(%rip), %xmm2, %xmm9         /* 11 s2               */
        vaddpd  %xmm9, %xmm8, %xmm8
        vmulpd  %xmm5, %xmm8, %xmm14            /* w1 * p1             */
        vdivpd  c6(%rip), %xmm14, %xmm14        /* term1               */

        vmulpd  c5(%rip), %xmm2, %xmm8          /* 5 s2                */
        vsubpd  %xmm1, %xmm8, %xmm8             /* 5s2 - s1            */
        vmulpd  c2(%rip), %xmm3, %xmm9          /* 2 s3                */
        vaddpd  %xmm9, %xmm8, %xmm8
        vmulpd  %xmm6, %xmm8, %xmm8
        vdivpd  c6(%rip), %xmm8, %xmm8
        vaddpd  %xmm8, %xmm14, %xmm14           /* term1 + term2       */

        vmulpd  c2(%rip), %xmm2, %xmm8          /* 2 s2                */
        vmulpd  c5(%rip), %xmm3, %xmm9          /* 5 s3                */
        vaddpd  %xmm9, %xmm8, %xmm8             /* 2s2 + 5s3           */
        vsubpd  %xmm4, %xmm8, %xmm8             /* - s4                */
        vmulpd  %xmm7, %xmm8, %xmm8
        vdivpd  c6(%rip), %xmm8, %xmm8
        vaddpd  %xmm8, %xmm14, %xmm14           /* r                   */

        /* r = f*r + (1-f)*s2 */
        vmovddup (%rdx), %xmm15                 /* f in both lanes     */
        vmovupd  cone(%rip), %xmm8
        vsubpd  %xmm15, %xmm8, %xmm8            /* 1 - f               */
        vmulpd  %xmm15, %xmm14, %xmm14
        vmulpd  %xmm8, %xmm2, %xmm9
        vaddpd  %xmm9, %xmm14, %xmm14           /* r                   */

        /* ---- left face: d = (0.3, 0.6, 0.1) ---- */
        vmulpd  c03(%rip), %xmm10, %xmm5        /* a1                  */
        vmulpd  c06(%rip), %xmm11, %xmm6        /* a2                  */
        vmulpd  c01(%rip), %xmm12, %xmm7        /* a3                  */
        vaddpd  %xmm6, %xmm5, %xmm8
        vaddpd  %xmm7, %xmm8, %xmm8
        vdivpd  %xmm8, %xmm5, %xmm5             /* w1                  */
        vdivpd  %xmm8, %xmm6, %xmm6             /* w2                  */
        vdivpd  %xmm8, %xmm7, %xmm7             /* w3                  */

        /* l = w1*(-s0+5s1+2s2)/6 + w2*(2s1+5s2-s3)/6 + w3*(11s2-7s3+2s4)/6 */
        vmulpd  c5(%rip), %xmm1, %xmm8          /* 5 s1                */
        vsubpd  %xmm0, %xmm8, %xmm8             /* 5s1 - s0            */
        vmulpd  c2(%rip), %xmm2, %xmm9          /* 2 s2                */
        vaddpd  %xmm9, %xmm8, %xmm8
        vmulpd  %xmm5, %xmm8, %xmm13            /* w1 * p1             */
        vdivpd  c6(%rip), %xmm13, %xmm13        /* term1               */

        vmulpd  c2(%rip), %xmm1, %xmm8          /* 2 s1                */
        vmulpd  c5(%rip), %xmm2, %xmm9          /* 5 s2                */
        vaddpd  %xmm9, %xmm8, %xmm8             /* 2s1 + 5s2           */
        vsubpd  %xmm3, %xmm8, %xmm8             /* - s3                */
        vmulpd  %xmm6, %xmm8, %xmm8
        vdivpd  c6(%rip), %xmm8, %xmm8
        vaddpd  %xmm8, %xmm13, %xmm13           /* term1 + term2       */

        vmulpd  c11(%rip), %xmm2, %xmm8         /* 11 s2               */
        vmulpd  c7(%rip), %xmm3, %xmm9          /* 7 s3                */
        vsubpd  %xmm9, %xmm8, %xmm8             /* 11s2 - 7s3          */
        vmulpd  c2(%rip), %xmm4, %xmm9          /* 2 s4                */
        vaddpd  %xmm9, %xmm8, %xmm8
        vmulpd  %xmm7, %xmm8, %xmm8
        vdivpd  c6(%rip), %xmm8, %xmm8
        vaddpd  %xmm8, %xmm13, %xmm13           /* l                   */

        /* l = f*l + (1-f)*s2 */
        vmovupd  cone(%rip), %xmm8
        vsubpd  %xmm15, %xmm8, %xmm8            /* 1 - f               */
        vmulpd  %xmm15, %xmm13, %xmm13
        vmulpd  %xmm8, %xmm2, %xmm9
        vaddpd  %xmm9, %xmm13, %xmm13           /* l                   */

        /* if ((r-s2)*(s2-l) <= 0) { r = s2; l = s2 } */
        vsubpd  %xmm2, %xmm14, %xmm8            /* r - s2              */
        vsubpd  %xmm13, %xmm2, %xmm9            /* s2 - l              */
        vmulpd  %xmm9, %xmm8, %xmm8             /* product             */
        vcmppd  $2, czero(%rip), %xmm8, %xmm8   /* 0 >= product ?      */
        vblendvpd %xmm8, %xmm2, %xmm14, %xmm14  /* r                   */
        vblendvpd %xmm8, %xmm2, %xmm13, %xmm13  /* l                   */

        .endm

        .globl  spark_weno
        .type   spark_weno, @function
        .p2align 4
spark_weno:
        subq    $16, %rsp
        vmovsd  %xmm0, 0(%rsp)                  /* smalldens           */
        vmovsd  %xmm1, 8(%rsp)                  /* smallpres           */

        testq   %rdi, %rdi
        jle     .Ldone

.Lcell:
        movq    %rsi, %r9                       /* read pointer        */
        movq    %rcx, %r11                      /* qm write pointer    */
        movq    %r8, %rax                       /* qp write pointer    */
        movl    $3, %r10d                       /* variable pairs      */

/* ---------- variables (0,1), (2,3), (4,5): two at a time ---------- */
.Lpair:
        vmovupd  0(%r9), %xmm0                  /* s0                  */
        vmovupd  56(%r9), %xmm1                 /* s1                  */
        vmovupd  112(%r9), %xmm2                /* s2                  */
        vmovupd  168(%r9), %xmm3                /* s3                  */
        vmovupd  224(%r9), %xmm4                /* s4                  */

        WENO_MIX

        vmovupd  %xmm14, (%rax)                 /* qp = r              */
        vmovupd  %xmm13, (%r11)                 /* qm = l              */

        addq    $16, %r9
        addq    $16, %r11
        addq    $16, %rax
        decl    %r10d
        jnz     .Lpair

/* ---------- variable 6: scalar loads/stores, same kernel ---------- */
        vmovsd   0(%r9), %xmm0
        vmovsd   56(%r9), %xmm1
        vmovsd   112(%r9), %xmm2
        vmovsd   168(%r9), %xmm3
        vmovsd   224(%r9), %xmm4

        WENO_MIX

        vmovsd   %xmm14, (%rax)                 /* qp = r              */
        vmovsd   %xmm13, (%r11)                 /* qm = l              */

        /* ---- density / pressure floors (rcx, r8 are the cell bases) ---- */
        vmovsd   0(%rcx), %xmm0
        vmaxsd   0(%rsp), %xmm0, %xmm0          /* density >= smalldens */
        vmovsd   %xmm0, 0(%rcx)

        vmovsd   32(%rcx), %xmm1
        vmaxsd   8(%rsp), %xmm1, %xmm1          /* pressure >= smallpres */
        vmovsd   %xmm1, 32(%rcx)

        vmovsd   0(%r8), %xmm2
        vmaxsd   0(%rsp), %xmm2, %xmm2
        vmovsd   %xmm2, 0(%r8)

        vmovsd   32(%r8), %xmm3
        vmaxsd   8(%rsp), %xmm3, %xmm3
        vmovsd   %xmm3, 32(%r8)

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
c1312:  .quad   0x3FF1555555555555, 0x3FF1555555555555   /* 13/12 */
c14:    .double 0.25, 0.25
cone:   .double 1.0, 1.0
czero:  .double 0.0, 0.0
ceps:   .double 1e-36, 1e-36
c01:    .double 0.1, 0.1
c03:    .double 0.3, 0.3
c06:    .double 0.6, 0.6
cmask:  .quad   0x7fffffffffffffff, 0x7fffffffffffffff  /* |x| mask */

        .section .note.GNU-stack,"",@progbits
