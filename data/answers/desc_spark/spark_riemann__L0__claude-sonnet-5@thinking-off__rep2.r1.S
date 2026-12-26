/* spark_riemann: HLLC/HLL Riemann solver, x86-64 SysV, AT&T syntax */
.text
.globl spark_riemann
.type spark_riemann,@function

/*
void spark_riemann(long n, const double *qm, const double *qp, const long *shock,
                    long hybrid, double tiny, double *flux)

rdi=n rsi=qm rdx=qp rcx=shock r8=hybrid xmm0=tiny r9=flux
*/

spark_riemann:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    sub     $360, %rsp

    movq    %rdi, %r10
    movq    %rsi, %r11
    movq    %rdx, %r12
    movq    %rcx, %r13
    movq    %r8,  %r14
    movq    %r9,  %r15
    movsd   %xmm0, 8(%rsp)

    xorq    %rbp, %rbp

.Lloop:
    cmpq    %r10, %rbp
    jg      .Ldone

    movq    %rbp, %rax
    imulq   $7, %rax, %rax
    leaq    (%r12,%rax,8), %rbx

    movq    %rbp, %rax
    incq    %rax
    imulq   $7, %rax, %rax
    leaq    (%r11,%rax,8), %r9

    movq    %rbp, %rax
    imulq   $5, %rax, %rax
    leaq    (%r15,%rax,8), %rcx

    movsd   (%rbx), %xmm1
    movsd   8(%rbx), %xmm2
    movsd   32(%rbx), %xmm3
    movsd   (%r9), %xmm4
    movsd   8(%r9), %xmm5
    movsd   32(%r9), %xmm6

    movsd   8(%rsp), %xmm0
    xorpd   %xmm15, %xmm15

    movsd   %xmm1, %xmm7
    cmpltsd %xmm0, %xmm7
    movsd   %xmm1, %xmm9
    cmpnlesd %xmm15, %xmm9
    andpd   %xmm9, %xmm7
    movq    %xmm7, %rax
    testq   %rax, %rax
    jnz     .Lzero

    movsd   %xmm4, %xmm7
    cmpltsd %xmm0, %xmm7
    movsd   %xmm4, %xmm9
    cmpnlesd %xmm15, %xmm9
    andpd   %xmm9, %xmm7
    movq    %xmm7, %rax
    testq   %rax, %rax
    jnz     .Lzero

    movsd   %xmm3, %xmm7
    cmpltsd %xmm0, %xmm7
    movsd   %xmm3, %xmm9
    cmpnlesd %xmm15, %xmm9
    andpd   %xmm9, %xmm7
    movq    %xmm7, %rax
    testq   %rax, %rax
    jnz     .Lzero

    movsd   %xmm6, %xmm7
    cmpltsd %xmm0, %xmm7
    movsd   %xmm6, %xmm9
    cmpnlesd %xmm15, %xmm9
    andpd   %xmm9, %xmm7
    movq    %xmm7, %rax
    testq   %rax, %rax
    jnz     .Lzero

    jmp     .Lcompute

.Lzero:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rcx)
    movsd   %xmm0, 8(%rcx)
    movsd   %xmm0, 16(%rcx)
    movsd   %xmm0, 24(%rcx)
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext

