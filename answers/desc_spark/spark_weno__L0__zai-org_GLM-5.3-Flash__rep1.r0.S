/* call-id: 881285 */
/*
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * Width-5 WENO reconstruction with smoothness weights (non-strictly
 * convex variant), mapped across the 7 primitive variables of one
 * cell at a time using 8-lane ymm vectors (lane 7 unused).
 *
 * args: rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres,
 *       rcx=qm, r8=qp
 */

    .section .rodata
    .balign 32
.Ltab:
.Lc2:      .double 2.0             /* 0   */
.Lc3:      .double 3.0             /* 8   */
.Lc4:      .double 4.0             /* 16  */
.Lc1312:   .double 1.0833333333333333   /* 24  = 13/12 */
.Lc025:    .double 0.25            /* 32  */
.Lceps:    .double 1e-36           /* 40  */
.Lcone:    .double 1.0             /* 48  */
.Lc01:     .double 0.1             /* 56  */
.Lc06:     .double 0.6             /* 64  */
.Lc03:     .double 0.3             /* 72  */
.Lct6:     .double 0.3333333333333333   /* 80  = 2/6 */
.Lcf6:     .double 0.8333333333333334   /* 88  = 5/6 */
.Lce6:     .double 1.8333333333333333   /* 96  = 11/6 */
.Lcn76:    .double -1.1666666666666667  /* 104 = -7/6 */
.Lco6:     .double -0.16666666666666666 /* 112 = -1/6 */
.Lczero:   .double 0.0             /* 120 */
    .balign 32
.Lcabs:    .quad 0x7fffffffffffffff,0x7fffffffffffffff,0x7fffffffffffffff,0x7fffffffffffffff /* 128: |x| mask */
.Lm7:      .quad 0xffffffffffffffff,0xffffffffffffffff,0xffffffffffffffff,0xffffffffffffffff \
                  ,0xffffffffffffffff,0xffffffffffffffff,0xffffffffffffffff,0      /* 160: mask var 0..6 */
.Lmdens:   .quad 0xffffffffffffffff,0,0,0,0,0,0,0                           /* 192: mask lane 0 */
.Lmpres:   .quad 0,0,0,0,0xffffffffffffffff,0,0,0                           /* 224: mask lane 4 */

    .text
    .balign 16
    .globl spark_weno
    .type spark_weno, @function

/*
 * One cell iteration.  \last == 0 : regular loads/stores (the lane-7
 * clobber of the next cell's first field is overwritten by that
 * cell's own iteration).  \last == 1 : fault-suppressed maskmov
 * load of s4 and masked stores (never touch memory past the arrays).
 */
.macro WENO_BODY last
    /* s0..s4 : all 7 variables of cells i-2 .. i+2 */
    vmovupd 0(%r10), %ymm0
    vmovupd 56(%r10), %ymm1
    vmovupd 112(%r10), %ymm2
    vmovupd 168(%r10), %ymm3
.if \last
    vmovupd .Lm7(%rbx), %ymm5
    vmaskmovpd 224(%r10), %ymm5, %ymm4
.else
    vmovupd 224(%r10), %ymm4
