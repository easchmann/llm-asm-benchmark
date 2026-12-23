/* spark_weno: fifth-order WENO-Z reconstruction (call-id 615965) */

        .section .rodata
        .align 32
C2:     .double 2.0, 2.0, 2.0, 2.0
C3:     .double 3.0, 3.0, 3.0, 3.0
C4:     .double 4.0, 4.0, 4.0, 4.0
C5:     .double 5.0, 5.0, 5.0, 5.0
C6:     .double 6.0, 6.0, 6.0, 6.0
C7:     .double 7.0, 7.0, 7.0, 7.0
C11:    .double 11.0, 11.0, 11.0, 11.0
C13_12: .quad 0x3FF1555555555555, 0x3FF1555555555555
        .quad 0x3FF1555555555555, 0x3FF1555555555555
C0_25:  .double 0.25, 0.25, 0.25, 0.25
C0_1:   .double 0.1, 0.1, 0.1, 0.1
C0_3:   .double 0.3, 0.3, 0.3, 0.3
C0_6:   .double 0.6, 0.6, 0.6, 0.6
CONE:   .double 1.0, 1.0, 1.0, 1.0
CEPS:   .double 1e-36, 1e-36, 1e-36, 1e-36
CABS:   .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
        .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

        .text

/* ---------------------------------------------------------------
   WENOBLK <byte offset inside the cell>

   r9  = &q[7*i]      (i.e. cell i-2, variable 0)
   r10 = &qm[7*i]
   r11 = &qp[7*i]
   rdx = &flat[i]

   Handles 4 variables at a time:
     s0..s4  -> ymm0..ymm4
   --------------------------------------------------------------- */
