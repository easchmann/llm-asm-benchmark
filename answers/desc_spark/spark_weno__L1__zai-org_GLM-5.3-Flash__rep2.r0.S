/*
 * spark_weno — WENO-Z face reconstruction with flatness-based clipping.
 *
 * GNU assembler, AT&T syntax, x86-64 System V ABI, Linux.
 * Uses only SSE2/AVX/AVX2 (no FMA, no AVX-512). No function calls.
 *
 * Args: rdi = n, rsi = q, rdx = flat, xmm0 = smalldens,
 *       xmm1 = smallpres, rcx = qm, r8 = qp
 */

        .section .rodata
        .p2align 5
LC13:   .double 1.0833333333333333, 1.0833333333333333, 1.0833333333333333, 1.0833333333333333
LC14:   .double 0.25, 0.25, 0.25, 0.25
LEPS:   .double 1.0e-36, 1.0e-36, 1.0e-36, 1.0e-36
LONE:   .double 1.0, 1.0, 1.0, 1.0
LC6:    .double 6.0, 6.0, 6.0, 6.0
LC2:    .double 2.0, 2.0, 2.0, 2.0
LC3:    .double 3.0, 3.0, 3.0, 3.0
LC4:    .double 4.0, 4.0, 4.0, 4.0
LC5:    .double 5.0, 5.0, 5.0, 5.0
LC7:    .double 7.0, 7.0, 7.0, 7.0
LC11:   .double 11.0, 11.0, 11.0, 11.0
LN7:    .double -7.0, -7.0, -7.0, -7.0
LM1:    .double -1.0, -1.0, -1.0, -1.0
LD01:   .double 0.1, 0.1, 0.1, 0.1
LD06:   .double 0.6, 0.6, 0.6, 0.6
LD03:   .double 0.3, 0.3, 0.3, 0.3
LZERO:  .double 0.0, 0.0, 0.0, 0.0
LABS:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff
LALL:   .quad -1, -1, -1, -1            /* mask: all lanes enabled        */
LMHI:   .quad -1, -1, -1, 0             /* mask: lanes 0,1,2 enabled only */

        .text
        .globl  spark_weno
        .type   spark_weno, @function
        .p2align 4

/*
 * Reconstruct one face from stencil s0..s4 (ymm8..ymm12) using the
 * smoothness weights c1..c3 (ymm2..ymm4).  Result -> ymm7.
 *
 *   d1,d2,d3 : WENO-Z linear weight constants (labels)
 *   aXY      : coefficient labels for candidate polynomials; candidate k
 *              touches uK, uK+1, uK+2 with coeffs aK1, aK2, aK3.
 */
.macro WFACE d1, d2, d3, a01, a02, a03, a11, a12, a13, a21, a22, a23
        vmulpd  \d1(%rip), %ymm2, %ymm13       /* a1 = d1*c1 */
        vmulpd  \d2(%rip), %ymm3, %ymm14       /* a2 = d2*c2 */
        vmulpd  \d3(%rip), %ymm4, %ymm15       /* a3 = d3*c3 */
        vaddpd  %ymm14, %ymm13, %ymm5          /* a1 + a2    */
        vaddpd  %ymm15, %ymm5, %ymm5           /* sum        */
        vdivpd  %ymm5, %ymm13, %ymm13          /* w1 */
        vdivpd  %ymm5, %ymm14, %ymm14          /* w2 */
        vdivpd  %ymm5, %ymm15, %ymm15          /* w3 */
        /* candidate 1: (a01*u0 + a02*u1) + a03*u2 */
        vmulpd  \a01(%rip), %ymm8, %ymm5
        vmulpd  \a02(%rip), %ymm9, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        vmulpd  \a03(%rip), %ymm10, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        vmulpd  %ymm13, %ymm5, %ymm6
        vdivpd  LC6(%rip), %ymm6, %ymm6
        vmovapd %ymm6, %ymm7
        /* candidate 2: (a11*u1 + a12*u2) + a13*u3 */
        vmulpd  \a11(%rip), %ymm9, %ymm5
        vmulpd  \a12(%rip), %ymm10, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        vmulpd  \a13(%rip), %ymm11, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        vmulpd  %ymm14, %ymm5, %ymm6
        vdivpd  LC6(%rip), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm7, %ymm7
        /* candidate 3: (a21*u2 + a22*u3) + a23*u4 */
        vmulpd  \a21(%rip), %ymm10, %ymm5
        vmulpd  \a22(%rip), %ymm11, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        vmulpd  \a23(%rip), %ymm12, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        vmulpd  %ymm15, %ymm5, %ymm6
        vdivpd  LC6(%rip), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm7, %ymm7
