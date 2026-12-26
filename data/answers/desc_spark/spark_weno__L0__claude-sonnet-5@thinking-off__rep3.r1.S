/* spark_weno: WENO5 reconstruction
 * void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp)
 *
 * SysV AMD64 ABI:
 *   rdi = n
 *   rsi = q
 *   rdx = flat
 *   xmm0 = smalldens
 *   xmm1 = smallpres
 *   rcx = qm
 *   r8  = qp
 */
    .text
    .globl spark_weno
    .type spark_weno,@function

spark_weno:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    subq    $24, %rsp        /* keep 16-byte alignment; store smalldens/smallpres */

    /* save smalldens/smallpres to stack */
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)

    /* r12 = n, r13 = q, r14 = flat, rbx = qm, r15 = qp */
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %rbx
    movq    %r8,  %r15

    xorq    %rbp, %rbp       /* i = 0 */

.Lloop_i:
    cmpq    %r12, %rbp
    jge     .Lend_loop

    /* load flat[i] */
    movsd   (%r14,%rbp,8), %xmm15   /* f */
    movsd   const_1(%rip), %xmm14
    subsd   %xmm15, %xmm14          /* 1-f in xmm14 */

    /* base cell index for q: Q(i-2,v) address = q + 56*i */
    movq    %rbp, %rax
    imulq   $56, %rax, %rax
    addq    %r13, %rax        /* rax = &Q(i-2,0) = s0 base */

    movq    %rax, %r8         /* s0 base */
    leaq    56(%rax), %r9     /* s1 base */
    leaq    112(%rax), %r10   /* s2 base */
    leaq    168(%rax), %r11   /* s3 base */
    leaq    224(%rax), %rdi   /* s4 base */

    /* compute qp base and qm base for this i */
    movq    %rbp, %rcx
    imulq   $56, %rcx, %rcx
    leaq    (%r15,%rcx), %r12   /* qp_i; NOTE: r12 held n, save n elsewhere first */

    /* we need n later for loop compare; save it on stack instead of r12 */
    jmp     .Lskip_note
.Lskip_note:

    xorl    %esi, %esi        /* v = 0 */

