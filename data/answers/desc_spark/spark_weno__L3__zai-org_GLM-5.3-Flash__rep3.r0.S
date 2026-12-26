/* ------------------------------------------------------------------
   spark_weno — fifth-order WENO-Z face reconstruction, AVX2 vectorized
     4 primitive variables reconstructed per vector (4 doubles at a
     time); the 7 variables of a cell are processed as one full batch
     of 4 plus one masked batch of 3.

   void spark_weno(long n, const double *q, const double *flat,
                   double smalldens, double smallpres,
                   double *qm, double *qp)
   System V AMD64: n=%rdi, q=%rsi, flat=%rdx, smalldens=%xmm0,
                   smallpres=%xmm1, qm=%rcx, qp=%r8
------------------------------------------------------------------ */
    .text
    .globl spark_weno
    .type  spark_weno, @function

    .section .rodata
    .balign 32
LC2:    .double 2.0, 2.0, 2.0, 2.0
LC3:    .double 3.0, 3.0, 3.0, 3.0
LC4:    .double 4.0, 4.0, 4.0, 4.0
LC5:    .double 5.0, 5.0, 5.0, 5.0
LC7:    .double 7.0, 7.0, 7.0, 7.0
LC11:   .double 11.0, 11.0, 11.0, 11.0
LC1312: .double 1.0833333333333333, 1.0833333333333333
        .double 1.0833333333333333, 1.0833333333333333        /* 13/12 */
LC025:  .double 0.25, 0.25, 0.25, 0.25
LCONE:  .double 1.0, 1.0, 1.0, 1.0
LCEPS:  .double 1e-36, 1e-36, 1e-36, 1e-36
LCS61:  .double 0.016666666666666666, 0.016666666666666666
        .double 0.016666666666666666, 0.016666666666666666    /* 0.1/6 */
LCTEN:  .double 0.1, 0.1, 0.1, 0.1                            /* 0.6/6 */
LCTWN:  .double 0.05, 0.05, 0.05, 0.05                        /* 0.3/6 */
LCABS:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
        .quad 0x7fffffffffffffff, 0x7fffffffffffffff          /* abs mask */
LCM3:   .quad -1, -1, -1, 0                                   /* 3-lane mask */

/* RECON off — reconstruct 4 consecutive variables of a cell.
   off = 0 : variables v=0..3, plain loads/stores.
   off = 32: variables v=4..6 (lane 3 masked out).
   bases: %rbx = &q[7i], %r10 = &qm[7i], %r11 = &qp[7i], %rdx = &flat[i] */
    .macro RECON off
    leaq       \off(%rbx), %r9
    leaq       \off(%r10), %rsi
    leaq       \off(%r11), %rdi
.if \off
    vmovapd    LCM3(%rip), %ymm15
    vmaskmovpd 0(%r9), %ymm15, %ymm0
    vmaskmovpd 8(%r9), %ymm15, %ymm1
    vmaskmovpd 16(%r9), %ymm15, %ymm2
    vmaskmovpd 24(%r9), %ymm15, %ymm3
    vmaskmovpd 32(%r9), %ymm15, %ymm4
.else
    vmovupd    0(%r9), %ymm0
    vmovupd    8(%r9), %ymm1
    vmovupd    16(%r9), %ymm2
    vmovupd    24(%r9), %ymm3
    vmovupd    32(%r9), %ymm4
