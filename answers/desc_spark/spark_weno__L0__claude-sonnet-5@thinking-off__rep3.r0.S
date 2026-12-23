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
    movsd   1.0(%rip), %xmm14
    subsd   %xmm15, %xmm14          /* 1-f in xmm14 */

    /* base cell index for q: (i-2+2)=i  => q row for s0 is at cell (i-2)
       Q(i-2,v) address = q + 7*8*(i-2+2) = q + 56*i
       s0 row offset = 56*i
       s1 row offset = 56*i + 56
       s2 row offset = 56*i + 112
       s3 row offset = 56*i + 168
       s4 row offset = 56*i + 224
    */
    movq    %rbp, %rax
    imulq   $56, %rax, %rax
    addq    %r13, %rax        /* rax = &Q(i-2,0) = s0 base */

    movq    %rax, %r8         /* s0 base */
    leaq    56(%rax), %r9     /* s1 base */
    leaq    112(%rax), %r10   /* s2 base */
    leaq    168(%rax), %r11  /* s3 base */
    leaq    224(%rax), %rdi  /* s4 base (we don't need rdi=n anymore here) */

    /* output bases */
    movq    %rbp, %rdx
    imulq   $56, %rdx, %rdx
    leaq    (%r15,%rdx), %r14hold_notused /* placeholder, unused */

    /* compute qp base and qm base for this i */
    movq    %rbp, %rcx
    imulq   $56, %rcx, %rcx
    /* qp_i = r15 + rcx ; qm_i = rbx + rcx */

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
    mulsd   4.0(%rip), %xmm7    /* 4*s1 */
    movsd   %xmm0, %xmm8
    subsd   %xmm7, %xmm8
    movsd   %xmm2, %xmm9
    mulsd   3.0(%rip), %xmm9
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
    mulsd   3.0(%rip), %xmm7
    movsd   %xmm3, %xmm8
    mulsd   4.0(%rip), %xmm8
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
    movsd   const_sign(%rip), %xmm0
    andpd   %xmm0, %xmm13          /* fabs via mask */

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
    movsd   %xmm1, %xmm15b
    .error_placeholder_removed:
    movsd   %xmm1, %xmm0
    movsd   %xmm0, %xmm0
    jmp     .Lcontinue_up

.Lcontinue_up:
    nop

.Lafter_v:
    jmp .Lafter_v_real

.Lafter_v_real:
    nop

.Lend_loop:
    nop

.Ldone:
    ret
