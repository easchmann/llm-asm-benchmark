/*
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * SysV AMD64 args: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres,
 *                  rcx=qm, r8=qp
 *
 * Scalar SSE2 implementation mirroring the reference C operation order.
 * Uses only caller-saved GPRs and XMM registers; no calls are made.
 */

        .text

/* Stack frame layout (byte offsets from %rsp) */
        .set K1312, 0          /* 13.0/12.0 */
        .set K025,  8          /* 0.25 */
        .set K1,    16         /* 1.0 */
        .set KEPS,  24         /* 1e-36 */
        .set K01,   32         /* 0.1 */
        .set K06,   40         /* 0.6 */
        .set K03,   48         /* 0.3 */
        .set K26,   56         /* 2.0/6.0 */
        .set KM76,  64         /* -7.0/6.0 */
        .set K116,  72         /* 11.0/6.0 */
        .set KM16,  80         /* -1.0/6.0 */
        .set K56,   88         /* 5.0/6.0 */
        .set K2,    104        /* 2.0 */
        .set K3,    112        /* 3.0 */
        .set K4,    120        /* 4.0 */
        .set KABS,  128        /* 0x7fffffffffffffff (abs mask) */
        .set SD,    136        /* saved smalldens */
        .set SPV,   144        /* saved smallpres */
        .set UP,    152        /* saved raw up value */
        .set FRAME, 184        /* keeps %rsp 16-byte aligned */

/* Compute num/den in double precision (correctly rounded) into off(%rsp). */
        .macro MKC off, num, den
        movq    $\num, %rax
        cvtsi2sdq %rax, %xmm8
        movq    $\den, %rax
        cvtsi2sdq %rax, %xmm9
        divsd   %xmm9, %xmm8
        movsd   %xmm8, \off(%rsp)
        .endm

        .globl  spark_weno
        .type   spark_weno, @function
spark_weno:
        test    %rdi, %rdi
        jle     .Ldone

        sub     $FRAME, %rsp

        movsd   %xmm0, SD(%rsp)
        movsd   %xmm1, SPV(%rsp)

        MKC     K1312, 13, 12
        MKC     K025,  1, 4
        MKC     K1,    1, 1
        MKC     K01,   1, 10
        MKC     K06,   6, 10
        MKC     K03,   3, 10
        MKC     K26,   2, 6
        MKC     KM76,  -7, 6
        MKC     K116,  11, 6
        MKC     KM16,  -1, 6
        MKC     K56,   5, 6
        MKC     K2,    2, 1
        MKC     K3,    3, 1
        MKC     K4,    4, 1

        movsd   .Leps(%rip), %xmm8
        movsd   %xmm8, KEPS(%rsp)

        movabs  $0x7fffffffffffffff, %rax
        mov     %rax, KABS(%rsp)

        /* r9  = q + 56*i   (cell i, first stencil cell s0)
         * r10 = qp + 56*i
         * r11 = qm + 56*i
         * rdx = flat + 8*i
         * rdi = remaining count
         */
        mov     %rsi, %r9
        mov     %r8, %r10
        mov     %rcx, %r11

.Louter:
        movsd   (%rdx), %xmm5          /* f = flat[i] */
        xor     %eax, %eax             /* rax = 8*v */