.macro WENOBLK off
        vmovupd \off+0(%r9),   %ymm0            /* s0 = cell i-2 */
        vmovupd \off+56(%r9),  %ymm1            /* s1 = cell i-1 */
        vmovupd \off+112(%r9), %ymm2            /* s2 = cell i   */
        vmovupd \off+168(%r9), %ymm3            /* s3 = cell i+1 */
        vmovupd \off+224(%r9), %ymm4            /* s4 = cell i+2 */

        /* ---- b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 -> ymm5 */
        vmulpd  C2(%rip), %ymm1, %ymm6
        vsubpd  %ymm6, %ymm0, %ymm5
        vaddpd  %ymm2, %ymm5, %ymm5
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  C13_12(%rip), %ymm5, %ymm5
        vmulpd  C4(%rip), %ymm1, %ymm6
        vsubpd  %ymm6, %ymm0, %ymm7
        vmulpd  C3(%rip), %ymm2, %ymm6
        vaddpd  %ymm6, %ymm7, %ymm7
        vmulpd  %ymm7, %ymm7, %ymm7
        vmulpd  C0_25(%rip), %ymm7, %ymm7
        vaddpd  %ymm7, %ymm5, %ymm5

        /* ---- b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 -> ymm6 */
        vmulpd  C2(%rip), %ymm2, %ymm6
        vsubpd  %ymm6, %ymm1, %ymm7
        vaddpd  %ymm3, %ymm7, %ymm7
        vmulpd  %ymm7, %ymm7, %ymm7
        vmulpd  C13_12(%rip), %ymm7, %ymm6
        vsubpd  %ymm3, %ymm1, %ymm7
        vmulpd  %ymm7, %ymm7, %ymm7
        vmulpd  C0_25(%rip), %ymm7, %ymm7
        vaddpd  %ymm7, %ymm6, %ymm6

        /* ---- b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 -> ymm7 */
        vmulpd  C2(%rip), %ymm3, %ymm7
        vsubpd  %ymm7, %ymm2, %ymm8
        vaddpd  %ymm4, %ymm8, %ymm8
        vmulpd  %ymm8, %ymm8, %ymm8
        vmulpd  C13_12(%rip), %ymm8, %ymm7
        vmulpd  C3(%rip), %ymm2, %ymm8
        vmulpd  C4(%rip), %ymm3, %ymm9
        vsubpd  %ymm9, %ymm8, %ymm8
        vaddpd  %ymm4, %ymm8, %ymm8
        vmulpd  %ymm8, %ymm8, %ymm8
        vmulpd  C0_25(%rip), %ymm8, %ymm8
        vaddpd  %ymm8, %ymm7, %ymm7

        /* ---- tau = |b1 - b3| -> ymm8 */
        vsubpd  %ymm7, %ymm5, %ymm8
        vandpd  CABS(%rip), %ymm8, %ymm8

        /* ---- c_k = 1 + tau/(b_k + 1e-36) */
        vaddpd  CEPS(%rip), %ymm5, %ymm9
        vdivpd  %ymm9, %ymm8, %ymm9
        vaddpd  CONE(%rip), %ymm9, %ymm9        /* c1 */
        vaddpd  CEPS(%rip), %ymm6, %ymm10
        vdivpd  %ymm10, %ymm8, %ymm10
        vaddpd  CONE(%rip), %ymm10, %ymm10      /* c2 */
        vaddpd  CEPS(%rip), %ymm7, %ymm11
        vdivpd  %ymm11, %ymm8, %ymm11
        vaddpd  CONE(%rip), %ymm11, %ymm11      /* c3 */

        /* =========== right face =========== */
        vmulpd  C0_1(%rip), %ymm9,  %ymm5       /* a1 = 0.1*c1 */
        vmulpd  C0_6(%rip), %ymm10, %ymm6       /* a2 = 0.6*c2 */
        vmulpd  C0_3(%rip), %ymm11, %ymm7       /* a3 = 0.3*c3 */
        vaddpd  %ymm6, %ymm5, %ymm12
        vaddpd  %ymm7, %ymm12, %ymm12           /* A */

        /* a1*(2s0 - 7s1 + 11s2) */
        vmulpd  C2(%rip), %ymm0, %ymm13
        vmulpd  C7(%rip), %ymm1, %ymm14
        vsubpd  %ymm14, %ymm13, %ymm13
        vmulpd  C11(%rip), %ymm2, %ymm14
        vaddpd  %ymm14, %ymm13, %ymm13
        vmulpd  %ymm5, %ymm13, %ymm13
        /* a2*(-s1 + 5s2 + 2s3) */
        vmulpd  C5(%rip), %ymm2, %ymm14
        vsubpd  %ymm1, %ymm14, %ymm14
        vmulpd  C2(%rip), %ymm3, %ymm15
        vaddpd  %ymm15, %ymm14, %ymm14
        vmulpd  %ymm6, %ymm14, %ymm14
        vaddpd  %ymm14, %ymm13, %ymm13
        /* a3*(2s2 + 5s3 - s4) */
        vmulpd  C2(%rip), %ymm2, %ymm14
        vmulpd  C5(%rip), %ymm3, %ymm15
        vaddpd  %ymm15, %ymm14, %ymm14
        vsubpd  %ymm4, %ymm14, %ymm14
        vmulpd  %ymm7, %ymm14, %ymm14
        vaddpd  %ymm14, %ymm13, %ymm13

        vmulpd  C6(%rip), %ymm12, %ymm12        /* 6*A */
        vdivpd  %ymm12, %ymm13, %ymm13          /* right (unflattened) */

        /* =========== left face =========== */
        vmulpd  C0_3(%rip), %ymm9,  %ymm5       /* 0.3*c1 */
        vmulpd  C0_1(%rip), %ymm11, %ymm7       /* 0.1*c3 */
        vaddpd  %ymm6, %ymm5, %ymm12
        vaddpd  %ymm7, %ymm12, %ymm12           /* B */

        /* w1*(-s0 + 5s1 + 2s2) */
        vmulpd  C5(%rip), %ymm1, %ymm14
        vsubpd  %ymm0, %ymm14, %ymm14
        vmulpd  C2(%rip), %ymm2, %ymm15
        vaddpd  %ymm15, %ymm14, %ymm14
        vmulpd  %ymm5, %ymm14, %ymm14
        /* w2*(2s1 + 5s2 - s3) */
        vmulpd  C2(%rip), %ymm1, %ymm15
        vmulpd  C5(%rip), %ymm2, %ymm9
        vaddpd  %ymm9, %ymm15, %ymm15
        vsubpd  %ymm3, %ymm15, %ymm15
        vmulpd  %ymm6, %ymm15, %ymm15
        vaddpd  %ymm15, %ymm14, %ymm14
        /* w3*(11s2 - 7s3 + 2s4) */
        vmulpd  C11(%rip), %ymm2, %ymm15
        vmulpd  C7(%rip), %ymm3, %ymm9
        vsubpd  %ymm9, %ymm15, %ymm15
        vmulpd  C2(%rip), %ymm4, %ymm9
        vaddpd  %ymm9, %ymm15, %ymm15
        vmulpd  %ymm7, %ymm15, %ymm15
        vaddpd  %ymm15, %ymm14, %ymm14

        vmulpd  C6(%rip), %ymm12, %ymm12        /* 6*B */
        vdivpd  %ymm12, %ymm14, %ymm14          /* left (unflattened) */

        /* =========== flattening =========== */
        vbroadcastsd (%rdx), %ymm15             /* f */
        vmovapd CONE(%rip), %ymm9
        vsubpd  %ymm15, %ymm9, %ymm9            /* 1 - f */
        vmulpd  %ymm9, %ymm2, %ymm5             /* (1-f)*s2 */
        vmulpd  %ymm15, %ymm13, %ymm13
        vaddpd  %ymm5, %ymm13, %ymm13           /* right */
        vmulpd  %ymm15, %ymm14, %ymm14
        vaddpd  %ymm5, %ymm14, %ymm14           /* left  */

        /* =========== monotonicity test =========== */
        vsubpd  %ymm2, %ymm13, %ymm15           /* right - s2 */
        vsubpd  %ymm14, %ymm2, %ymm5            /* s2 - left  */
        vmulpd  %ymm5, %ymm15, %ymm15           /* product     */
        vxorpd  %ymm9, %ymm9, %ymm9
        vcmppd  $1, %ymm15, %ymm9, %ymm15       /* keep where 0 < product */
        vblendvpd %ymm15, %ymm13, %ymm2, %ymm13
        vblendvpd %ymm15, %ymm14, %ymm2, %ymm14

        vmovupd %ymm14, \off(%r10)              /* qm */
        vmovupd %ymm13, \off(%r11)              /* qp */
