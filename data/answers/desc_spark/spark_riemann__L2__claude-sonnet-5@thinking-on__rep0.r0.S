/* x86-64 AT&T syntax, SysV ABI, SSE2 only.
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                     const long *shock, long hybrid, double tiny,
 *                     double *flux)
 */

    .section .rodata
    .align 8
half_const:
    .double 0.5

    .text
    .globl spark_riemann
    .type spark_riemann,@function

spark_riemann:
    /* args: rdi=n rsi=qm rdx=qp rcx=shock r8=hybrid xmm0=tiny r9=flux */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $224, %rsp

    mov     %rdi, %r12        /* n     */
    mov     %rsi, %r13        /* qm    */
    mov     %rdx, %r14        /* qp    */
    mov     %rcx, %r15        /* shock */
    mov     %r8,  %rbp        /* hybrid */
    mov     %r9,  %rbx        /* flux  */

    movsd   %xmm0, %xmm15     /* tau = tiny */
    pxor    %xmm14, %xmm14    /* xmm14 = 0.0 */

    xor     %r10d, %r10d      /* f = 0 */

.Lloop:
    cmp     %r12, %r10
    jg      .Ldone

    mov     %r10, %rax
    imul    $56, %rax
    lea     (%r14,%rax,1), %r8     /* L = qp + 56*f  */
    lea     56(%r13,%rax,1), %r9   /* R = qm + 56*f+56 */

    mov     %r10, %rdx
    imul    $40, %rdx
    lea     (%rbx,%rdx,1), %r11    /* out = flux + 40*f */

    /* ---- zero-flux validity check ---- */
    movsd   (%r8), %xmm0
    ucomisd %xmm14, %xmm0
    jbe     .Lchk1
    ucomisd %xmm15, %xmm0
    jb      .Lzeroflux
.Lchk1:
    movsd   32(%r8), %xmm0
    ucomisd %xmm14, %xmm0
    jbe     .Lchk2
    ucomisd %xmm15, %xmm0
    jb      .Lzeroflux
.Lchk2:
    movsd   (%r9), %xmm0
    ucomisd %xmm14, %xmm0
    jbe     .Lchk3
    ucomisd %xmm15, %xmm0
    jb      .Lzeroflux
.Lchk3:
    movsd   32(%r9), %xmm0
    ucomisd %xmm14, %xmm0
    jbe     .Lchk4
    ucomisd %xmm15, %xmm0
    jb      .Lzeroflux
.Lchk4:
    jmp     .Lcompute

.Lzeroflux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r11)
    movsd   %xmm0, 8(%r11)
    movsd   %xmm0, 16(%r11)
    movsd   %xmm0, 24(%r11)
    movsd   %xmm0, 32(%r11)
    jmp     .Lnext