.endif
    /* ymm0..4 = s0..s4 */

    /* b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2 */
    vaddpd     %ymm1, %ymm1, %ymm5
    vsubpd     %ymm5, %ymm0, %ymm5
    vaddpd     %ymm2, %ymm5, %ymm5
    vmulpd     LC4(%rip), %ymm1, %ymm6
    vsubpd     %ymm6, %ymm0, %ymm6
    vmulpd     LC3(%rip), %ymm2, %ymm7
    vaddpd     %ymm7, %ymm6, %ymm6
    vmulpd     %ymm5, %ymm5, %ymm7
    vmulpd     LC1312(%rip), %ymm7, %ymm7
    vmulpd     %ymm6, %ymm6, %ymm8
    vmulpd     LC025(%rip), %ymm8, %ymm8
    vaddpd     %ymm8, %ymm7, %ymm8          /* b1 */

    /* b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2 */
    vaddpd     %ymm2, %ymm2, %ymm5
    vsubpd     %ymm5, %ymm1, %ymm5
    vaddpd     %ymm3, %ymm5, %ymm5
    vsubpd     %ymm3, %ymm1, %ymm6
    vmulpd     %ymm5, %ymm5, %ymm7
    vmulpd     LC1312(%rip), %ymm7, %ymm7
    vmulpd     %ymm6, %ymm6, %ymm9
    vmulpd     LC025(%rip), %ymm9, %ymm9
    vaddpd     %ymm9, %ymm7, %ymm9          /* b2 */

    /* b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2 */
    vaddpd     %ymm3, %ymm3, %ymm5
    vsubpd     %ymm5, %ymm2, %ymm5
    vaddpd     %ymm4, %ymm5, %ymm5
    vmulpd     LC3(%rip), %ymm2, %ymm6
    vmulpd     LC4(%rip), %ymm3, %ymm7
    vsubpd     %ymm7, %ymm6, %ymm6
    vaddpd     %ymm4, %ymm6, %ymm6
    vmulpd     %ymm5, %ymm5, %ymm7
    vmulpd     LC1312(%rip), %ymm7, %ymm7
    vmulpd     %ymm6, %ymm6, %ymm10
    vmulpd     LC025(%rip), %ymm10, %ymm10
    vaddpd     %ymm10, %ymm7, %ymm10        /* b3 */

    /* tau = |b1-b3| */
    vsubpd     %ymm10, %ymm8, %ymm7
    vandpd     LCABS(%rip), %ymm7, %ymm7

    /* c_k = 1 + tau / (b_k + 1e-36) */
    vaddpd     LCEPS(%rip), %ymm8, %ymm11
    vdivpd     %ymm11, %ymm7, %ymm13
    vaddpd     LCONE(%rip), %ymm13, %ymm13  /* c1 */
    vaddpd     LCEPS(%rip), %ymm9, %ymm11
    vdivpd     %ymm11, %ymm7, %ymm14
    vaddpd     LCONE(%rip), %ymm14, %ymm14  /* c2 */
    vaddpd     LCEPS(%rip), %ymm10, %ymm11
    vdivpd     %ymm11, %ymm7, %ymm15
    vaddpd     LCONE(%rip), %ymm15, %ymm15  /* c3 */

    /* right face: weights 0.1c1, 0.6c2, 0.3c3 (with the shared 1/6 of the
       candidates folded into the weights; it cancels on normalization) */
    vmulpd     LCS61(%rip), %ymm13, %ymm8   /* w1 = 0.1 c1 / 6 */
    vmulpd     LCTEN(%rip), %ymm14, %ymm9   /* w2 = 0.6 c2 / 6 */
    vmulpd     LCTWN(%rip), %ymm15, %ymm10  /* w3 = 0.3 c3 / 6 */
    vaddpd     %ymm9, %ymm8, %ymm12
    vaddpd     %ymm10, %ymm12, %ymm12       /* denR */

    vmulpd     LC2(%rip), %ymm0, %ymm5
    vmulpd     LC7(%rip), %ymm1, %ymm6
    vsubpd     %ymm6, %ymm5, %ymm5
    vmulpd     LC11(%rip), %ymm2, %ymm6
    vaddpd     %ymm6, %ymm5, %ymm5          /* R1 = 2s0 -7s1 +11s2 */
    vmulpd     %ymm8, %ymm5, %ymm7

    vmulpd     LC5(%rip), %ymm2, %ymm6
    vmulpd     LC2(%rip), %ymm3, %ymm11
    vaddpd     %ymm11, %ymm6, %ymm6
    vsubpd     %ymm1, %ymm6, %ymm6          /* R2 = -s1 +5s2 +2s3 */
    vmulpd     %ymm9, %ymm6, %ymm11
    vaddpd     %ymm11, %ymm7, %ymm7

    vmulpd     LC2(%rip), %ymm2, %ymm6
    vmulpd     LC5(%rip), %ymm3, %ymm11
    vaddpd     %ymm11, %ymm6, %ymm6
    vsubpd     %ymm4, %ymm6, %ymm6          /* R3 = 2s2 +5s3 -s4 */
    vmulpd     %ymm10, %ymm6, %ymm11
    vaddpd     %ymm11, %ymm7, %ymm7         /* numR */

    vdivpd     %ymm12, %ymm7, %ymm5         /* qR (unmixed) */

    /* left face: weights 0.3c1, 0.6c2, 0.1c3 */
    vmulpd     LCTWN(%rip), %ymm13, %ymm8   /* v1 = 0.3 c1 / 6 */
    vmulpd     LCTEN(%rip), %ymm14, %ymm9   /* v2 = 0.6 c2 / 6 */
    vmulpd     LCS61(%rip), %ymm15, %ymm10  /* v3 = 0.1 c3 / 6 */
    vaddpd     %ymm9, %ymm8, %ymm12
    vaddpd     %ymm10, %ymm12, %ymm12       /* denL */

    vmulpd     LC5(%rip), %ymm1, %ymm6
    vmulpd     LC2(%rip), %ymm2, %ymm11
    vaddpd     %ymm11, %ymm6, %ymm6
    vsubpd     %ymm0, %ymm6, %ymm6          /* L1 = -s0 +5s1 +2s2 */
    vmulpd     %ymm8, %ymm6, %ymm7

    vmulpd     LC2(%rip), %ymm1, %ymm11
    vmulpd     LC5(%rip), %ymm2, %ymm6
    vaddpd     %ymm6, %ymm11, %ymm11
    vsubpd     %ymm3, %ymm11, %ymm11        /* L2 = 2s1 +5s2 -s3 */
    vmulpd     %ymm9, %ymm11, %ymm6
    vaddpd     %ymm6, %ymm7, %ymm7

    vmulpd     LC11(%rip), %ymm2, %ymm11
    vmulpd     LC7(%rip), %ymm3, %ymm6
    vsubpd     %ymm6, %ymm11, %ymm11
    vmulpd     LC2(%rip), %ymm4, %ymm6
    vaddpd     %ymm6, %ymm11, %ymm11        /* L3 = 11s2 -7s3 +2s4 */
    vmulpd     %ymm10, %ymm11, %ymm6
    vaddpd     %ymm6, %ymm7, %ymm7          /* numL */

    vdivpd     %ymm12, %ymm7, %ymm6         /* qL (unmixed) */

    /* flatten: face = f*face + (1-f)*s2, done as s2 + f*(face-s2);
       then if (R-s2)*(s2-L) <= 0, replace both faces by s2        */
    vbroadcastsd (%rdx), %ymm11              /* f = flat[i] */
    vsubpd     %ymm2, %ymm5, %ymm5           /* dR = qR - s2 */
    vsubpd     %ymm6, %ymm2, %ymm7           /* dL = s2 - qL */
    vmulpd     %ymm11, %ymm5, %ymm5          /* f*dR */
    vmulpd     %ymm11, %ymm7, %ymm7          /* f*dL */
    vmulpd     %ymm7, %ymm5, %ymm8           /* t = (f dR)*(f dL) */
    vaddpd     %ymm2, %ymm5, %ymm5           /* qR mixed */
    vsubpd     %ymm7, %ymm2, %ymm6           /* qL mixed */
    vpxor      %ymm9, %ymm9, %ymm9
    vcmppd     $2, %ymm9, %ymm8, %ymm10      /* mask = t <= 0 (LE_OQ) */
    vblendvpd  %ymm10, %ymm2, %ymm5, %ymm8   /* qp value */
    vblendvpd  %ymm10, %ymm2, %ymm6, %ymm7   /* qm value */