.endm

        .globl spark_weno
        .type  spark_weno,@function
spark_weno:
        testq   %rdi, %rdi
        jle     .Lret

        subq    $16, %rsp
        vmovsd  %xmm0, (%rsp)                   /* smalldens */
        vmovsd  %xmm1, 8(%rsp)                  /* smallpres */

        movq    %rsi, %r9                       /* q  */
        movq    %rcx, %r10                      /* qm */
        movq    %r8,  %r11                      /* qp */

.Lloop:
        WENOBLK 0                               /* variables 0..3 */
        WENOBLK 24                              /* variables 3..6 */

        /* density floor (variable 0) */
        vmovsd  (%r10), %xmm5
        vmaxsd  (%rsp), %xmm5, %xmm5
        vmovsd  %xmm5, (%r10)
        vmovsd  (%r11), %xmm5
        vmaxsd  (%rsp), %xmm5, %xmm5
        vmovsd  %xmm5, (%r11)
        /* pressure floor (variable 4) */
        vmovsd  32(%r10), %xmm5
        vmaxsd  8(%rsp), %xmm5, %xmm5
        vmovsd  %xmm5, 32(%r10)
        vmovsd  32(%r11), %xmm5
        vmaxsd  8(%rsp), %xmm5, %xmm5
        vmovsd  %xmm5, 32(%r11)

        addq    $56, %r9
        addq    $56, %r10
        addq    $56, %r11
        addq    $8,  %rdx
        decq    %rdi
        jne     .Lloop

        addq    $16, %rsp
.Lret:
        vzeroupper
        ret
        .size spark_weno, .-spark_weno
        .section .note.GNU-stack,"",@progbits