.Lcompute:
    /* ---- cL, cR, SL, SR ---- */
    movsd   40(%r8), %xmm1
    mulsd   32(%r8), %xmm1
    divsd   (%r8), %xmm1
    sqrtsd  %xmm1, %xmm1          /* cL */

    movsd   40(%r9), %xmm2
    mulsd   32(%r9), %xmm2
    divsd   (%r9), %xmm2
    sqrtsd  %xmm2, %xmm2          /* cR */

    movsd   8(%r8), %xmm3
    subsd   %xmm1, %xmm3          /* uL-cL */
    movsd   8(%r9), %xmm4
    subsd   %xmm2, %xmm4          /* uR-cR */
    minsd   %xmm4, %xmm3          /* SL */
    movsd   %xmm3, 160(%rsp)

    movsd   8(%r8), %xmm5
    addsd   %xmm1, %xmm5          /* uL+cL */
    movsd   8(%r9), %xmm6
    addsd   %xmm2, %xmm6          /* uR+cR */
    maxsd   %xmm6, %xmm5          /* SR */
    movsd   %xmm5, 168(%rsp)

    /* ---- EL ---- */
    movsd   8(%r8), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%r8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%r8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   (%r8), %xmm0
    mulsd   half_const(%rip), %xmm0
    addsd   48(%r8), %xmm0
    movsd   %xmm0, 112(%rsp)       /* UL[4]=EL */

    /* ---- ER ---- */
    movsd   8(%r9), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%r9), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%r9), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   (%r9), %xmm0
    mulsd   half_const(%rip), %xmm0
    addsd   48(%r9), %xmm0
    movsd   %xmm0, 152(%rsp)        /* UR[4]=ER */

    /* ---- UL / FL ---- */
    movsd   (%r8), %xmm0
    movsd   %xmm0, 80(%rsp)
    movsd   8(%r8), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 88(%rsp)
    movsd   %xmm0, 0(%rsp)

    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   32(%r8), %xmm2
    movsd   %xmm2, 8(%rsp)

    movsd   16(%r8), %xmm3
    movsd   (%r8), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, 96(%rsp)
    movsd   %xmm0, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, 16(%rsp)

    movsd   24(%r8), %xmm6
    movsd   (%r8), %xmm7
    mulsd   %xmm6, %xmm7
    movsd   %xmm7, 104(%rsp)
    movsd   %xmm0, %xmm8
    mulsd   %xmm6, %xmm8
    movsd   %xmm8, 24(%rsp)

    movsd   112(%rsp), %xmm9
    addsd   32(%r8), %xmm9
    mulsd   %xmm1, %xmm9
    movsd   %xmm9, 32(%rsp)

    /* ---- UR / FR ---- */
    movsd   (%r9), %xmm0
    movsd   %xmm0, 120(%rsp)
    movsd   8(%r9), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 128(%rsp)
    movsd   %xmm0, 40(%rsp)

    movsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    addsd   32(%r9), %xmm2
    movsd   %xmm2, 48(%rsp)

    movsd   16(%r9), %xmm3
    movsd   (%r9), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, 136(%rsp)
    movsd   %xmm0, %xmm5
    mulsd   %xmm3, %xmm5
    movsd   %xmm5, 56(%rsp)

    movsd   24(%r9), %xmm6
    movsd   (%r9), %xmm7
    mulsd   %xmm6, %xmm7
    movsd   %xmm7, 144(%rsp)
    movsd   %xmm0, %xmm8
    mulsd   %xmm6, %xmm8
    movsd   %xmm8, 64(%rsp)

    movsd   152(%rsp), %xmm9
    addsd   32(%r9), %xmm9
    mulsd   %xmm1, %xmm9
    movsd   %xmm9, 72(%rsp)

    /* ---- decide HLLE vs HLLC ---- */
    testq   %rbp, %rbp
    jz      .Ldo_hllc
    mov     (%r15,%r10,8), %rax
    mov     8(%r15,%r10,8), %rcx
    or      %rcx, %rax
    jz      .Ldo_hllc
    jmp     .Ldo_hlle

    /* ================= HLLE ================= */
.Ldo_hlle:
    movsd   160(%rsp), %xmm0
    pxor    %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .Lhlle_FL
    movsd   168(%rsp), %xmm2
    ucomisd %xmm1, %xmm2
    jb      .Lhlle_FR
    jmp     .Lhlle_mid

