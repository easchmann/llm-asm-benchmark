/* spark_weno: 5-point WENO reconstruction with flattening, AVX2 (no FMA, no AVX-512) */

        .section .rodata
        .align 32
.Ltwo:      .quad 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000
.Lthree:    .quad 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000
.Lfour:     .quad 0x4010000000000000, 0x4010000000000000, 0x4010000000000000, 0x4010000000000000
.Lc13_12:   .quad 0x3FF1555555555555, 0x3FF1555555555555, 0x3FF1555555555555, 0x3FF1555555555555
.Lquarter:  .quad 0x3FD0000000000000, 0x3FD0000000000000, 0x3FD0000000000000, 0x3FD0000000000000
.Leps:      .quad 0x38754484932D2E72, 0x38754484932D2E72, 0x38754484932D2E72, 0x38754484932D2E72
.Lone:      .quad 0x3FF0000000000000, 0x3FF0000000000000, 0x3FF0000000000000, 0x3FF0000000000000
.Lp1:       .quad 0x3FB999999999999A, 0x3FB999999999999A, 0x3FB999999999999A, 0x3FB999999999999A
.Lp6:       .quad 0x3FE3333333333333, 0x3FE3333333333333, 0x3FE3333333333333, 0x3FE3333333333333
.Lp3:       .quad 0x3FD3333333333333, 0x3FD3333333333333, 0x3FD3333333333333, 0x3FD3333333333333
.Lc1_3:     .quad 0x3FD5555555555555, 0x3FD5555555555555, 0x3FD5555555555555, 0x3FD5555555555555
.Lcm7_6:    .quad 0xBFF2AAAAAAAAAAAB, 0xBFF2AAAAAAAAAAAB, 0xBFF2AAAAAAAAAAAB, 0xBFF2AAAAAAAAAAAB
.Lc11_6:    .quad 0x3FFD555555555555, 0x3FFD555555555555, 0x3FFD555555555555, 0x3FFD555555555555
.Lcm1_6:    .quad 0xBFC5555555555555, 0xBFC5555555555555, 0xBFC5555555555555, 0xBFC5555555555555
.Lc5_6:     .quad 0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB, 0x3FEAAAAAAAAAAAAB
.Labs:      .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.Lzero:     .quad 0x0000000000000000, 0x0000000000000000, 0x0000000000000000, 0x0000000000000000

        .text

/*
 * Register usage inside WENO macro:
 *   ymm0..ymm4 : s0..s4
 *   ymm5       : up (result)         ymm7 : b1 then um (result)
 *   ymm6,ymm10 : scratch             ymm8 : b2        ymm9 : b3
 *   ymm11..13  : a1,a2,a3
 *   ymm14      : f (broadcast)       ymm15 : 1 - f
 * Pointers: rsi = q + 56*i, rdx = flat + 8*i, rcx = qm + 56*i, r8 = qp + 56*i
 */
