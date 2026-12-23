/* x86-64 GNU assembler (AT&T syntax) implementation of spark_riemann
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                     const long *shock, long hybrid, double tiny,
 *                     double *flux)
 *
 * SysV AMD64 argument registers:
 *   rdi = n
 *   rsi = qm
 *   rdx = qp
 *   rcx = shock
 *   r8  = hybrid
 *   xmm0 = tiny
 *   r9  = flux
 */

    .section .rodata
    .align 8
half_const:
    .double 0.5

    .text
    .globl spark_riemann
    .type spark_riemann,@function

spark_riemann:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    sub     $480, %rsp

    /* preserve tiny before it gets clobbered */
    movapd  %xmm0, %xmm15
    pxor    %xmm14, %xmm14
    movsd   half_const(%rip), %xmm13

    /* loop bound = n + 1 */
    lea     1(%rdi), %rbp

    xor     %ebx, %ebx          /* f = 0 */

    mov     %rdx, %r10          /* Lptr = qp + 56*f      (f=0 -> qp) */
    lea     56(%rsi), %r11      /* Rptr = qm + 56*(f+1)  (f=0 -> qm+56) */
    mov     %r9, %r12           /* flux pointer */
    mov     %rcx, %r13          /* shockL ptr = &shock[f] */
    lea     8(%rcx), %r14       /* shockR ptr = &shock[f+1] */
    mov     %r8, %r15           /* hybrid */