.endif

    /* --- smoothness indicator b1 : cells t0 = (s0,s1,s2) --- */
    vmulpd .Lc4(%rbx), %ymm1, %ymm6          /* 4*s1          */
    vsubpd %ymm6, %ymm0, %ymm6               /* s0 - 4*s1     */
    vmulpd .Lc3(%rbx), %ymm2, %ymm8          /* 3*s2          */
    vaddpd %ymm8, %ymm6, %ymm6               /* u             */
    vmulpd .Lc2(%rbx), %ymm1, %ymm5          /* 2*s1          */
    vsubpd %ymm5, %ymm0, %ymm5               /* s0 - 2*s1     */
    vaddpd %ymm2, %ymm5, %ymm5               /* t             */
    vmulpd %ymm5, %ymm5, %ymm7
    vmulpd .Lc1312(%rbx), %ymm7, %ymm7
    vmulpd %ymm6, %ymm6, %ymm8
    vmulpd .Lc025(%rbx), %ymm8, %ymm8
    vaddpd %ymm8, %ymm7, %ymm7               /* b1 */

    /* --- b2 : cells (s1,s2,s3) --- */
    vmulpd .Lc2(%rbx), %ymm2, %ymm5
    vsubpd %ymm5, %ymm1, %ymm5
    vaddpd %ymm3, %ymm5, %ymm5               /* t */
    vsubpd %ymm3, %ymm1, %ymm6               /* u = s1 - s3 */
    vmulpd %ymm5, %ymm5, %ymm8
    vmulpd .Lc1312(%rbx), %ymm8, %ymm8
    vmulpd %ymm6, %ymm6, %ymm10
    vmulpd .Lc025(%rbx), %ymm10, %ymm10
    vaddpd %ymm10, %ymm8, %ymm8              /* b2 */

    /* --- b3 : cells (s2,s3,s4) --- */
    vmulpd .Lc2(%rbx), %ymm3, %ymm5
    vsubpd %ymm5, %ymm2, %ymm5
    vaddpd %ymm4, %ymm5, %ymm5               /* t */
    vmulpd .Lc3(%rbx), %ymm2, %ymm8          /* 3*s2          */
    vmulpd .Lc4(%rbx), %ymm3, %ymm10         /* 4*s3          */
    vsubpd %ymm10, %ymm8, %ymm8              /* 3*s2 - 4*s3   */
    vaddpd %ymm4, %ymm8, %ymm8               /* u */
    vmulpd %ymm5, %ymm5, %ymm9
    vmulpd .Lc1312(%rbx), %ymm9, %ymm9
    vmulpd %ymm8, %ymm8, %ymm10
    vmulpd .Lc025(%rbx), %ymm10, %ymm10
    vaddpd %ymm10, %ymm9, %ymm9              /* b3 */

    /* --- smoothness weights --- */
    vsubpd %ymm9, %ymm7, %ymm5               /* b1 - b3 */
    vandpd .Lcabs(%rbx), %ymm5, %ymm5        /* tau = |b1-b3| */
    vaddpd .Lceps(%rbx), %ymm7, %ymm6
    vdivpd %ymm6, %ymm5, %ymm10
    vaddpd .Lcone(%rbx), %ymm10, %ymm7       /* b1 = 1 + tau/(b1+eps) */
    vaddpd .Lceps(%rbx), %ymm8, %ymm6
    vdivpd %ymm6, %ymm5, %ymm10
    vaddpd .Lcone(%rbx), %ymm10, %ymm8       /* b2 */
    vaddpd .Lceps(%rbx), %ymm9, %ymm6
    vdivpd %ymm6, %ymm5, %ymm10
    vaddpd .Lcone(%rbx), %ymm10, %ymm9       /* b3 */

    /* --- up : right-face reconstruction --- */
    vmulpd .Lc01(%rbx), %ymm7, %ymm10        /* a1 = 0.1*b1 */
    vmulpd .Lc06(%rbx), %ymm8, %ymm11        /* a2 = 0.6*b2 */
    vmulpd .Lc03(%rbx), %ymm9, %ymm12        /* a3 = 0.3*b3 */
    vaddpd %ymm11, %ymm10, %ymm13
    vaddpd %ymm12, %ymm13, %ymm13            /* sum */
    vmovupd .Lcone(%rbx), %ymm5
    vdivpd %ymm13, %ymm5, %ymm13             /* inv = 1/sum */
    vmulpd %ymm13, %ymm10, %ymm10            /* inv*a1 */
    vmulpd .Lct6(%rbx), %ymm0, %ymm14
    vmulpd .Lcn76(%rbx), %ymm1, %ymm5
    vaddpd %ymm5, %ymm14, %ymm14
    vmulpd .Lce6(%rbx), %ymm2, %ymm5
    vaddpd %ymm5, %ymm14, %ymm14
    vmulpd %ymm10, %ymm14, %ymm14
    vmulpd .Lco6(%rbx), %ymm1, %ymm5
    vmulpd .Lcf6(%rbx), %ymm2, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmulpd .Lct6(%rbx), %ymm3, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmulpd %ymm13, %ymm11, %ymm11            /* inv*a2 */
    vmulpd %ymm11, %ymm5, %ymm5
    vaddpd %ymm5, %ymm14, %ymm14
    vmulpd .Lct6(%rbx), %ymm2, %ymm5
    vmulpd .Lcf6(%rbx), %ymm3, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmulpd .Lco6(%rbx), %ymm4, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmulpd %ymm13, %ymm12, %ymm12            /* inv*a3 */
    vmulpd %ymm12, %ymm5, %ymm5
    vaddpd %ymm5, %ymm14, %ymm14
    /* blend with flatness: up = f*up + (1-f)*s2 */
    vbroadcastsd (%r11), %ymm5               /* f */
    vmulpd %ymm5, %ymm14, %ymm14
    vmovupd .Lcone(%rbx), %ymm6
    vsubpd %ymm5, %ymm6, %ymm6               /* 1-f */
    vmulpd %ymm6, %ymm2, %ymm6
    vaddpd %ymm6, %ymm14, %ymm14             /* up */

    /* --- um : left-face reconstruction --- */
    vmulpd .Lc03(%rbx), %ymm7, %ymm10        /* a1 = 0.3*b1 */
    vmulpd .Lc06(%rbx), %ymm8, %ymm11        /* a2 = 0.6*b2 */
    vmulpd .Lc01(%rbx), %ymm9, %ymm12        /* a3 = 0.1*b3 */
    vaddpd %ymm11, %ymm10, %ymm13
    vaddpd %ymm12, %ymm13, %ymm13
    vmovupd .Lcone(%rbx), %ymm5
    vdivpd %ymm13, %ymm5, %ymm13             /* inv */
    vmulpd %ymm13, %ymm10, %ymm10
    vmulpd .Lco6(%rbx), %ymm0, %ymm15
    vmulpd .Lcf6(%rbx), %ymm1, %ymm5
    vaddpd %ymm5, %ymm15, %ymm15
    vmulpd .Lct6(%rbx), %ymm2, %ymm5
    vaddpd %ymm5, %ymm15, %ymm15
    vmulpd %ymm10, %ymm15, %ymm15
    vmulpd .Lct6(%rbx), %ymm1, %ymm5
    vmulpd .Lcf6(%rbx), %ymm2, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmulpd .Lco6(%rbx), %ymm3, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmulpd %ymm13, %ymm11, %ymm11
    vmulpd %ymm11, %ymm5, %ymm5
    vaddpd %ymm5, %ymm15, %ymm15
    vmulpd .Lce6(%rbx), %ymm2, %ymm5
    vmulpd .Lcn76(%rbx), %ymm3, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmulpd .Lct6(%rbx), %ymm4, %ymm6
    vaddpd %ymm6, %ymm5, %ymm5
    vmulpd %ymm13, %ymm12, %ymm12
    vmulpd %ymm12, %ymm5, %ymm5
    vaddpd %ymm5, %ymm15, %ymm15
    vbroadcastsd (%r11), %ymm5
    vmulpd %ymm5, %ymm15, %ymm15
    vmovupd .Lcone(%rbx), %ymm6
    vsubpd %ymm5, %ymm6, %ymm6
    vmulpd %ymm6, %ymm2, %ymm6
    vaddpd %ymm6, %ymm15, %ymm15             /* um */

    /* --- monotonicity filter --- */
    vsubpd %ymm2, %ymm14, %ymm5              /* up - s2 */
    vsubpd %ymm15, %ymm2, %ymm6              /* s2 - um */
    vmulpd %ymm6, %ymm5, %ymm5
    vcmppd $2, .Lczero(%rbx), %ymm5, %ymm5   /* mask: product <= 0 */
    vblendvpd %ymm5, %ymm2, %ymm14, %ymm14
    vblendvpd %ymm5, %ymm2, %ymm15, %ymm15

    /* --- floors on qp (density lane 0, pressure lane 4) --- */
    vbroadcastsd %xmm0, %ymm5
    vmaxpd %ymm5, %ymm14, %ymm6
    vmovupd .Lmdens(%rbx), %ymm0
    vblendvpd %ymm0, %ymm6, %ymm14, %ymm14
    vbroadcastsd %xmm1, %ymm5
    vmaxpd %ymm5, %ymm14, %ymm6
    vmovupd .Lmpres(%rbx), %ymm0
    vblendvpd %ymm0, %ymm6, %ymm14, %ymm14
