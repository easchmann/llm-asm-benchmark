/* spark_weno: WENO5 reconstruction
 * void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp)
 */
    .section .rodata
    .align 16
const_1:        .double 1.0
const_3:        .double 3.0
const_4:        .double 4.0
const_13_12:    .double 1.0833333333333333
const_025:      .double 0.25
const_eps:      .double 1e-36
const_01:       .double 0.1
const_03:       .double 0.3
const_06:       .double 0.6
c_2_6:          .double 0.3333333333333333
c_m7_6:         .double -1.1666666666666667
c_11_6:         .double 1.8333333333333333
c_m1_6:         .double -0.16666666666666666
c_5_6:          .double 0.8333333333333334
const_sign:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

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
    subq    $80, %rsp
    /* stack layout:
       0  smalldens
       8  smallpres
       16 n
       24 f
       32 (1-f)
       40 qp_i ptr
       48 qm_i ptr
       56 s2 (saved)
       64 up (saved)
       72 unused
    */

    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movq    %rdi, 16(%rsp)

    movq    %rsi, %r13     /* q */
    movq    %rdx, %r14     /* flat */
    movq    %rcx, %rbx     /* qm */
    movq    %r8,  %r15     /* qp */

    xorq    %rbp, %rbp     /* i */

.Lloop_i:
    movq    16(%rsp), %rax
    cmpq    %rax, %rbp
    jge     .Lend_loop

    movsd   (%r14,%rbp,8), %xmm0
    movsd   %xmm0, 24(%rsp)
    movsd   const_1(%rip), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%rsp)

    movq    %rbp, %rax
    imulq   $56, %rax, %rax
    addq    %r13, %rax
    movq    %rax, %r8
    leaq    56(%rax), %r9
    leaq    112(%rax), %r10
    leaq    168(%rax), %r11
    leaq    224(%rax), %r12

    movq    %rbp, %rax
    imulq   $56, %rax, %rax
    leaq    (%r15,%rax), %rcx
    movq    %rcx, 40(%rsp)
    leaq    (%rbx,%rax), %rcx
    movq    %rcx, 48(%rsp)

    xorl    %esi, %esi