.Lcompute:
    movsd   40(%rbx), %xmm7
    mulsd   %xmm3, %xmm7
    divsd   %xmm1, %xmm7
    sqrtsd  %xmm7, %xmm7      /* cL */

    movsd   40(%r9), %xmm8
    mulsd   %xmm6, %xmm8
    divsd   %xmm4, %xmm8
    sqrtsd  %xmm8, %xmm8      /* cR */

    movsd   %xmm2, %xmm9
    subsd   %xmm7, %xmm9
    movsd   %xmm5, %xmm10
    subsd   %xmm8, %xmm10
    movsd   %xmm9, %xmm11
    minsd   %xmm10, %xmm11
    movsd   %xmm11, 32(%rsp)   /* SL */

    movsd   %xmm2, %xmm9
    addsd   %xmm7, %xmm9
    movsd   %xmm5, %xmm10
    addsd   %xmm8, %xmm10
    movsd   %xmm9, %xmm11
    maxsd   %xmm10, %xmm11
    movsd   %xmm11, 40(%rsp)   /* SR */

    movsd   16(%rbx), %xmm12
    movsd   24(%rbx), %xmm13
    movsd   16(%r9), %xmm14
    movsd   24(%r9), %xmm15

    movsd   %xmm2, %xmm9
    mulsd   %xmm2, %xmm9
    movsd   %xmm12, %xmm10
    mulsd   %xmm12, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm13, %xmm10
    mulsd   %xmm13, %xmm10
    addsd   %xmm10, %xmm9     /* u2L */

    movsd   %xmm5, %xmm10
    mulsd   %xmm5, %xmm10
    movsd   %xmm14, %xmm7
    mulsd   %xmm14, %xmm7
    addsd   %xmm7, %xmm10
    movsd   %xmm15, %xmm7
    mulsd   %xmm15, %xmm7
    addsd   %xmm7, %xmm10     /* u2R */

    movsd   %xmm1, 48(%rsp)
    movsd   %xmm1, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, 56(%rsp)
    movsd   %xmm1, %xmm7
    mulsd   %xmm12, %xmm7
    movsd   %xmm7, 64(%rsp)
    movsd   %xmm1, %xmm7
    mulsd   %xmm13, %xmm7
    movsd   %xmm7, 72(%rsp)
    movsd   %xmm1, %xmm7
    mulsd   %xmm9, %xmm7
    mulsd   .Lhalf(%rip), %xmm7
    movsd   48(%rbx), %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm7, 80(%rsp)

    movsd   %xmm4, 88(%rsp)
    movsd   %xmm4, %xmm7
    mulsd   %xmm5, %xmm7
    movsd   %xmm7, 96(%rsp)
    movsd   %xmm4, %xmm7
    mulsd   %xmm14, %xmm7
    movsd   %xmm7, 104(%rsp)
    movsd   %xmm4, %xmm7
    mulsd   %xmm15, %xmm7
    movsd   %xmm7, 112(%rsp)
    movsd   %xmm4, %xmm7
    mulsd   %xmm10, %xmm7
    mulsd   .Lhalf(%rip), %xmm7
    movsd   48(%r9), %xmm8
    addsd   %xmm8, %xmm7
    movsd   %xmm7, 120(%rsp)

    movsd   56(%rsp), %xmm7
    movsd   %xmm7, 128(%rsp)
    movsd   %xmm7, %xmm8
    mulsd   %xmm2, %xmm8
    addsd   %xmm3, %xmm8
    movsd   %xmm8, 136(%rsp)
    movsd   %xmm7, %xmm8
    mulsd   %xmm12, %xmm8
    movsd   %xmm8, 144(%rsp)
    movsd   %xmm7, %xmm8
    mulsd   %xmm13, %xmm8
    movsd   %xmm8, 152(%rsp)
    movsd   80(%rsp), %xmm8
    addsd   %xmm3, %xmm8
    mulsd   %xmm2, %xmm8
    movsd   %xmm8, 160(%rsp)

    movsd   96(%rsp), %xmm7
    movsd   %xmm7, 168(%rsp)
    movsd   %xmm7, %xmm8
    mulsd   %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    movsd   %xmm8, 176(%rsp)
    movsd   %xmm7, %xmm8
    mulsd   %xmm14, %xmm8
    movsd   %xmm8, 184(%rsp)
    movsd   %xmm7, %xmm8
    mulsd   %xmm15, %xmm8
    movsd   %xmm8, 192(%rsp)
    movsd   120(%rsp), %xmm8
    addsd   %xmm6, %xmm8
    mulsd   %xmm5, %xmm8
    movsd   %xmm8, 200(%rsp)

    testq   %r14, %r14
    jz      .Lnohybrid
    movq    (%r13,%rbp,8), %rax
    movq    8(%r13,%rbp,8), %rdx
    orq     %rdx, %rax
    testq   %rax, %rax
    jz      .Lnohybrid

    movsd   32(%rsp), %xmm11
    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm11
    jbe     .Lhyb_notSLpos
    movsd   128(%rsp), %xmm0
    movsd   %xmm0, (%rcx)
    movsd   136(%rsp), %xmm0
    movsd   %xmm0, 8(%rcx)
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 16(%rcx)
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, 24(%rcx)
    movsd   160(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext
.Lhyb_notSLpos:
    movsd   40(%rsp), %xmm11
    xorpd   %xmm0, %xmm0
    comisd  %xmm11, %xmm0
    jbe     .Lhyb_mid
    movsd   168(%rsp), %xmm0
    movsd   %xmm0, (%rcx)
    movsd   176(%rsp), %xmm0
    movsd   %xmm0, 8(%rcx)
    movsd   184(%rsp), %xmm0
    movsd   %xmm0, 16(%rcx)
    movsd   192(%rsp), %xmm0
    movsd   %xmm0, 24(%rcx)
    movsd   200(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext
.Lhyb_mid:
    movsd   32(%rsp), %xmm11
    movsd   40(%rsp), %xmm12
    movsd   %xmm12, %xmm13
    subsd   %xmm11, %xmm13
    movsd   %xmm12, %xmm14
    mulsd   %xmm11, %xmm14
    xorq    %r8, %r8
.Lhyb_mid_loop:
    movsd   48(%rsp,%r8,8), %xmm0
    movsd   88(%rsp,%r8,8), %xmm1
    movsd   128(%rsp,%r8,8), %xmm2
    movsd   168(%rsp,%r8,8), %xmm3
    subsd   %xmm0, %xmm1
    mulsd   %xmm14, %xmm1
    movsd   %xmm12, %xmm4
    mulsd   %xmm2, %xmm4
    movsd   %xmm11, %xmm5
    mulsd   %xmm3, %xmm5
    subsd   %xmm5, %xmm4
    addsd   %xmm1, %xmm4
    divsd   %xmm13, %xmm4
    movsd   %xmm4, (%rcx,%r8,8)
    incq    %r8
    cmpq    $5, %r8
    jl      .Lhyb_mid_loop
    jmp     .Lnext

.Lnohybrid:
    movsd   32(%rsp), %xmm11
    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm11
    jb      .Lnotsl
    movsd   128(%rsp), %xmm0
    movsd   %xmm0, (%rcx)
    movsd   136(%rsp), %xmm0
    movsd   %xmm0, 8(%rcx)
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 16(%rcx)
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, 24(%rcx)
    movsd   160(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext
.Lnotsl:
    movsd   48(%rsp), %xmm1
    movsd   8(%rbx), %xmm2
    movsd   32(%rbx), %xmm3
    movsd   88(%rsp), %xmm4
    movsd   8(%r9), %xmm5
    movsd   32(%r9), %xmm6

    movsd   40(%rsp), %xmm12
    movsd   32(%rsp), %xmm11

    movsd   %xmm12, %xmm0
    subsd   %xmm5, %xmm0
    movsd   %xmm0, 248(%rsp)   /* nR */

    movsd   %xmm4, %xmm8
    mulsd   %xmm5, %xmm8
    mulsd   %xmm0, %xmm8

    movsd   %xmm11, %xmm7
    subsd   %xmm2, %xmm7
    movsd   %xmm7, 240(%rsp)   /* nL */

    movsd   %xmm1, %xmm9
    mulsd   %xmm2, %xmm9
    mulsd   %xmm7, %xmm9

    subsd   %xmm9, %xmm8
    addsd   %xmm3, %xmm8
    subsd   %xmm6, %xmm8

    movsd   %xmm4, %xmm10
    mulsd   %xmm0, %xmm10
    movsd   %xmm1, %xmm14
    mulsd   %xmm7, %xmm14
    subsd   %xmm14, %xmm10

    movsd   %xmm8, %xmm15
    divsd   %xmm10, %xmm15
    movsd   %xmm15, 216(%rsp)  /* qs */

    movsd   %xmm11, %xmm8
    subsd   %xmm15, %xmm8
    movsd   %xmm8, 224(%rsp)   /* dL */

    movsd   %xmm12, %xmm9
    subsd   %xmm15, %xmm9
    movsd   %xmm9, 232(%rsp)   /* dR */

    movsd   %xmm15, %xmm13
    subsd   %xmm2, %xmm13
    movsd   %xmm1, %xmm14
    mulsd   %xmm7, %xmm14
    mulsd   %xmm13, %xmm14
    addsd   %xmm3, %xmm14
    movsd   %xmm14, 256(%rsp)  /* ps */

    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm15
    jb      .Lqsneg

    /* qs>=0: L star */
    movsd   240(%rsp), %xmm0
    movsd   224(%rsp), %xmm1
    movsd   48(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   %xmm2, 264(%rsp)   /* US0 */
    movsd   216(%rsp), %xmm15
    movsd   %xmm2, %xmm3
    mulsd   %xmm15, %xmm3
    movsd   %xmm3, 272(%rsp)   /* US1 */
    movsd   64(%rsp), %xmm4
    mulsd   %xmm0, %xmm4
    divsd   %xmm1, %xmm4
    movsd   %xmm4, 280(%rsp)   /* US2 */
    movsd   72(%rsp), %xmm5
    mulsd   %xmm0, %xmm5
    divsd   %xmm1, %xmm5
    movsd   %xmm5, 288(%rsp)   /* US3 */
    movsd   80(%rsp), %xmm6
    mulsd   %xmm0, %xmm6
    divsd   %xmm1, %xmm6
    movsd   256(%rsp), %xmm7
    mulsd   %xmm15, %xmm7
    movsd   32(%rbx), %xmm8
    movsd   8(%rbx), %xmm9
    mulsd   %xmm9, %xmm8
    subsd   %xmm8, %xmm7
    divsd   %xmm1, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, 296(%rsp)   /* US4 */

    movsd   32(%rsp), %xmm0
    movsd   %xmm0, 304(%rsp)   /* S = SL */

    leaq    48(%rsp), %r8      /* U = UL */
    leaq    128(%rsp), %rax    /* FF = FL */
    jmp     .Lstarfinish

.Lqsneg:
    movsd   40(%rsp), %xmm0
    xorpd   %xmm10, %xmm10
    comisd  %xmm0, %xmm10
    jbe     .Lstarright
    movsd   168(%rsp), %xmm0
    movsd   %xmm0, (%rcx)
    movsd   176(%rsp), %xmm0
    movsd   %xmm0, 8(%rcx)
    movsd   184(%rsp), %xmm0
    movsd   %xmm0, 16(%rcx)
    movsd   192(%rsp), %xmm0
    movsd   %xmm0, 24(%rcx)
    movsd   200(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext

.Lstarright:
    movsd   248(%rsp), %xmm0
    movsd   232(%rsp), %xmm1
    movsd   88(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   %xmm2, 264(%rsp)
    movsd   216(%rsp), %xmm15
    movsd   %xmm2, %xmm3
    mulsd   %xmm15, %xmm3
    movsd   %xmm3, 272(%rsp)
    movsd   104(%rsp), %xmm4
    mulsd   %xmm0, %xmm4
    divsd   %xmm1, %xmm4
    movsd   %xmm4, 280(%rsp)
    movsd   112(%rsp), %xmm5
    mulsd   %xmm0, %xmm5
    divsd   %xmm1, %xmm5
    movsd   %xmm5, 288(%rsp)
    movsd   120(%rsp), %xmm6
    mulsd   %xmm0, %xmm6
    divsd   %xmm1, %xmm6
    movsd   256(%rsp), %xmm7
    mulsd   %xmm15, %xmm7
    movsd   32(%r9), %xmm8
    movsd   8(%r9), %xmm9
    mulsd   %xmm9, %xmm8
    subsd   %xmm8, %xmm7
    divsd   %xmm1, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, 296(%rsp)

    movsd   40(%rsp), %xmm0
    movsd   %xmm0, 304(%rsp)

    leaq    88(%rsp), %r8      /* U = UR */
    leaq    168(%rsp), %rax    /* FF = FR */

.Lstarfinish:
    movsd   304(%rsp), %xmm15
    xorq    %rdx, %rdx
.Lstarloop_body:
    movsd   264(%rsp,%rdx,8), %xmm0   /* US[v] */
    movsd   (%r8,%rdx,8), %xmm1       /* U[v] */
    subsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   (%rax,%rdx,8), %xmm2      /* FF[v] */
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%rcx,%rdx,8)
    incq    %rdx
    cmpq    $5, %rdx
    jl      .Lstarloop_body
    jmp     .Lnext

.Lnext:
    incq    %rbp
    jmp     .Lloop

.Ldone:
    add     $360, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size spark_riemann, .-spark_riemann

.section .rodata
.align 8
.Lhalf:
    .double 0.5