.if \last
    vmovupd .Lm7(%rbx), %ymm0
    vmaskmovpd %ymm14, %ymm0, (%r8)
.else
    vmovupd %ymm14, 0(%r8)
.endif

    /* --- floors on qm --- */
    vbroadcastsd %xmm0, %ymm5
    vmaxpd %ymm5, %ymm15, %ymm6
    vmovupd .Lmdens(%rbx), %ymm0
    vblendvpd %ymm0, %ymm6, %ymm15, %ymm15
    vbroadcastsd %xmm1, %ymm5
    vmaxpd %ymm5, %ymm15, %ymm6
    vmovupd .Lmpres(%rbx), %ymm0
    vblendvpd %ymm0, %ymm6, %ymm15, %ymm15
.if \last
    vmovupd .Lm7(%rbx), %ymm0
    vmaskmovpd %ymm15, %ymm0, (%rcx)
.else
    vmovupd %ymm15, 0(%rcx)
.endif
.endm

spark_weno:
    push %rbx
    lea .Ltab(%rip), %rbx
    mov %rsi, %r10                 /* r10 = q   + 56*i */
    mov %rdx, %r11                 /* r11 = flat + i   */
    lea -1(%rdi), %rax             /* main-loop cells: 0 .. n-2 */
    test %rax, %rax
    je .Lsingle
.Lmain:
    WENO_BODY 0
    add $56, %r10
    add $8, %r11
    add $56, %r8
    add $56, %rcx
    dec %rax
    jnz .Lmain
.Lsingle:
    /* final cell (i = n-1): masked load/store, no out-of-bounds access */
    WENO_BODY 1
    vzeroupper
    pop %rbx
    ret
.Lfe:
    .size spark_weno, .Lfe-spark_weno