.Lloop_v:
    cmpl    $7, %esi
    jge     .Lafter_v

    movq    %rsi, %rdi
    shlq    $3, %rdi

    movsd   (%r8,%rdi), %xmm0
    movsd   (%r9,%rdi), %xmm1
    movsd   (%r10,%rdi), %xmm2
    movsd   (%r11,%rdi), %xmm3
    movsd   (%r12,%rdi), %xmm4

    /* b1 */
    movapd  %xmm1, %xmm5
    addsd   %xmm5, %xmm5
    movapd  %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6
    movapd  %xmm1, %xmm7
    mulsd   const_4(%rip), %xmm7
    movapd  %xmm0, %xmm8
    subsd   %xmm7, %xmm8
    movapd  %xmm2, %xmm9
    mulsd   const_3(%rip), %xmm9
    addsd   %xmm9, %xmm8
    mulsd   %xmm6, %xmm6
    mulsd   const_13_12(%rip), %xmm6
    mulsd   %xmm8, %xmm8
    mulsd   const_025(%rip), %xmm8
    addsd   %xmm8, %xmm6
    movapd  %xmm6, %xmm10

    /* b2 */
    movapd  %xmm2, %xmm5
    addsd   %xmm5, %xmm5
    movapd  %xmm1, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm3, %xmm6
    movapd  %xmm1, %xmm8
    subsd   %xmm3, %xmm8
    mulsd   %xmm6, %xmm6
    mulsd   const_13_12(%rip), %xmm6
    mulsd   %xmm8, %xmm8
    mulsd   const_025(%rip), %xmm8
    addsd   %xmm8, %xmm6
    movapd  %xmm6, %xmm11

    /* b3 */
    movapd  %xmm3, %xmm5
    addsd   %xmm5, %xmm5
    movapd  %xmm2, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm4, %xmm6
    movapd  %xmm2, %xmm7
    mulsd   const_3(%rip), %xmm7
    movapd  %xmm3, %xmm8
    mulsd   const_4(%rip), %xmm8
    subsd   %xmm8, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm6, %xmm6
    mulsd   const_13_12(%rip), %xmm6
    mulsd   %xmm7, %xmm7
    mulsd   const_025(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm6, %xmm12

    /* tau */
    movapd  %xmm10, %xmm13
    subsd   %xmm12, %xmm13
    movapd  const_sign(%rip), %xmm9
    andpd   %xmm9, %xmm13

    movapd  %xmm10, %xmm0
    addsd   const_eps(%rip), %xmm0
    movapd  %xmm13, %xmm1
    divsd   %xmm0, %xmm1
    addsd   const_1(%rip), %xmm1
    movapd  %xmm1, %xmm10

    movapd  %xmm11, %xmm0
    addsd   const_eps(%rip), %xmm0
    movapd  %xmm13, %xmm1
    divsd   %xmm0, %xmm1
    addsd   const_1(%rip), %xmm1
    movapd  %xmm1, %xmm11

    movapd  %xmm12, %xmm0
    addsd   const_eps(%rip), %xmm0
    movapd  %xmm13, %xmm1
    divsd   %xmm0, %xmm1
    addsd   const_1(%rip), %xmm1
    movapd  %xmm1, %xmm12

    movsd   (%r8,%rdi), %xmm0
    movsd   (%r9,%rdi), %xmm1
    movsd   (%r10,%rdi), %xmm2
    movsd   (%r11,%rdi), %xmm3
    movsd   (%r12,%rdi), %xmm4

    /* save s2 for later (um/up blend and limiter) */
    movsd   %xmm2, 56(%rsp)

    /* up */
    movapd  %xmm10, %xmm5
    mulsd   const_01(%rip), %xmm5
    movapd  %xmm11, %xmm6
    mulsd   const_06(%rip), %xmm6
    movapd  %xmm12, %xmm7
    mulsd   const_03(%rip), %xmm7

    movapd  %xmm5, %xmm9
    addsd   %xmm6, %xmm9
    addsd   %xmm7, %xmm9
    movsd   const_1(%rip), %xmm15
    divsd   %xmm9, %xmm15

    movapd  %xmm0, %xmm8
    mulsd   c_2_6(%rip), %xmm8
    movapd  %xmm1, %xmm14
    mulsd   c_m7_6(%rip), %xmm14
    addsd   %xmm14, %xmm8
    movapd  %xmm2, %xmm14
    mulsd   c_11_6(%rip), %xmm14
    addsd   %xmm14, %xmm8
    mulsd   %xmm15, %xmm5
    mulsd   %xmm5, %xmm8

    movapd  %xmm1, %xmm14
    mulsd   c_m1_6(%rip), %xmm14
    movapd  %xmm2, %xmm9
    mulsd   c_5_6(%rip), %xmm9
    addsd   %xmm9, %xmm14
    movapd  %xmm3, %xmm9
    mulsd   c_2_6(%rip), %xmm9
    addsd   %xmm9, %xmm14
    mulsd   %xmm15, %xmm6
    mulsd   %xmm6, %xmm14
    addsd   %xmm14, %xmm8

    movapd  %xmm2, %xmm9
    mulsd   c_2_6(%rip), %xmm9
    movapd  %xmm3, %xmm14
    mulsd   c_5_6(%rip), %xmm14
    addsd   %xmm14, %xmm9
    movapd  %xmm4, %xmm14
    mulsd   c_m1_6(%rip), %xmm14
    addsd   %xmm14, %xmm9
    mulsd   %xmm15, %xmm7
    mulsd   %xmm7, %xmm9
    addsd   %xmm9, %xmm8

    movsd   24(%rsp), %xmm9
    mulsd   %xmm9, %xmm8
    movsd   32(%rsp), %xmm9
    movapd  %xmm2, %xmm14
    mulsd   %xmm9, %xmm14
    addsd   %xmm14, %xmm8
    movsd   %xmm8, 64(%rsp)        /* store up temporarily */

    /* um */
    movapd  %xmm10, %xmm5
    mulsd   const_03(%rip), %xmm5
    movapd  %xmm11, %xmm6
    mulsd   const_06(%rip), %xmm6
    movapd  %xmm12, %xmm7
    mulsd   const_01(%rip), %xmm7

    movapd  %xmm5, %xmm9
    addsd   %xmm6, %xmm9
    addsd   %xmm7, %xmm9
    movsd   const_1(%rip), %xmm15
    divsd   %xmm9, %xmm15

    movapd  %xmm0, %xmm8
    mulsd   c_m1_6(%rip), %xmm8
    movapd  %xmm1, %xmm14
    mulsd   c_5_6(%rip), %xmm14
    addsd   %xmm14, %xmm8
    movapd  %xmm2, %xmm14
    mulsd   c_2_6(%rip), %xmm14
    addsd   %xmm14, %xmm8
    mulsd   %xmm15, %xmm5
    mulsd   %xmm5, %xmm8

    movapd  %xmm1, %xmm14
    mulsd   c_2_6(%rip), %xmm14
    movapd  %xmm2, %xmm9
    mulsd   c_5_6(%rip), %xmm9
    addsd   %xmm9, %xmm14
    movapd  %xmm3, %xmm9
    mulsd   c_m1_6(%rip), %xmm9
    addsd   %xmm9, %xmm14
    mulsd   %xmm15, %xmm6
    mulsd   %xmm6, %xmm14
    addsd   %xmm14, %xmm8

    movapd  %xmm2, %xmm9
    mulsd   c_11_6(%rip), %xmm9
    movapd  %xmm3, %xmm14
    mulsd   c_m7_6(%rip), %xmm14
    addsd   %xmm14, %xmm9
    movapd  %xmm4, %xmm14
    mulsd   c_2_6(%rip), %xmm14
    addsd   %xmm14, %xmm9
    mulsd   %xmm15, %xmm7
    mulsd   %xmm7, %xmm9
    addsd   %xmm9, %xmm8          /* um unblended */

    movsd   24(%rsp), %xmm9
    mulsd   %xmm9, %xmm8
    movsd   32(%rsp), %xmm9
    movapd  %xmm2, %xmm14
    mulsd   %xmm9, %xmm14
    addsd   %xmm14, %xmm8          /* um final in xmm8 */

    /* reload up from stack, s2 from stack */
    movsd   64(%rsp), %xmm9        /* up */
    movsd   56(%rsp), %xmm10       /* s2 */

    /* limiter: (up - s2) * (s2 - um) <= 0 -> up=s2, um=s2 */
    movapd  %xmm9, %xmm11
    subsd   %xmm10, %xmm11         /* up - s2 */
    movapd  %xmm10, %xmm12
    subsd   %xmm8, %xmm12          /* s2 - um */
    mulsd   %xmm12, %xmm11         /* product */
    xorpd   %xmm13, %xmm13
    comisd  %xmm13, %xmm11         /* compare product vs 0 */
    jbe     .Lflatten
    jmp     .Lstore_results

.Lflatten:
    movapd  %xmm10, %xmm9          /* up = s2 */
    movapd  %xmm10, %xmm8          /* um = s2 */

.Lstore_results:
    movq    40(%rsp), %rax
    movsd   %xmm9, (%rax,%rdi)
    movq    48(%rsp), %rax
    movsd   %xmm8, (%rax,%rdi)

    incl    %esi
    jmp     .Lloop_v

.Lafter_v:
    /* clamp DENS (v=0) and PRES (v=4) */
    movq    40(%rsp), %rax          /* qp_i */
    movq    48(%rsp), %rcx          /* qm_i */

    movsd   0(%rsp), %xmm0          /* smalldens */
    movsd   (%rax), %xmm1           /* qp dens */
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)

    movsd   8(%rsp), %xmm0          /* smallpres */
    movsd   32(%rax), %xmm1         /* qp pres (v=4 -> offset 32) */
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%rax)

    movsd   0(%rsp), %xmm0
    movsd   (%rcx), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx)

    movsd   8(%rsp), %xmm0
    movsd   32(%rcx), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%rcx)

    incq    %rbp
    jmp     .Lloop_i

.Lend_loop:
    addq    $80, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
.Ldone:
    ret

    .size spark_weno, .-spark_weno