.if \off
    vmovapd    LCM3(%rip), %ymm0
    vmaskmovpd %ymm7, %ymm0, 0(%rsi)
    vmaskmovpd %ymm8, %ymm0, 0(%rdi)
.else
    vmovupd    %ymm7, 0(%rsi)
    vmovupd    %ymm8, 0(%rdi)
.endif
    .endm

spark_weno:
    /* n=%rdi  q=%rsi  flat=%rdx  smalldens=%xmm0  smallpres=%xmm1
       qm=%rcx  qp=%r8 */
    pushq      %rbx
    subq       $16, %rsp
    vmovsd     %xmm0, 0(%rsp)               /* smalldens */
    vmovsd     %xmm1, 8(%rsp)               /* smallpres */
    movq       %rsi, %rbx                   /* &q[7i]        */
    movq       %rcx, %r10                   /* &qm[7i]       */
    movq       %r8,  %r11                   /* &qp[7i]       */
    movq       %rdi, %rcx                   /* cell counter  */

.Lloop:
    RECON 0                                 /* variables 0..3 */
    RECON 32                                /* variables 4..6 */

    /* density floor (offset 0) and pressure floor (offset 32) on both faces */
    movsd      0(%r10), %xmm0
    maxsd      0(%rsp), %xmm0
    movsd      %xmm0, 0(%r10)
    movsd      0(%r11), %xmm0
    maxsd      0(%rsp), %xmm0
    movsd      %xmm0, 0(%r11)
    movsd      32(%r10), %xmm0
    maxsd      8(%rsp), %xmm0
    movsd      %xmm0, 32(%r10)
    movsd      32(%r11), %xmm0
    maxsd      8(%rsp), %xmm0
    movsd      %xmm0, 32(%r11)

    addq       $56, %rbx
    addq       $56, %r10
    addq       $56, %r11
    addq       $8, %rdx
    decq       %rcx
    jne        .Lloop

    vzeroupper
    addq       $16, %rsp
    popq       %rbx
    ret

    .size spark_weno, .-spark_weno

    .section .note.GNU-stack, "", @progbits