.Lloop:
    cmp     %rbp, %rbx
    jge     .Ldone

    /* ---- load L state into rsp+0..48 ---- */
    movsd   0(%r10), %xmm0
    movsd   %xmm0, 0(%rsp)
    movsd   8(%r10), %xmm0
    movsd   %xmm0, 8(%rsp)
    movsd   16(%r10), %xmm0
    movsd   %xmm0, 16(%rsp)
    movsd   24(%r10), %xmm0
    movsd   %xmm0, 24(%rsp)
    movsd   32(%r10), %xmm0
    movsd   %xmm0, 32(%rsp)
    movsd   40(%r10), %xmm0
    movsd   %xmm0, 40(%rsp)
    movsd   48(%r10), %xmm0
    movsd   %xmm0, 48(%rsp)

    /* ---- load R state into rsp+56..104 ---- */
    movsd   0(%r11), %xmm0
    movsd   %xmm0, 56(%rsp)
    movsd   8(%r11), %xmm0
    movsd   %xmm0, 64(%rsp)
    movsd   16(%r11), %xmm0
    movsd   %xmm0, 72(%rsp)
    movsd   24(%r11), %xmm0
    movsd   %xmm0, 80(%rsp)
    movsd   32(%r11), %xmm0
    movsd   %xmm0, 88(%rsp)
    movsd   40(%r11), %xmm0
    movsd   %xmm0, 96(%rsp)
    movsd   48(%r11), %xmm0
    movsd   %xmm0, 104(%rsp)

    /* ---- tiny check on rho_L, rho_R, p_L, p_R ---- */
    xor     %r8d, %r8d

    movsd   0(%rsp), %xmm0
    ucomisd %xmm14, %xmm0
    seta    %al
    ucomisd %xmm15, %xmm0
    setb    %cl
    and     %cl, %al
    or      %al, %r8b

    movsd   56(%rsp), %xmm0
    ucomisd %xmm14, %xmm0
    seta    %al
    ucomisd %xmm15, %xmm0
    setb    %cl
    and     %cl, %al
    or      %al, %r8b

    movsd   32(%rsp), %xmm0
    ucomisd %xmm14, %xmm0
    seta    %al
    ucomisd %xmm15, %xmm0
    setb    %cl
    and     %cl, %al
    or      %al, %r8b

    movsd   88(%rsp), %xmm0
    ucomisd %xmm14, %xmm0
    seta    %al
    ucomisd %xmm15, %xmm0
    setb    %cl
    and     %cl, %al
    or      %al, %r8b

    test    %r8b, %r8b
    jnz     .Lzero_flux

    /* ---- c_L, c_R ---- */
    movsd   40(%rsp), %xmm0
    mulsd   32(%rsp), %xmm0
    divsd   0(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 112(%rsp)

    movsd   96(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    divsd   56(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 120(%rsp)

    /* SL = min(u_L-c_L, u_R-c_R) */
    movsd   8(%rsp), %xmm0
    subsd   112(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    subsd   120(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, 128(%rsp)

    /* SR = max(u_L+c_L, u_R+c_R) */
    movsd   8(%rsp), %xmm0
    addsd   112(%rsp), %xmm0
    movsd   64(%rsp), %xmm1
    addsd   120(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 136(%rsp)

    /* ---- E_L, U_L, F_L ---- */
    movsd   8(%rsp), %xmm0
    mulsd   8(%rsp), %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   16(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   24(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   0(%rsp), %xmm0
    mulsd   %xmm13, %xmm0
    addsd   48(%rsp), %xmm0
    movsd   %xmm0, 144(%rsp)

    movsd   0(%rsp), %xmm1
    movsd   %xmm1, 160(%rsp)
    movsd   0(%rsp), %xmm2
    mulsd   8(%rsp), %xmm2
    movsd   %xmm2, 168(%rsp)
    movsd   0(%rsp), %xmm2
    mulsd   16(%rsp), %xmm2
    movsd   %xmm2, 176(%rsp)
    movsd   0(%rsp), %xmm2
    mulsd   24(%rsp), %xmm2
    movsd   %xmm2, 184(%rsp)
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 192(%rsp)

    movsd   168(%rsp), %xmm1
    movsd   %xmm1, 240(%rsp)
    movsd   168(%rsp), %xmm1
    mulsd   8(%rsp), %xmm1
    addsd   32(%rsp), %xmm1
    movsd   %xmm1, 248(%rsp)
    movsd   168(%rsp), %xmm1
    mulsd   16(%rsp), %xmm1
    movsd   %xmm1, 256(%rsp)
    movsd   168(%rsp), %xmm1
    mulsd   24(%rsp), %xmm1
    movsd   %xmm1, 264(%rsp)
    movsd   144(%rsp), %xmm1
    addsd   32(%rsp), %xmm1
    mulsd   8(%rsp), %xmm1
    movsd   %xmm1, 272(%rsp)

    /* ---- E_R, U_R, F_R ---- */
    movsd   64(%rsp), %xmm0
    mulsd   64(%rsp), %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   72(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   80(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   56(%rsp), %xmm0
    mulsd   %xmm13, %xmm0
    addsd   104(%rsp), %xmm0
    movsd   %xmm0, 152(%rsp)

    movsd   56(%rsp), %xmm1
    movsd   %xmm1, 200(%rsp)
    movsd   56(%rsp), %xmm2
    mulsd   64(%rsp), %xmm2
    movsd   %xmm2, 208(%rsp)
    movsd   56(%rsp), %xmm2
    mulsd   72(%rsp), %xmm2
    movsd   %xmm2, 216(%rsp)
    movsd   56(%rsp), %xmm2
    mulsd   80(%rsp), %xmm2
    movsd   %xmm2, 224(%rsp)
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, 232(%rsp)

    movsd   208(%rsp), %xmm1
    movsd   %xmm1, 280(%rsp)
    movsd   208(%rsp), %xmm1
    mulsd   64(%rsp), %xmm1
    addsd   88(%rsp), %xmm1
    movsd   %xmm1, 288(%rsp)
    movsd   208(%rsp), %xmm1
    mulsd   72(%rsp), %xmm1
    movsd   %xmm1, 296(%rsp)
    movsd   208(%rsp), %xmm1
    mulsd   80(%rsp), %xmm1
    movsd   %xmm1, 304(%rsp)
    movsd   152(%rsp), %xmm1
    addsd   88(%rsp), %xmm1
    mulsd   64(%rsp), %xmm1
    movsd   %xmm1, 312(%rsp)

    /* ---- choose HLLE or HLLC ---- */
    movq    (%r13), %rax
    movq    (%r14), %rcx
    or      %rcx, %rax
    test    %r15, %r15
    jz      .Ldo_hllc
    test    %rax, %rax
    jz      .Ldo_hllc

    /* ================= HLLE ================= */
.Ldo_hlle:
    movsd   128(%rsp), %xmm0
    ucomisd %xmm14, %xmm0
    ja      .Lhlle_FL
    movsd   136(%rsp), %xmm0
    ucomisd %xmm14, %xmm0
    jb      .Lhlle_FR

    /* component 0 */
    movsd   136(%rsp), %xmm0
    mulsd   240(%rsp), %xmm0
    movsd   128(%rsp), %xmm1
    mulsd   280(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    mulsd   128(%rsp), %xmm1
    movsd   200(%rsp), %xmm2
    subsd   160(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    subsd   128(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 440(%rsp)

    /* component 1 */
    movsd   136(%rsp), %xmm0
    mulsd   248(%rsp), %xmm0
    movsd   128(%rsp), %xmm1
    mulsd   288(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    mulsd   128(%rsp), %xmm1
    movsd   208(%rsp), %xmm2
    subsd   168(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    subsd   128(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 448(%rsp)

    /* component 2 */
    movsd   136(%rsp), %xmm0
    mulsd   256(%rsp), %xmm0
    movsd   128(%rsp), %xmm1
    mulsd   296(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    mulsd   128(%rsp), %xmm1
    movsd   216(%rsp), %xmm2
    subsd   176(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    subsd   128(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 456(%rsp)

    /* component 3 */
    movsd   136(%rsp), %xmm0
    mulsd   264(%rsp), %xmm0
    movsd   128(%rsp), %xmm1
    mulsd   304(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    mulsd   128(%rsp), %xmm1
    movsd   224(%rsp), %xmm2
    subsd   184(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    subsd   128(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 464(%rsp)

    /* component 4 */
    movsd   136(%rsp), %xmm0
    mulsd   272(%rsp), %xmm0
    movsd   128(%rsp), %xmm1
    mulsd   312(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    mulsd   128(%rsp), %xmm1
    movsd   232(%rsp), %xmm2
    subsd   192(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    movsd   136(%rsp), %xmm1
    subsd   128(%rsp), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, 472(%rsp)

    jmp     .Lstore_flux

.Lhlle_FL:
    movsd   240(%rsp), %xmm0
    movsd   %xmm0, 440(%rsp)
    movsd   248(%rsp), %xmm0
    movsd   %xmm0, 448(%rsp)
    movsd   256(%rsp), %xmm0
    movsd   %xmm0, 456(%rsp)
    movsd   264(%rsp), %xmm0
    movsd   %xmm0, 464(%rsp)
    movsd   272(%rsp), %xmm0
    movsd   %xmm0, 472(%rsp)
    jmp     .Lstore_flux

.Lhlle_FR:
    movsd   280(%rsp), %xmm0
    movsd   %xmm0, 440(%rsp)
    movsd   288(%rsp), %xmm0
    movsd   %xmm0, 448(%rsp)
    movsd   296(%rsp), %xmm0
    movsd   %xmm0, 456(%rsp)
    movsd   304(%rsp), %xmm0
    movsd   %xmm0, 464(%rsp)
    movsd   312(%rsp), %xmm0
    movsd   %xmm0, 472(%rsp)
    jmp     .Lstore_flux

    /* ================= HLLC ================= */
.Ldo_hllc:
    movsd   128(%rsp), %xmm0
    ucomisd %xmm14, %xmm0
    jae     .Lhllc_FL

    movsd   136(%rsp), %xmm0      /* SR */
    subsd   64(%rsp), %xmm0        /* A = SR - u_R */
    movsd   128(%rsp), %xmm1      /* SL */
    subsd   8(%rsp), %xmm1         /* B = SL - u_L */

    movsd   56(%rsp), %xmm2       /* rho_R */
    mulsd   64(%rsp), %xmm2         /* rho_R*u_R */
    mulsd   %xmm0, %xmm2             /* term1 */

    movsd   0(%rsp), %xmm3        /* rho_L */
    mulsd   8(%rsp), %xmm3          /* rho_L*u_L */
    mulsd   %xmm1, %xmm3             /* term2 */

    subsd   %xmm3, %xmm2
    addsd   32(%rsp), %xmm2
    subsd   88(%rsp), %xmm2        /* numerator */

    movsd   56(%rsp), %xmm4
    mulsd   %xmm0, %xmm4            /* denomR */
    movsd   0(%rsp), %xmm5
    mulsd   %xmm1, %xmm5             /* denomL */
    subsd   %xmm5, %xmm4             /* denom */

    divsd   %xmm4, %xmm2             /* qs */
    movsd   %xmm2, 320(%rsp)

    movsd   320(%rsp), %xmm6
    subsd   8(%rsp), %xmm6
    mulsd   %xmm5, %xmm6
    addsd   32(%rsp), %xmm6
    movsd   %xmm6, 328(%rsp)         /* ps */

    movsd   320(%rsp), %xmm0
    ucomisd %xmm14, %xmm0
    jae     .Lhllc_useL
    movsd   136(%rsp), %xmm0
    ucomisd %xmm14, %xmm0
    jae     .Lhllc_useR
    jmp     .Lhllc_FR

.Lhllc_useL:
    movsd   128(%rsp), %xmm0
    movsd   %xmm0, 336(%rsp)
    jmp     .Lhllc_finishL

.Lhllc_useR:
    movsd   136(%rsp), %xmm0
    movsd   %xmm0, 336(%rsp)
    jmp     .Lhllc_finishR

.Lhllc_finishL:
    movsd   336(%rsp), %xmm0
    subsd   320(%rsp), %xmm0
    movsd   %xmm0, 344(%rsp)          /* d */

    movsd   336(%rsp), %xmm1
    subsd   8(%rsp), %xmm1
    divsd   %xmm0, %xmm1              /* factor */

    movsd   0(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 400(%rsp)

    movsd   400(%rsp), %xmm2
    mulsd   320(%rsp), %xmm2
    movsd   %xmm2, 408(%rsp)

    movsd   0(%rsp), %xmm2
    mulsd   16(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 416(%rsp)

    movsd   0(%rsp), %xmm2
    mulsd   24(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 424(%rsp)

    movsd   144(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   328(%rsp), %xmm3
    mulsd   320(%rsp), %xmm3
    movsd   32(%rsp), %xmm4
    mulsd   8(%rsp), %xmm4
    subsd   %xmm4, %xmm3
    divsd   344(%rsp), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, 432(%rsp)

    movsd   400(%rsp), %xmm0
    subsd   160(%rsp), %xmm0
    mulsd   336(%rsp), %xmm0
    addsd   240(%rsp), %xmm0
    movsd   %xmm0, 440(%rsp)

    movsd   408(%rsp), %xmm0
    subsd   168(%rsp), %xmm0
    mulsd   336(%rsp), %xmm0
    addsd   248(%rsp), %xmm0
    movsd   %xmm0, 448(%rsp)

    movsd   416(%rsp), %xmm0
    subsd   176(%rsp), %xmm0
    mulsd   336(%rsp), %xmm0
    addsd   256(%rsp), %xmm0
    movsd   %xmm0, 456(%rsp)

    movsd   424(%rsp), %xmm0
    subsd   184(%rsp), %xmm0
    mulsd   336(%rsp), %xmm0
    addsd   264(%rsp), %xmm0
    movsd   %xmm0, 464(%rsp)

    movsd   432(%rsp), %xmm0
    subsd   192(%rsp), %xmm0
    mulsd   336(%rsp), %xmm0
    addsd   272(%rsp), %xmm0
    movsd   %xmm0, 472(%rsp)

    jmp     .Lstore_flux

.Lhllc_finishR:
    movsd   336(%rsp), %xmm0
    subsd   320(%rsp), %xmm0
    movsd   %xmm0, 344(%rsp)          /* d */

    movsd   336(%rsp), %xmm1
    subsd   64(%rsp), %xmm1
    divsd   %xmm0, %xmm1              /* factor */

    movsd   56(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 400(%rsp)

    movsd   400(%rsp), %xmm2
    mulsd   320(%rsp), %xmm2
    movsd   %xmm2, 408(%rsp)

    movsd   56(%rsp), %xmm2
    mulsd   72(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 416(%rsp)

    movsd   56(%rsp), %xmm2
    mulsd   80(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 424(%rsp)

    movsd   152(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   328(%rsp), %xmm3
    mulsd   320(%rsp), %xmm3
    movsd   88(%rsp), %xmm4
    mulsd   64(%rsp), %xmm4
    subsd   %xmm4, %xmm3
    divsd   344(%rsp), %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, 432(%rsp)

    movsd   400(%rsp), %xmm0
    subsd   200(%rsp), %xmm0
    mulsd   336(%rsp), %xmm0
    addsd   280(%rsp), %xmm0
    movsd   %xmm0, 440(%rsp)

    movsd   408(%rsp), %xmm0
    subsd   208(%rsp), %xmm0
    mulsd   336(%rsp), %xmm0
    addsd   288(%rsp), %xmm0
    movsd   %xmm0, 448(%rsp)

    movsd   416(%rsp), %xmm0
    subsd   216(%rsp), %xmm0
    mulsd   336(%rsp), %xmm0
    addsd   296(%rsp), %xmm0
    movsd   %xmm0, 456(%rsp)

    movsd   424(%rsp), %xmm0
    subsd   224(%rsp), %xmm0
    mulsd   336(%rsp), %xmm0
    addsd   304(%rsp), %xmm0
    movsd   %xmm0, 464(%rsp)

    movsd   432(%rsp), %xmm0
    subsd   232(%rsp), %xmm0
    mulsd   336(%rsp), %xmm0
    addsd   312(%rsp), %xmm0
    movsd   %xmm0, 472(%rsp)

    jmp     .Lstore_flux

.Lhllc_FL:
    movsd   240(%rsp), %xmm0
    movsd   %xmm0, 440(%rsp)
    movsd   248(%rsp), %xmm0
    movsd   %xmm0, 448(%rsp)
    movsd   256(%rsp), %xmm0
    movsd   %xmm0, 456(%rsp)
    movsd   264(%rsp), %xmm0
    movsd   %xmm0, 464(%rsp)
    movsd   272(%rsp), %xmm0
    movsd   %xmm0, 472(%rsp)
    jmp     .Lstore_flux

.Lhllc_FR:
    movsd   280(%rsp), %xmm0
    movsd   %xmm0, 440(%rsp)
    movsd   288(%rsp), %xmm0
    movsd   %xmm0, 448(%rsp)
    movsd   296(%rsp), %xmm0
    movsd   %xmm0, 456(%rsp)
    movsd   304(%rsp), %xmm0
    movsd   %xmm0, 464(%rsp)
    movsd   312(%rsp), %xmm0
    movsd   %xmm0, 472(%rsp)
    jmp     .Lstore_flux

.Lzero_flux:
    pxor    %xmm0, %xmm0
    movsd   %xmm0, 440(%rsp)
    movsd   %xmm0, 448(%rsp)
    movsd   %xmm0, 456(%rsp)
    movsd   %xmm0, 464(%rsp)
    movsd   %xmm0, 472(%rsp)

.Lstore_flux:
    movsd   440(%rsp), %xmm0
    movsd   %xmm0, 0(%r12)
    movsd   448(%rsp), %xmm0
    movsd   %xmm0, 8(%r12)
    movsd   456(%rsp), %xmm0
    movsd   %xmm0, 16(%r12)
    movsd   464(%rsp), %xmm0
    movsd   %xmm0, 24(%r12)
    movsd   472(%rsp), %xmm0
    movsd   %xmm0, 32(%r12)

    add     $56, %r10
    add     $56, %r11
    add     $40, %r12
    add     $8, %r13
    add     $8, %r14
    inc     %rbx
    jmp     .Lloop

.Ldone:
    add     $480, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size spark_riemann, . - spark_riemann