.Linner:
        /* stencil: s0..s4 at offsets 0,56,112,168,224 (+8v) */
        movsd   0(%r9,%rax), %xmm0     /* s0 */
        movsd   56(%r9,%rax), %xmm1    /* s1 */
        movsd   112(%r9,%rax), %xmm2   /* s2 */
        movsd   168(%r9,%rax), %xmm3   /* s3 */
        movsd   224(%r9,%rax), %xmm4   /* s4 */

        /* ---- smoothness indicators: b1 -> xmm13, b2 -> xmm14, b3 -> xmm15 ---- */
        /* b1: t = s0 - 2s1 + s2 ; u = s0 - 4s1 + 3s2 */
        movapd  %xmm0, %xmm6
        movapd  %xmm1, %xmm7
        mulsd   K2(%rsp), %xmm7
        subsd   %xmm7, %xmm6
        addsd   %xmm2, %xmm6           /* t */
        movapd  %xmm6, %xmm13
        mulsd   %xmm6, %xmm13
        mulsd   K1312(%rsp), %xmm13
        movapd  %xmm0, %xmm8
        movapd  %xmm1, %xmm9
        mulsd   K4(%rsp), %xmm9
        subsd   %xmm9, %xmm8
        movapd  %xmm2, %xmm9
        mulsd   K3(%rsp), %xmm9
        addsd   %xmm9, %xmm8           /* u */
        mulsd   %xmm8, %xmm8
        mulsd   K025(%rsp), %xmm8
        addsd   %xmm8, %xmm13          /* b1 */

        /* b2: t = s1 - 2s2 + s3 ; u = s1 - s3 */
        movapd  %xmm1, %xmm6
        movapd  %xmm2, %xmm7
        mulsd   K2(%rsp), %xmm7
        subsd   %xmm7, %xmm6
        addsd   %xmm3, %xmm6           /* t */
        movapd  %xmm6, %xmm14
        mulsd   %xmm6, %xmm14
        mulsd   K1312(%rsp), %xmm14
        movapd  %xmm1, %xmm8
        subsd   %xmm3, %xmm8           /* u */
        mulsd   %xmm8, %xmm8
        mulsd   K025(%rsp), %xmm8
        addsd   %xmm8, %xmm14          /* b2 */

        /* b3: t = s2 - 2s3 + s4 ; u = 3s2 - 4s3 + s4 */
        movapd  %xmm2, %xmm6
        movapd  %xmm3, %xmm7
        mulsd   K2(%rsp), %xmm7
        subsd   %xmm7, %xmm6
        addsd   %xmm4, %xmm6           /* t */
        movapd  %xmm6, %xmm15
        mulsd   %xmm6, %xmm15
        mulsd   K1312(%rsp), %xmm15
        movapd  %xmm2, %xmm8
        mulsd   K3(%rsp), %xmm8
        movapd  %xmm3, %xmm9
        mulsd   K4(%rsp), %xmm9
        subsd   %xmm9, %xmm8
        addsd   %xmm4, %xmm8           /* u */
        mulsd   %xmm8, %xmm8
        mulsd   K025(%rsp), %xmm8
        addsd   %xmm8, %xmm15          /* b3 */

        /* tau = |b1 - b3| */
        movapd  %xmm13, %xmm6
        subsd   %xmm15, %xmm6
        movsd   KABS(%rsp), %xmm7
        andpd   %xmm7, %xmm6

        /* w_k = 1 + tau / (b_k + 1e-36) */
        movapd  %xmm13, %xmm7
        addsd   KEPS(%rsp), %xmm7
        movapd  %xmm6, %xmm8
        divsd   %xmm7, %xmm8
        addsd   K1(%rsp), %xmm8
        movapd  %xmm8, %xmm13

        movapd  %xmm14, %xmm7
        addsd   KEPS(%rsp), %xmm7
        movapd  %xmm6, %xmm8
        divsd   %xmm7, %xmm8
        addsd   K1(%rsp), %xmm8
        movapd  %xmm8, %xmm14

        movapd  %xmm15, %xmm7
        addsd   KEPS(%rsp), %xmm7
        movapd  %xmm6, %xmm8
        divsd   %xmm7, %xmm8
        addsd   K1(%rsp), %xmm8
        movapd  %xmm8, %xmm15

        /* ---- upper (right-face) reconstruction ---- */
        /* a1 = 0.1*w1, a2 = 0.6*w2, a3 = 0.3*w3 */
        movapd  %xmm13, %xmm6
        mulsd   K01(%rsp), %xmm6
        movapd  %xmm14, %xmm7
        mulsd   K06(%rsp), %xmm7
        movapd  %xmm15, %xmm8
        mulsd   K03(%rsp), %xmm8
        movapd  %xmm6, %xmm9
        addsd   %xmm7, %xmm9
        addsd   %xmm8, %xmm9           /* sum */
        movsd   K1(%rsp), %xmm10
        divsd   %xmm9, %xmm10          /* inv */
        mulsd   %xmm10, %xmm6          /* inv*a1 */
        mulsd   %xmm10, %xmm7          /* inv*a2 */
        mulsd   %xmm10, %xmm8          /* inv*a3 */

        /* P0u = 2/6 s0 - 7/6 s1 + 11/6 s2 */
        movsd   K26(%rsp), %xmm9
        mulsd   %xmm0, %xmm9
        movsd   KM76(%rsp), %xmm11
        mulsd   %xmm1, %xmm11
        addsd   %xmm11, %xmm9
        movsd   K116(%rsp), %xmm11
        mulsd   %xmm2, %xmm11
        addsd   %xmm11, %xmm9
        mulsd   %xmm6, %xmm9           /* term0 */

        /* P1u = -1/6 s1 + 5/6 s2 + 2/6 s3 */
        movsd   KM16(%rsp), %xmm11
        mulsd   %xmm1, %xmm11
        movsd   K56(%rsp), %xmm12
        mulsd   %xmm2, %xmm12
        addsd   %xmm12, %xmm11
        movsd   K26(%rsp), %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm11
        mulsd   %xmm7, %xmm11
        addsd   %xmm11, %xmm9          /* term0 + term1 */

        /* P2u = 2/6 s2 + 5/6 s3 - 1/6 s4 */
        movsd   K26(%rsp), %xmm11
        mulsd   %xmm2, %xmm11
        movsd   K56(%rsp), %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm11
        movsd   KM16(%rsp), %xmm12
        mulsd   %xmm4, %xmm12
        addsd   %xmm12, %xmm11
        mulsd   %xmm8, %xmm11
        addsd   %xmm11, %xmm9          /* raw up */

        /* up = f*up + (1-f)*s2 */
        movsd   K1(%rsp), %xmm10
        subsd   %xmm5, %xmm10          /* 1-f */
        mulsd   %xmm2, %xmm10
        mulsd   %xmm5, %xmm9
        addsd   %xmm10, %xmm9
        movsd   %xmm9, UP(%rsp)

        /* ---- lower (left-face) reconstruction ---- */
        /* a1 = 0.3*w1, a2 = 0.6*w2, a3 = 0.1*w3 */
        movapd  %xmm13, %xmm6
        mulsd   K03(%rsp), %xmm6
        movapd  %xmm14, %xmm7
        mulsd   K06(%rsp), %xmm7
        movapd  %xmm15, %xmm8
        mulsd   K01(%rsp), %xmm8
        movapd  %xmm6, %xmm9
        addsd   %xmm7, %xmm9
        addsd   %xmm8, %xmm9           /* sum */
        movsd   K1(%rsp), %xmm10
        divsd   %xmm9, %xmm10          /* inv */
        mulsd   %xmm10, %xmm6
        mulsd   %xmm10, %xmm7
        mulsd   %xmm10, %xmm8

        /* P0m = -1/6 s0 + 5/6 s1 + 2/6 s2 */
        movsd   KM16(%rsp), %xmm9
        mulsd   %xmm0, %xmm9
        movsd   K56(%rsp), %xmm11
        mulsd   %xmm1, %xmm11
        addsd   %xmm11, %xmm9
        movsd   K26(%rsp), %xmm11
        mulsd   %xmm2, %xmm11
        addsd   %xmm11, %xmm9
        mulsd   %xmm6, %xmm9           /* term0 */

        /* P1m = 2/6 s1 + 5/6 s2 - 1/6 s3 */
        movsd   K26(%rsp), %xmm11
        mulsd   %xmm1, %xmm11
        movsd   K56(%rsp), %xmm12
        mulsd   %xmm2, %xmm12
        addsd   %xmm12, %xmm11
        movsd   KM16(%rsp), %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm11
        mulsd   %xmm7, %xmm11
        addsd   %xmm11, %xmm9

        /* P2m = 11/6 s2 - 7/6 s3 + 2/6 s4 */
        movsd   K116(%rsp), %xmm11
        mulsd   %xmm2, %xmm11
        movsd   KM76(%rsp), %xmm12
        mulsd   %xmm3, %xmm12
        addsd   %xmm12, %xmm11
        movsd   K26(%rsp), %xmm12
        mulsd   %xmm4, %xmm12
        addsd   %xmm12, %xmm11
        mulsd   %xmm8, %xmm11
        addsd   %xmm11, %xmm9          /* raw um */

        /* um = f*um + (1-f)*s2 */
        movsd   K1(%rsp), %xmm10
        subsd   %xmm5, %xmm10
        mulsd   %xmm2, %xmm10
        mulsd   %xmm5, %xmm9
        addsd   %xmm10, %xmm9          /* xmm9 = um */

        /* ---- monotonicity fix: if (up-s2)*(s2-um) <= 0 then up=um=s2 ---- */
        movsd   UP(%rsp), %xmm10       /* up */
        movapd  %xmm10, %xmm12
        subsd   %xmm2, %xmm12          /* up - s2 */
        movapd  %xmm2, %xmm11
        subsd   %xmm9, %xmm11          /* s2 - um */
        mulsd   %xmm11, %xmm12
        xorpd   %xmm11, %xmm11
        ucomisd %xmm11, %xmm12
        jp      .Lstore                /* NaN: comparison false, keep values */
        ja      .Lstore                /* product > 0: keep values */
        movapd  %xmm2, %xmm10
        movapd  %xmm2, %xmm9