.endm

/*
 * Process four consecutive variables of the current cell.
 * r11: &q[7*i] (+32 for the second chunk), rcx: &qm[7*i] (+32),
 * r8: &qp[7*i] (+32), r10: address of the lane mask on the stack,
 * ymm0 = f, ymm1 = 1-f.
 * Loads/stores use vmaskmovpd with the chunk mask; loads are always
 * in-bounds anyway, stores of the last chunk must be clipped.
 */
.macro CHUNK
        vmovupd (%r10), %ymm5                  /* lane mask */
        vmaskmovpd (%r11), %ymm5, %ymm8        /* s0 */
        vmaskmovpd 56(%r11), %ymm5, %ymm9      /* s1 */
        vmaskmovpd 112(%r11), %ymm5, %ymm10    /* s2 */
        vmaskmovpd 168(%r11), %ymm5, %ymm11    /* s3 */
        vmaskmovpd 224(%r11), %ymm5, %ymm12    /* s4 */

        /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
        vmulpd  LC2(%rip), %ymm9, %ymm5
        vsubpd  %ymm5, %ymm8, %ymm5
        vaddpd  %ymm10, %ymm5, %ymm5
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  LC13(%rip), %ymm5, %ymm2
        vmulpd  LC4(%rip), %ymm9, %ymm6
        vsubpd  %ymm6, %ymm8, %ymm6
        vaddpd  %ymm10, %ymm10, %ymm7
        vaddpd  %ymm10, %ymm7, %ymm7           /* 3*s2 */
        vaddpd  %ymm7, %ymm6, %ymm6
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  LC14(%rip), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2            /* b1 */

        /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
        vmulpd  LC2(%rip), %ymm10, %ymm5
        vsubpd  %ymm5, %ymm9, %ymm5
        vaddpd  %ymm11, %ymm5, %ymm5
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  LC13(%rip), %ymm5, %ymm3
        vsubpd  %ymm11, %ymm9, %ymm6
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  LC14(%rip), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3            /* b2 */

        /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
        vmulpd  LC2(%rip), %ymm11, %ymm5
        vsubpd  %ymm5, %ymm10, %ymm5
        vaddpd  %ymm12, %ymm5, %ymm5
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  LC13(%rip), %ymm5, %ymm4
        vmulpd  LC3(%rip), %ymm10, %ymm5       /* 3*s2 */
        vmulpd  LC4(%rip), %ymm11, %ymm6       /* 4*s3 */
        vsubpd  %ymm6, %ymm5, %ymm5
        vaddpd  %ymm12, %ymm5, %ymm5
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  LC14(%rip), %ymm5, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4            /* b3 */

        /* tau = |b1-b3|; ck = 1 + tau/(bk + 1e-36) */
        vsubpd  %ymm4, %ymm2, %ymm5
        vandpd  LABS(%rip), %ymm5, %ymm5       /* |.| */
        vaddpd  LEPS(%rip), %ymm2, %ymm6
        vdivpd  %ymm6, %ymm5, %ymm6
        vaddpd  LONE(%rip), %ymm6, %ymm2       /* c1 */
        vaddpd  LEPS(%rip), %ymm3, %ymm6
        vdivpd  %ymm6, %ymm5, %ymm6
        vaddpd  LONE(%rip), %ymm6, %ymm3       /* c2 */
        vaddpd  LEPS(%rip), %ymm4, %ymm6
        vdivpd  %ymm6, %ymm5, %ymm6
        vaddpd  LONE(%rip), %ymm6, %ymm4       /* c3 */

        /* right face: d = (0.1, 0.6, 0.3) */
        WFACE   LD01, LD06, LD03, LC2, LN7, LC11, LM1, LC5, LC2, LC2, LC5, LM1
        vmovupd %ymm7, 64(%rsp)                /* stash r */

        /* left face: d = (0.3, 0.6, 0.1) */
        WFACE   LD03, LD06, LD01, LM1, LC5, LC2, LC2, LC5, LM1, LC11, LN7, LC2

        /* blend with cell value: r <- f*r + (1-f)*s2 ; l likewise */
        vmulpd  %ymm1, %ymm10, %ymm15          /* (1-f)*s2 */
        vmovupd 64(%rsp), %ymm14               /* r */
        vmulpd  %ymm0, %ymm14, %ymm14
        vaddpd  %ymm15, %ymm14, %ymm14         /* blended r */
        vmulpd  %ymm0, %ymm7, %ymm13
        vaddpd  %ymm15, %ymm13, %ymm13         /* blended l */

        /* if (r-s2)*(s2-l) <= 0 then r <- s2, l <- s2 */
        vsubpd  %ymm10, %ymm14, %ymm7          /* r - s2 */
        vsubpd  %ymm13, %ymm10, %ymm2          /* s2 - l */
        vmulpd  %ymm2, %ymm7, %ymm7
        vcmppd  $2, LZERO(%rip), %ymm7, %ymm7  /* mask: product <= 0 */
        vblendvpd %ymm7, %ymm10, %ymm14, %ymm14
        vblendvpd %ymm7, %ymm10, %ymm13, %ymm13

        /* store qp (r) and qm (l) */
        vmovupd (%r10), %ymm2                  /* lane mask */
        vmaskmovpd %ymm14, %ymm2, (%r8)
        vmaskmovpd %ymm13, %ymm2, (%rcx)