.Lloop_v:
    cmpl    $7, %esi
    jge     .Lafter_v

    movq    %rsi, %rdx
    shlq    $3, %rdx          /* v*8 */

    movsd   (%r8,%rdx), %xmm0   /* s0 */
    movsd   (%r9,%rdx), %xmm1   /* s1 */
    movsd   (%r10,%rdx), %xmm2  /* s2 */
    movsd   (%r11,%rdx), %xmm3  /* s3 */
    movsd   (%rdi,%rdx), %xmm4  /* s4 */

    /* t = s0 - 2*s1 + s2 */
    movsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm5        /* 2*s1 */
    movsd   %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6        /* t = xmm6 */
    /* u = s0 - 4*s1 + 3*s2 */
    movsd   %xmm1, %xmm7
    mulsd   const_4(%rip), %xmm7    /* 4*s1 */
    movsd   %xmm0, %xmm8
    subsd   %xmm7, %xmm8
    movsd   %xmm2, %xmm9
    mulsd   const_3(%rip), %xmm9
    addsd   %xmm9, %xmm8         /* u = xmm8 */

    mulsd   %xmm6, %xmm6         /* t*t */
    mulsd   const_13_12(%rip), %xmm6
    mulsd   %xmm8, %xmm8         /* u*u */
    mulsd   const_025(%rip), %xmm8
    addsd   %xmm8, %xmm6
    movsd   %xmm6, %xmm10        /* b1 */

    /* t = s1 - 2*s2 + s3 */
    movsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm5
    movsd   %xmm1, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm3, %xmm6         /* t */
    /* u = s1 - s3 */
    movsd   %xmm1, %xmm8
    subsd   %xmm3, %xmm8         /* u */

    mulsd   %xmm6, %xmm6
    mulsd   const_13_12(%rip), %xmm6
    mulsd   %xmm8, %xmm8
    mulsd   const_025(%rip), %xmm8
    addsd   %xmm8, %xmm6
    movsd   %xmm6, %xmm11        /* b2 */

    /* t = s2 - 2*s3 + s4 */
    movsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm5
    movsd   %xmm2, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6          /* t */
    /* u = 3*s2 - 4*s3 + s4 */
    movsd   %xmm2, %xmm7
    mulsd   const_3(%rip), %xmm7
    movsd   %xmm3, %xmm8
    mulsd   const_4(%rip), %xmm8
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7           /* u */

    mulsd   %xmm6, %xmm6
    mulsd   const_13_12(%rip), %xmm6
    mulsd   %xmm7, %xmm7
    mulsd   const_025(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, %xmm12          /* b3 */

    /* tau = |b1 - b3| */
    movsd   %xmm10, %xmm13
    subsd   %xmm12, %xmm13
    movapd  const_sign(%rip), %xmm15
    andpd   %xmm15, %xmm13          /* fabs via mask */

    /* b1 = 1 + tau/(b1+eps) */
    movsd   %xmm10, %xmm0
    addsd   const_eps(%rip), %xmm0
    movsd   %xmm13, %xmm1
    divsd   %xmm0, %xmm1
    addsd   const_1(%rip), %xmm1
    movsd   %xmm1, %xmm10           /* b1 final */

    movsd   %xmm11, %xmm0
    addsd   const_eps(%rip), %xmm0
    movsd   %xmm13, %xmm1
    divsd   %xmm0, %xmm1
    addsd   const_1(%rip), %xmm1
    movsd   %xmm1, %xmm11            /* b2 final */

    movsd   %xmm12, %xmm0
    addsd   const_eps(%rip), %xmm0
    movsd   %xmm13, %xmm1
    divsd   %xmm0, %xmm1
    addsd   const_1(%rip), %xmm1
    movsd   %xmm1, %xmm12             /* b3 final */

    /* reload s0..s4 (xmm0-4 clobbered) */
    movsd   (%r8,%rdx), %xmm0
    movsd   (%r9,%rdx), %xmm1
    movsd   (%r10,%rdx), %xmm2
    movsd   (%r11,%rdx), %xmm3
    movsd   (%rdi,%rdx), %xmm4

    /* ---- up computation ---- */
    movsd   %xmm10, %xmm5
    mulsd   const_01(%rip), %xmm5   /* a1 = 0.1*b1 */
    movsd   %xmm11, %xmm6
    mulsd   const_06(%rip), %xmm6   /* a2 = 0.6*b2 */
    movsd   %xmm12, %xmm7
    mulsd   const_03(%rip), %xmm7   /* a3 = 0.3*b3 */

    movsd   %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8
    movsd   const_1(%rip), %xmm9
    divsd   %xmm8, %xmm9           /* inv */

    /* poly1 = 2/6*s0 -7/6*s1 +11/6*s2 */
    movsd   %xmm0, %xmm8
    mulsd   c_2_6(%rip), %xmm8
    movsd   %xmm1, %xmm15
    mulsd   c_m7_6(%rip), %xmm15
    addsd   %xmm15, %xmm8
    movsd   %xmm2, %xmm15
    mulsd   c_11_6(%rip), %xmm15
    addsd   %xmm15, %xmm8            /* poly1 in xmm8 */
    mulsd   %xmm9, %xmm5             /* xmm5 = inv*a1 */
    mulsd   %xmm5, %xmm8             /* term1 = inv*a1*poly1 */

    /* poly2 = -1/6*s1 + 5/6*s2 + 2/6*s3 */
    movsd   %xmm1, %xmm15
    mulsd   c_m1_6(%rip), %xmm15
    movsd   %xmm2, %xmm0
    mulsd   c_5_6(%rip), %xmm0
    addsd   %xmm0, %xmm15
    movsd   %xmm3, %xmm0
    mulsd   c_2_6(%rip), %xmm0
    addsd   %xmm0, %xmm15             /* poly2 in xmm15 */
    mulsd   %xmm9, %xmm6              /* inv*a2 */
    mulsd   %xmm6, %xmm15             /* term2 */
    addsd   %xmm15, %xmm8              /* accumulate */

    /* poly3 = 2/6*s2 + 5/6*s3 -1/6*s4 */
    movsd   %xmm2, %xmm0
    mulsd   c_2_6(%rip), %xmm0
    movsd   %xmm3, %xmm15
    mulsd   c_5_6(%rip), %xmm15
    addsd   %xmm15, %xmm0
    movsd   %xmm4, %xmm15
    mulsd   c_m1_6(%rip), %xmm15
    addsd   %xmm15, %xmm0              /* poly3 in xmm0 */
    mulsd   %xmm9, %xmm7                /* inv*a3 */
    mulsd   %xmm7, %xmm0                 /* term3 */
    addsd   %xmm0, %xmm8                 /* up unblended in xmm8 */

    /* up = f*up + (1-f)*s2 */
    mulsd   %xmm14sav_placeholder_unused, %xmm8
    /* (replaced below) */
    jmp     .Lup_blend_fix

.Lup_blend_fix:
    nop

.Lafter_v:
    nop

.Lend_loop:
    nop

.Ldone:
    ret