.Lhlle_FL:
    movsd   0(%rsp), %xmm0
    movsd   %xmm0, (%r11)
    movsd   8(%rsp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   16(%rsp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   24(%rsp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   32(%rsp), %xmm0
    movsd   %xmm0, 32(%r11)
    jmp     .Lnext

.Lhlle_FR:
    movsd   40(%rsp), %xmm0
    movsd   %xmm0, (%r11)
    movsd   48(%rsp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   56(%rsp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   64(%rsp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   72(%rsp), %xmm0
    movsd   %xmm0, 32(%r11)
    jmp     .Lnext

.Lhlle_mid:
    movsd   168(%rsp), %xmm0      /* SR */
    movsd   160(%rsp), %xmm1      /* SL */
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2          /* SR-SL */
    movsd   %xmm0, %xmm3
    mulsd   %xmm1, %xmm3          /* SR*SL */

    movsd   0(%rsp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   40(%rsp), %xmm5
    mulsd   %xmm1, %xmm5
    subsd   %xmm5, %xmm4
    movsd   120(%rsp), %xmm6
    subsd   80(%rsp), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm4
    divsd   %xmm2, %xmm4
    movsd   %xmm4, (%r11)

    movsd   8(%rsp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   48(%rsp), %xmm5
    mulsd   %xmm1, %xmm5
    subsd   %xmm5, %xmm4
    movsd   128(%rsp), %xmm6
    subsd   88(%rsp), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm4
    divsd   %xmm2, %xmm4
    movsd   %xmm4, 8(%r11)

    movsd   16(%rsp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   56(%rsp), %xmm5
    mulsd   %xmm1, %xmm5
    subsd   %xmm5, %xmm4
    movsd   136(%rsp), %xmm6
    subsd   96(%rsp), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm4
    divsd   %xmm2, %xmm4
    movsd   %xmm4, 16(%r11)

    movsd   24(%rsp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   64(%rsp), %xmm5
    mulsd   %xmm1, %xmm5
    subsd   %xmm5, %xmm4
    movsd   144(%rsp), %xmm6
    subsd   104(%rsp), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm4
    divsd   %xmm2, %xmm4
    movsd   %xmm4, 24(%r11)

    movsd   32(%rsp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   72(%rsp), %xmm5
    mulsd   %xmm1, %xmm5
    subsd   %xmm5, %xmm4
    movsd   152(%rsp), %xmm6
    subsd   112(%rsp), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm4
    divsd   %xmm2, %xmm4
    movsd   %xmm4, 32(%r11)
    jmp     .Lnext

    /* ================= HLLC ================= */
.Ldo_hllc:
    movsd   160(%rsp), %xmm0      /* SL */
    movsd   8(%r8), %xmm1         /* uL */
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2          /* NL */
    movsd   %xmm2, 176(%rsp)

    movsd   168(%rsp), %xmm3      /* SR */
    movsd   8(%r9), %xmm4         /* uR */
    movsd   %xmm3, %xmm5
    subsd   %xmm4, %xmm5          /* NR */
    movsd   %xmm5, 184(%rsp)

    movsd   (%r9), %xmm6
    mulsd   %xmm4, %xmm6
    mulsd   %xmm5, %xmm6          /* rhoR*uR*NR */
    movsd   (%r8), %xmm7
    mulsd   %xmm1, %xmm7
    mulsd   %xmm2, %xmm7          /* rhoL*uL*NL */
    subsd   %xmm7, %xmm6
    addsd   32(%r8), %xmm6
    subsd   32(%r9), %xmm6        /* numerator */

    movsd   (%r9), %xmm8
    mulsd   %xmm5, %xmm8          /* rhoR*NR */
    movsd   (%r8), %xmm9
    mulsd   %xmm2, %xmm9          /* rhoL*NL */
    subsd   %xmm9, %xmm8          /* denominator */

    divsd   %xmm8, %xmm6          /* qstar */
    movsd   %xmm6, 208(%rsp)

    movsd   %xmm0, %xmm10
    subsd   %xmm6, %xmm10         /* DL */
    movsd   %xmm10, 192(%rsp)

    movsd   %xmm3, %xmm11
    subsd   %xmm6, %xmm11         /* DR */
    movsd   %xmm11, 200(%rsp)

    movsd   %xmm6, %xmm12
    subsd   %xmm1, %xmm12         /* qstar-uL */
    movsd   (%r8), %xmm13
    mulsd   %xmm2, %xmm13
    mulsd   %xmm12, %xmm13
    addsd   32(%r8), %xmm13       /* pstar */
    movsd   %xmm13, 216(%rsp)

    movsd   160(%rsp), %xmm0
    pxor    %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lhllc_FL

    movsd   208(%rsp), %xmm2
    ucomisd %xmm1, %xmm2
    jae     .Lhllc_starL

    movsd   168(%rsp), %xmm3
    ucomisd %xmm1, %xmm3
    jae     .Lhllc_starR

    jmp     .Lhllc_FR

.Lhllc_FL:
    movsd   0(%rsp), %xmm0
    movsd   %xmm0, (%r11)
    movsd   8(%rsp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   16(%rsp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   24(%rsp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   32(%rsp), %xmm0
    movsd   %xmm0, 32(%r11)
    jmp     .Lnext

.Lhllc_FR:
    movsd   40(%rsp), %xmm0
    movsd   %xmm0, (%r11)
    movsd   48(%rsp), %xmm0
    movsd   %xmm0, 8(%r11)
    movsd   56(%rsp), %xmm0
    movsd   %xmm0, 16(%r11)
    movsd   64(%rsp), %xmm0
    movsd   %xmm0, 24(%r11)
    movsd   72(%rsp), %xmm0
    movsd   %xmm0, 32(%r11)
    jmp     .Lnext

.Lhllc_starL:
    movsd   (%r8), %xmm4
    mulsd   176(%rsp), %xmm4
    divsd   192(%rsp), %xmm4      /* RND = rhoL*NL/DL */
    movsd   %xmm4, %xmm5
    mulsd   208(%rsp), %xmm5      /* Ustar1 */
    movsd   %xmm4, %xmm6
    mulsd   16(%r8), %xmm6        /* Ustar2 */
    movsd   %xmm4, %xmm7
    mulsd   24(%r8), %xmm7        /* Ustar3 */
    movsd   112(%rsp), %xmm8      /* EL */
    mulsd   176(%rsp), %xmm8
    movsd   216(%rsp), %xmm9
    mulsd   208(%rsp), %xmm9
    addsd   %xmm9, %xmm8
    movsd   32(%r8), %xmm9
    mulsd   8(%r8), %xmm9
    subsd   %xmm9, %xmm8
    divsd   192(%rsp), %xmm8      /* Ustar4 */

    movsd   160(%rsp), %xmm10     /* SL */

    movsd   %xmm4, %xmm11
    subsd   80(%rsp), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   0(%rsp), %xmm11
    movsd   %xmm11, (%r11)

    movsd   %xmm5, %xmm11
    subsd   88(%rsp), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   8(%rsp), %xmm11
    movsd   %xmm11, 8(%r11)

    movsd   %xmm6, %xmm11
    subsd   96(%rsp), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   16(%rsp), %xmm11
    movsd   %xmm11, 16(%r11)

    movsd   %xmm7, %xmm11
    subsd   104(%rsp), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   24(%rsp), %xmm11
    movsd   %xmm11, 24(%r11)

    movsd   %xmm8, %xmm11
    subsd   112(%rsp), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   32(%rsp), %xmm11
    movsd   %xmm11, 32(%r11)
    jmp     .Lnext

.Lhllc_starR:
    movsd   (%r9), %xmm4
    mulsd   184(%rsp), %xmm4
    divsd   200(%rsp), %xmm4      /* RND = rhoR*NR/DR */
    movsd   %xmm4, %xmm5
    mulsd   208(%rsp), %xmm5
    movsd   %xmm4, %xmm6
    mulsd   16(%r9), %xmm6
    movsd   %xmm4, %xmm7
    mulsd   24(%r9), %xmm7
    movsd   152(%rsp), %xmm8      /* ER */
    mulsd   184(%rsp), %xmm8
    movsd   216(%rsp), %xmm9
    mulsd   208(%rsp), %xmm9
    addsd   %xmm9, %xmm8
    movsd   32(%r9), %xmm9
    mulsd   8(%r9), %xmm9
    subsd   %xmm9, %xmm8
    divsd   200(%rsp), %xmm8

    movsd   168(%rsp), %xmm10     /* SR */

    movsd   %xmm4, %xmm11
    subsd   120(%rsp), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   40(%rsp), %xmm11
    movsd   %xmm11, (%r11)

    movsd   %xmm5, %xmm11
    subsd   128(%rsp), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   48(%rsp), %xmm11
    movsd   %xmm11, 8(%r11)

    movsd   %xmm6, %xmm11
    subsd   136(%rsp), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   56(%rsp), %xmm11
    movsd   %xmm11, 16(%r11)

    movsd   %xmm7, %xmm11
    subsd   144(%rsp), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   64(%rsp), %xmm11
    movsd   %xmm11, 24(%r11)

    movsd   %xmm8, %xmm11
    subsd   152(%rsp), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   72(%rsp), %xmm11
    movsd   %xmm11, 32(%r11)
    jmp     .Lnext

.Lnext:
    incq    %r10
    jmp     .Lloop

.Ldone:
    add     $224, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size spark_riemann, .-spark_riemann