.endm

spark_weno:
        subq    $128, %rsp
        movsd   %xmm0, 96(%rsp)                /* smalldens */
        movsd   %xmm1, 104(%rsp)               /* smallpres */
        vmovapd LALL(%rip), %ymm0
        vmovupd %ymm0, (%rsp)                  /* mask: all lanes */
        vmovapd LMHI(%rip), %ymm0
        vmovupd %ymm0, 32(%rsp)                /* mask: lanes 0..2 */
        movq    %rdi, %r9                      /* n */
        movq    %rsi, %r11                     /* moving q base (7*i doubles) */
        testq   %r9, %r9
        je      .Ldone

.Lcell:
        vbroadcastsd (%rdx), %ymm0             /* f = flat[i] */
        vmovapd LONE(%rip), %ymm1
        vsubpd  %ymm0, %ymm1, %ymm1            /* 1 - f */
        addq    $8, %rdx

        movq    %rsp, %r10                     /* full mask */
        CHUNK                                  /* variables 0..3 */

        addq    $32, %r11                      /* advance to variable 4 */
        addq    $32, %rcx
        addq    $32, %r8
        leaq    32(%rsp), %r10                 /* 3-lane mask */
        CHUNK                                  /* variables 4..6 */
        subq    $32, %r11
        subq    $32, %rcx
        subq    $32, %r8

        /* floors: density (var 0) and pressure (var 4) */
        vmovsd  (%rcx), %xmm3
        vmaxsd  96(%rsp), %xmm3, %xmm3
        vmovsd  %xmm3, (%rcx)
        vmovsd  (%r8), %xmm3
        vmaxsd  96(%rsp), %xmm3, %xmm3
        vmovsd  %xmm3, (%r8)
        vmovsd  32(%rcx), %xmm3
        vmaxsd  104(%rsp), %xmm3, %xmm3
        vmovsd  %xmm3, 32(%rcx)
        vmovsd  32(%r8), %xmm3
        vmaxsd  104(%rsp), %xmm3, %xmm3
        vmovsd  %xmm3, 32(%r8)

        addq    $56, %r11
        addq    $56, %rcx
        addq    $56, %r8
        decq    %r9
        jnz     .Lcell

.Ldone:
        vzeroupper
        addq    $128, %rsp
        ret

        .size   spark_weno, .-spark_weno
