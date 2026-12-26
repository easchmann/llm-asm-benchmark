/* spark_weno: fifth-order WENO-Z reconstruction, x86-64 / AVX
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 *   rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
 *   rcx = qm, r8 = qp
 *
 * Vectorization is across the 7 variables of a cell: lanes hold
 * variables 0..3 in the first pass and 3..6 in the second one
 * (variable 3 is recomputed with identical inputs).
 */

        .section .rodata
        .balign 32
k13_12: .double 1.0833333333333333333333333333
        .double 1.0833333333333333333333333333
        .double 1.0833333333333333333333333333
        .double 1.0833333333333333333333333333
k025:   .double 0.25, 0.25, 0.25, 0.25
keps:   .double 1e-36, 1e-36, 1e-36, 1e-36
kone:   .double 1.0, 1.0, 1.0, 1.0
k01:    .double 0.1, 0.1, 0.1, 0.1
k03:    .double 0.3, 0.3, 0.3, 0.3
k06:    .double 0.6, 0.6, 0.6, 0.6
k2:     .double 2.0, 2.0, 2.0, 2.0
k3:     .double 3.0, 3.0, 3.0, 3.0
k4:     .double 4.0, 4.0, 4.0, 4.0
k5:     .double 5.0, 5.0, 5.0, 5.0
k6:     .double 6.0, 6.0, 6.0, 6.0
k7:     .double 7.0, 7.0, 7.0, 7.0
k11:    .double 11.0, 11.0, 11.0, 11.0
kabs:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
        .quad 0x7fffffffffffffff, 0x7fffffffffffffff

        .text