.macro WENO off
        /* load the five stencil cells, 4 variables per lane */
        vmovupd \off+0(%rsi),   %ymm0
        vmovupd \off+56(%rsi),  %ymm1
        vmovupd \off+112(%rsi), %ymm2
        vmovupd \off+168(%rsi), %ymm3
        vmovupd \off+224(%rsi), %ymm4

        /* ---- b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 ---- */
        vmulpd  .Ltwo(%rip),    %ymm1, %ymm5
        vsubpd  %ymm5, %ymm0, %ymm5
        vaddpd  %ymm2, %ymm5, %ymm5
        vmulpd  .Lfour(%rip),   %ymm1, %ymm6
        vsubpd  %ymm6, %ymm0, %ymm6
        vmulpd  .Lthree(%rip),  %ymm2, %ymm7
        vaddpd  %ymm7, %ymm6, %ymm6
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  .Lc13_12(%rip), %ymm5, %ymm5
        vmulpd  .Lquarter(%rip),%ymm6, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm7

        /* ---- b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 ---- */
        vmulpd  .Ltwo(%rip),    %ymm2, %ymm5
        vsubpd  %ymm5, %ymm1, %ymm5
        vaddpd  %ymm3, %ymm5, %ymm5
        vsubpd  %ymm3, %ymm1, %ymm6
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  .Lc13_12(%rip), %ymm5, %ymm5
        vmulpd  .Lquarter(%rip),%ymm6, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm8

        /* ---- b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 ---- */
        vmulpd  .Ltwo(%rip),    %ymm3, %ymm5
        vsubpd  %ymm5, %ymm2, %ymm5
        vaddpd  %ymm4, %ymm5, %ymm5
        vmulpd  .Lthree(%rip),  %ymm2, %ymm6
        vmulpd  .Lfour(%rip),   %ymm3, %ymm9
        vsubpd  %ymm9, %ymm6, %ymm6
        vaddpd  %ymm4, %ymm6, %ymm6
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  .Lc13_12(%rip), %ymm5, %ymm5
        vmulpd  .Lquarter(%rip),%ymm6, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm9

        /* ---- tau = |b1-b3| ; bk = 1 + tau/(bk+1e-36) ---- */
        vsubpd  %ymm9, %ymm7, %ymm10
        vandpd  .Labs(%rip), %ymm10, %ymm10
        vaddpd  .Leps(%rip), %ymm7, %ymm7
        vdivpd  %ymm7, %ymm10, %ymm7
        vaddpd  .Lone(%rip), %ymm7, %ymm7
        vaddpd  .Leps(%rip), %ymm8, %ymm8
        vdivpd  %ymm8, %ymm10, %ymm8
        vaddpd  .Lone(%rip), %ymm8, %ymm8
        vaddpd  .Leps(%rip), %ymm9, %ymm9
        vdivpd  %ymm9, %ymm10, %ymm9
        vaddpd  .Lone(%rip), %ymm9, %ymm9

        /* ================= up (right face) ================= */
        vmulpd  .Lp1(%rip), %ymm7, %ymm11       /* a1 = 0.1*b1 */
        vmulpd  .Lp6(%rip), %ymm8, %ymm12       /* a2 = 0.6*b2 */
        vmulpd  .Lp3(%rip), %ymm9, %ymm13       /* a3 = 0.3*b3 */
        vaddpd  %ymm12, %ymm11, %ymm10
        vaddpd  %ymm13, %ymm10, %ymm10
        vmovapd .Lone(%rip), %ymm5
        vdivpd  %ymm10, %ymm5, %ymm10           /* inv */
        vmulpd  %ymm10, %ymm11, %ymm11          /* inv*a1 */
        vmulpd  %ymm10, %ymm12, %ymm12
        vmulpd  %ymm10, %ymm13, %ymm13

        /* P1 = 2/6 s0 - 7/6 s1 + 11/6 s2 */
        vmulpd  .Lc1_3(%rip),  %ymm0, %ymm5
        vmulpd  .Lcm7_6(%rip), %ymm1, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        vmulpd  .Lc11_6(%rip), %ymm2, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        vmulpd  %ymm11, %ymm5, %ymm5
        /* P2 = -1/6 s1 + 5/6 s2 + 2/6 s3 */
        vmulpd  .Lcm1_6(%rip), %ymm1, %ymm6
        vmulpd  .Lc5_6(%rip),  %ymm2, %ymm10
        vaddpd  %ymm10, %ymm6, %ymm6
        vmulpd  .Lc1_3(%rip),  %ymm3, %ymm10
        vaddpd  %ymm10, %ymm6, %ymm6
        vmulpd  %ymm12, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        /* P3 = 2/6 s2 + 5/6 s3 - 1/6 s4 */
        vmulpd  .Lc1_3(%rip),  %ymm2, %ymm6
        vmulpd  .Lc5_6(%rip),  %ymm3, %ymm10
        vaddpd  %ymm10, %ymm6, %ymm6
        vmulpd  .Lcm1_6(%rip), %ymm4, %ymm10
        vaddpd  %ymm10, %ymm6, %ymm6
        vmulpd  %ymm13, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        /* flattening: up = f*up + (1-f)*s2 */
        vmulpd  %ymm14, %ymm5, %ymm5
        vmulpd  %ymm15, %ymm2, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5

        /* ================= um (left face) ================= */
        vmulpd  .Lp3(%rip), %ymm7, %ymm11       /* a1 = 0.3*b1 */
        vmulpd  .Lp6(%rip), %ymm8, %ymm12       /* a2 = 0.6*b2 */
        vmulpd  .Lp1(%rip), %ymm9, %ymm13       /* a3 = 0.1*b3 */
        vaddpd  %ymm12, %ymm11, %ymm10
        vaddpd  %ymm13, %ymm10, %ymm10
        vmovapd .Lone(%rip), %ymm6
        vdivpd  %ymm10, %ymm6, %ymm10           /* inv */
        vmulpd  %ymm10, %ymm11, %ymm11
        vmulpd  %ymm10, %ymm12, %ymm12
        vmulpd  %ymm10, %ymm13, %ymm13

        /* Q1 = -1/6 s0 + 5/6 s1 + 2/6 s2 */
        vmulpd  .Lcm1_6(%rip), %ymm0, %ymm6
        vmulpd  .Lc5_6(%rip),  %ymm1, %ymm10
        vaddpd  %ymm10, %ymm6, %ymm6
        vmulpd  .Lc1_3(%rip),  %ymm2, %ymm10
        vaddpd  %ymm10, %ymm6, %ymm6
        vmulpd  %ymm11, %ymm6, %ymm7
        /* Q2 = 2/6 s1 + 5/6 s2 - 1/6 s3 */
        vmulpd  .Lc1_3(%rip),  %ymm1, %ymm6
        vmulpd  .Lc5_6(%rip),  %ymm2, %ymm10
        vaddpd  %ymm10, %ymm6, %ymm6
        vmulpd  .Lcm1_6(%rip), %ymm3, %ymm10
        vaddpd  %ymm10, %ymm6, %ymm6
        vmulpd  %ymm12, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm7, %ymm7
        /* Q3 = 11/6 s2 - 7/6 s3 + 2/6 s4 */
        vmulpd  .Lc11_6(%rip), %ymm2, %ymm6
        vmulpd  .Lcm7_6(%rip), %ymm3, %ymm10
        vaddpd  %ymm10, %ymm6, %ymm6
        vmulpd  .Lc1_3(%rip),  %ymm4, %ymm10
        vaddpd  %ymm10, %ymm6, %ymm6
        vmulpd  %ymm13, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm7, %ymm7
        /* flattening: um = f*um + (1-f)*s2 */
        vmulpd  %ymm14, %ymm7, %ymm7
        vmulpd  %ymm15, %ymm2, %ymm6
        vaddpd  %ymm6, %ymm7, %ymm7

        /* monotonicity: if ((up-s2)*(s2-um) <= 0) up = um = s2 */
        vsubpd  %ymm2, %ymm5, %ymm10
        vsubpd  %ymm7, %ymm2, %ymm11
        vmulpd  %ymm11, %ymm10, %ymm10
        vcmppd  $0x12, .Lzero(%rip), %ymm10, %ymm10     /* LE_OQ: false for NaN */
        vblendvpd %ymm10, %ymm2, %ymm5, %ymm5
        vblendvpd %ymm10, %ymm2, %ymm7, %ymm7

        vmovupd %ymm5, \off(%r8)                /* qp */
        vmovupd %ymm7, \off(%rcx)               /* qm */