.Lstore:
        movsd   %xmm10, (%r10,%rax)    /* qp[7i+v] */
        movsd   %xmm9,  (%r11,%rax)    /* qm[7i+v] */

        add     $8, %rax
        cmp     $56, %rax
        jb      .Linner

        /* ---- density/pressure floors (cell i, offsets DENS=0, PRES=32) ---- */
        movsd   SD(%rsp), %xmm7
        movsd   0(%r10), %xmm6
        ucomisd %xmm7, %xmm6
        jp      .Lc1
        jae     .Lc1
        movsd   %xmm7, 0(%r10)
.Lc1:
        movsd   SPV(%rsp), %xmm7
        movsd   32(%r10), %xmm6
        ucomisd %xmm7, %xmm6
        jp      .Lc2
        jae     .Lc2
        movsd   %xmm7, 32(%r10)
.Lc2:
        movsd   SD(%rsp), %xmm7
        movsd   0(%r11), %xmm6
        ucomisd %xmm7, %xmm6
        jp      .Lc3
        jae     .Lc3
        movsd   %xmm7, 0(%r11)
.Lc3:
        movsd   SPV(%rsp), %xmm7
        movsd   32(%r11), %xmm6
        ucomisd %xmm7, %xmm6
        jp      .Lc4
        jae     .Lc4
        movsd   %xmm7, 32(%r11)
.Lc4:
        /* advance to cell i+1 */
        add     $8, %rdx
        add     $56, %r9
        add     $56, %r10
        add     $56, %r11
        dec     %rdi
        jnz     .Louter

        add     $FRAME, %rsp
.Ldone:
        ret
        .size   spark_weno, .-spark_weno

        .section .rodata
        .p2align 3
.Leps:
        .double 1e-36

        .section .note.GNU-stack,"",@progbits