/* ---------------------------------------------------------------
 * WENO voff : process 4 variables starting at byte offset voff
 *             of the current cell (voff = 0 or 24).
 * Uses rsi (q, pointing at s0 of this cell), rdx (flat),
 * rcx (qm), r8 (qp).  Clobbers ymm0-ymm15.
 * --------------------------------------------------------------- */
        .macro WENO voff
        /* s0..s4 -> ymm0..ymm4 */
        vmovupd \voff+0(%rsi), %ymm0
        vmovupd \voff+56(%rsi), %ymm1
        vmovupd \voff+112(%rsi), %ymm2
        vmovupd \voff+168(%rsi), %ymm3
        vmovupd \voff+224(%rsi), %ymm4

        /* b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2   -> ymm5 */
        vaddpd  %ymm2, %ymm0, %ymm5
        vmulpd  k2(%rip), %ymm1, %ymm6
        vsubpd  %ymm6, %ymm5, %ymm5
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  k13_12(%rip), %ymm5, %ymm5
        vmulpd  k3(%rip), %ymm2, %ymm6
        vaddpd  %ymm0, %ymm6, %ymm6
        vmulpd  k4(%rip), %ymm1, %ymm7
        vsubpd  %ymm7, %ymm6, %ymm6
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  k025(%rip), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5

        /* b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2        -> ymm6 */
        vaddpd  %ymm3, %ymm1, %ymm6
        vmulpd  k2(%rip), %ymm2, %ymm7
        vsubpd  %ymm7, %ymm6, %ymm6
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  k13_12(%rip), %ymm6, %ymm6
        vsubpd  %ymm3, %ymm1, %ymm7
        vmulpd  %ymm7, %ymm7, %ymm7
        vmulpd  k025(%rip), %ymm7, %ymm7
        vaddpd  %ymm7, %ymm6, %ymm6

        /* b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2   -> ymm7 */
        vaddpd  %ymm4, %ymm2, %ymm7
        vmulpd  k2(%rip), %ymm3, %ymm8
        vsubpd  %ymm8, %ymm7, %ymm7
        vmulpd  %ymm7, %ymm7, %ymm7
        vmulpd  k13_12(%rip), %ymm7, %ymm7
        vmulpd  k3(%rip), %ymm2, %ymm8
        vaddpd  %ymm4, %ymm8, %ymm8
        vmulpd  k4(%rip), %ymm3, %ymm9
        vsubpd  %ymm9, %ymm8, %ymm8
        vmulpd  %ymm8, %ymm8, %ymm8
        vmulpd  k025(%rip), %ymm8, %ymm8
        vaddpd  %ymm8, %ymm7, %ymm7

        /* tau = |b1 - b3| -> ymm8 */
        vsubpd  %ymm7, %ymm5, %ymm8
        vandpd  kabs(%rip), %ymm8, %ymm8

        /* c_k = 1 + tau/(b_k + 1e-36) */
        vaddpd  keps(%rip), %ymm5, %ymm5
        vaddpd  keps(%rip), %ymm6, %ymm6
        vaddpd  keps(%rip), %ymm7, %ymm7
        vmovapd kone(%rip), %ymm15
        vdivpd  %ymm5, %ymm8, %ymm9
        vdivpd  %ymm6, %ymm8, %ymm10
        vdivpd  %ymm7, %ymm8, %ymm11
        vaddpd  %ymm15, %ymm9, %ymm9            /* c1 */
        vaddpd  %ymm15, %ymm10, %ymm10          /* c2 */
        vaddpd  %ymm15, %ymm11, %ymm11          /* c3 */

        /* weights: right 0.1c1,0.6c2,0.3c3 ; left 0.3c1,0.6c2,0.1c3 */
        vmulpd  k01(%rip), %ymm9, %ymm5         /* w1 */
        vmulpd  k03(%rip), %ymm9, %ymm8         /* v1 */
        vmulpd  k06(%rip), %ymm10, %ymm6        /* w2 = v2 */
        vmulpd  k03(%rip), %ymm11, %ymm7        /* w3 */
        vmulpd  k01(%rip), %ymm11, %ymm9        /* v3 */

        /* denominators 6*sum(w) -> ymm10, 6*sum(v) -> ymm11 */
        vaddpd  %ymm6, %ymm5, %ymm10
        vaddpd  %ymm7, %ymm10, %ymm10
        vmulpd  k6(%rip), %ymm10, %ymm10
        vaddpd  %ymm6, %ymm8, %ymm11
        vaddpd  %ymm9, %ymm11, %ymm11
        vmulpd  k6(%rip), %ymm11, %ymm11

        /* right face numerator -> ymm12 */
        vmulpd  k2(%rip), %ymm0, %ymm12         /* 2s0 */
        vmulpd  k11(%rip), %ymm2, %ymm13        /* 11s2 */
        vaddpd  %ymm13, %ymm12, %ymm12
        vmulpd  k7(%rip), %ymm1, %ymm13         /* 7s1 */
        vsubpd  %ymm13, %ymm12, %ymm12          /* P1 */
        vmulpd  %ymm5, %ymm12, %ymm12
        vmulpd  k5(%rip), %ymm2, %ymm13         /* 5s2 */
        vsubpd  %ymm1, %ymm13, %ymm13
        vmulpd  k2(%rip), %ymm3, %ymm14         /* 2s3 */
        vaddpd  %ymm14, %ymm13, %ymm13          /* P2 */
        vmulpd  %ymm6, %ymm13, %ymm13
        vaddpd  %ymm13, %ymm12, %ymm12
        vmulpd  k2(%rip), %ymm2, %ymm13         /* 2s2 */
        vmulpd  k5(%rip), %ymm3, %ymm14         /* 5s3 */
        vaddpd  %ymm14, %ymm13, %ymm13
        vsubpd  %ymm4, %ymm13, %ymm13           /* P3 */
        vmulpd  %ymm7, %ymm13, %ymm13
        vaddpd  %ymm13, %ymm12, %ymm12
        vdivpd  %ymm10, %ymm12, %ymm12          /* right */

        /* left face numerator -> ymm13 */
        vmulpd  k5(%rip), %ymm1, %ymm13         /* 5s1 */
        vsubpd  %ymm0, %ymm13, %ymm13
        vmulpd  k2(%rip), %ymm2, %ymm14         /* 2s2 */
        vaddpd  %ymm14, %ymm13, %ymm13          /* M1 */
        vmulpd  %ymm8, %ymm13, %ymm13
        vmulpd  k2(%rip), %ymm1, %ymm14         /* 2s1 */
        vmulpd  k5(%rip), %ymm2, %ymm5          /* 5s2 */
        vaddpd  %ymm5, %ymm14, %ymm14
        vsubpd  %ymm3, %ymm14, %ymm14           /* M2 */
        vmulpd  %ymm6, %ymm14, %ymm14
        vaddpd  %ymm14, %ymm13, %ymm13
        vmulpd  k11(%rip), %ymm2, %ymm14        /* 11s2 */
        vmulpd  k2(%rip), %ymm4, %ymm5          /* 2s4 */
        vaddpd  %ymm5, %ymm14, %ymm14
        vmulpd  k7(%rip), %ymm3, %ymm5          /* 7s3 */
        vsubpd  %ymm5, %ymm14, %ymm14           /* M3 */
        vmulpd  %ymm9, %ymm14, %ymm14
        vaddpd  %ymm14, %ymm13, %ymm13
        vdivpd  %ymm11, %ymm13, %ymm13          /* left */

        /* flattening: face = f*face + (1-f)*s2 */
        vbroadcastsd (%rdx), %ymm14
        vsubpd  %ymm14, %ymm15, %ymm15          /* 1-f */
        vmulpd  %ymm14, %ymm12, %ymm12
        vmulpd  %ymm14, %ymm13, %ymm13
        vmulpd  %ymm15, %ymm2, %ymm15           /* (1-f)*s2 */
        vaddpd  %ymm15, %ymm12, %ymm12
        vaddpd  %ymm15, %ymm13, %ymm13

        /* if (right-s2)*(s2-left) <= 0 -> both = s2 */
        vsubpd  %ymm2, %ymm12, %ymm5
        vsubpd  %ymm13, %ymm2, %ymm6
        vmulpd  %ymm6, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vcmppd  $0x0e, %ymm6, %ymm5, %ymm5      /* prod > 0 ? */
        vblendvpd %ymm5, %ymm12, %ymm2, %ymm12
        vblendvpd %ymm5, %ymm13, %ymm2, %ymm13

        vmovupd %ymm13, \voff+0(%rcx)           /* qm */
        vmovupd %ymm12, \voff+0(%r8)            /* qp */
        .endm

        .globl spark_weno
        .type spark_weno,@function
spark_weno:
        testq   %rdi, %rdi
        jle     .Lret

        subq    $16, %rsp
        vmovsd  %xmm0, (%rsp)                   /* smalldens */
        vmovsd  %xmm1, 8(%rsp)                  /* smallpres */

.Lloop:
        WENO    0                               /* variables 0..3 */
        WENO    24                              /* variables 3..6 */

        /* floors on density (var 0) and pressure (var 4) */
        vmovsd  (%rsp), %xmm0
        vmovsd  8(%rsp), %xmm1
        vmovsd  (%rcx), %xmm2
        vmaxsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rcx)
        vmovsd  (%r8), %xmm2
        vmaxsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r8)
        vmovsd  32(%rcx), %xmm2
        vmaxsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 32(%rcx)
        vmovsd  32(%r8), %xmm2
        vmaxsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, 32(%r8)

        addq    $56, %rsi
        addq    $56, %rcx
        addq    $56, %r8
        addq    $8, %rdx
        decq    %rdi
        jne     .Lloop

        addq    $16, %rsp
.Lret:
        vzeroupper
        ret
        .size spark_weno,.-spark_weno

        .section .note.GNU-stack,"",@progbits