.endm

        .globl  spark_weno
        .type   spark_weno, @function
spark_weno:
        /* rdi=n, rsi=q, rdx=flat, rcx=qm, r8=qp, xmm0=smalldens, xmm1=smallpres */
        testq   %rdi, %rdi
        jle     .Ldone
        vmovsd  %xmm0, -8(%rsp)                 /* red zone: smalldens */
        vmovsd  %xmm1, -16(%rsp)                /* red zone: smallpres */

        .align  16
.Lloop:
        vbroadcastsd (%rdx), %ymm14             /* f = flat[i] */
        vmovapd .Lone(%rip), %ymm15
        vsubpd  %ymm14, %ymm15, %ymm15          /* 1 - f */

        WENO    0                               /* variables 0..3 */
        WENO    24                              /* variables 3..6 (lane 0 redundant) */

        /* floors on density and pressure */
        vmovsd  -8(%rsp), %xmm0                 /* smalldens */
        vmovsd  (%r8), %xmm2
        vmaxsd  %xmm2, %xmm0, %xmm2
        vmovsd  %xmm2, (%r8)
        vmovsd  (%rcx), %xmm2
        vmaxsd  %xmm2, %xmm0, %xmm2
        vmovsd  %xmm2, (%rcx)
        vmovsd  -16(%rsp), %xmm1                /* smallpres */
        vmovsd  32(%r8), %xmm2
        vmaxsd  %xmm2, %xmm1, %xmm2
        vmovsd  %xmm2, 32(%r8)
        vmovsd  32(%rcx), %xmm2
        vmaxsd  %xmm2, %xmm1, %xmm2
        vmovsd  %xmm2, 32(%rcx)

        addq    $56, %rsi
        addq    $8,  %rdx
        addq    $56, %rcx
        addq    $56, %r8
        decq    %rdi
        jne     .Lloop

.Ldone:
        vzeroupper
        ret
        .size   spark_weno, .-spark_weno

        .section .note.GNU-stack,"",@progbits
