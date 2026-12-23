# spark_riemann: HLLC/HLLE Riemann solver with hybrid switch
# void spark_riemann(long n, const double *qm, const double *qp,
#                     const long *shock, long hybrid, double tiny,
#                     double *flux)
#
# Arguments (SysV x86-64):
#   rdi = n
#   rsi = qm
#   rdx = qp
#   rcx = shock
#   r8  = hybrid
#   xmm0 = tiny
#   r9  = flux

    .section .rodata
    .align 8
half:
    .double 0.5

    .section .text
    .globl spark_riemann
spark_riemann:
    sub     $448, %rsp
    movsd   %xmm0, %xmm15          # keep tiny in xmm15

    lea     56(%rsi), %r10         # Rptr = qm + 56  (R state for f=0)
    mov     %rcx, %r11             # shockLptr = shock (for f=0)
    # rdx already points at qp (Lptr for f=0)
    # r9 already points at flux output
    inc     %rdi                   # number of faces = n+1

.Lloop:
    # ---- load L fields ----
    movsd   0(%rdx), %xmm0
    movsd   %xmm0, 0(%rsp)
    movsd   8(%rdx), %xmm0
    movsd   %xmm0, 8(%rsp)
    movsd   16(%rdx), %xmm0
    movsd   %xmm0, 16(%rsp)
    movsd   24(%rdx), %xmm0
    movsd   %xmm0, 24(%rsp)
    movsd   32(%rdx), %xmm0
    movsd   %xmm0, 32(%rsp)
    movsd   40(%rdx), %xmm0
    movsd   %xmm0, 40(%rsp)
    movsd   48(%rdx), %xmm0
    movsd   %xmm0, 48(%rsp)

    # ---- load R fields ----
    movsd   0(%r10), %xmm0
    movsd   %xmm0, 56(%rsp)
    movsd   8(%r10), %xmm0
    movsd   %xmm0, 64(%rsp)
    movsd   16(%r10), %xmm0
    movsd   %xmm0, 72(%rsp)
    movsd   24(%r10), %xmm0
    movsd   %xmm0, 80(%rsp)
    movsd   32(%r10), %xmm0
    movsd   %xmm0, 88(%rsp)
    movsd   40(%r10), %xmm0
    movsd   %xmm0, 96(%rsp)
    movsd   48(%r10), %xmm0
    movsd   %xmm0, 104(%rsp)

    # ---- validity checks ----
    pxor    %xmm1, %xmm1
    movsd   0(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     .LchkpL
    ucomisd %xmm15, %xmm0
    jae     .LchkpL
    jmp     .Lzeroflux
.LchkpL:
    movsd   32(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     .LchkrhoR
    ucomisd %xmm15, %xmm0
    jae     .LchkrhoR
    jmp     .Lzeroflux
.LchkrhoR:
    movsd   56(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     .LchkpR
    ucomisd %xmm15, %xmm0
    jae     .LchkpR
    jmp     .Lzeroflux
.LchkpR:
    movsd   88(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     .Lvalid
    ucomisd %xmm15, %xmm0
    jae     .Lvalid
    jmp     .Lzeroflux

.Lvalid:
    # c_L, c_R
    movsd   40(%rsp), %xmm2
    mulsd   32(%rsp), %xmm2
    divsd   0(%rsp), %xmm2
    sqrtsd  %xmm2, %xmm2

    movsd   96(%rsp), %xmm3
    mulsd   88(%rsp), %xmm3
    divsd   56(%rsp), %xmm3
    sqrtsd  %xmm3, %xmm3

    # S_L
    movsd   8(%rsp), %xmm4
    subsd   %xmm2, %xmm4
    movsd   64(%rsp), %xmm5
    subsd   %xmm3, %xmm5
    minsd   %xmm5, %xmm4
    movsd   %xmm4, 112(%rsp)

    # S_R
    movsd   8(%rsp), %xmm4
    addsd   %xmm2, %xmm4
    movsd   64(%rsp), %xmm5
    addsd   %xmm3, %xmm5
    maxsd   %xmm5, %xmm4
    movsd   %xmm4, 120(%rsp)

    # E_L
    movsd   8(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   0(%rsp), %xmm0
    mulsd   half(%rip), %xmm0
    addsd   48(%rsp), %xmm0
    movsd   %xmm0, 176(%rsp)

    # E_R
    movsd   64(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   72(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   80(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   56(%rsp), %xmm0
    mulsd   half(%rip), %xmm0
    addsd   104(%rsp), %xmm0
    movsd   %xmm0, 184(%rsp)

    # U_L
    movsd   0(%rsp), %xmm0
    movsd   %xmm0, 192(%rsp)
    movsd   8(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 200(%rsp)
    movsd   16(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 208(%rsp)
    movsd   24(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 216(%rsp)
    movsd   176(%rsp), %xmm1
    movsd   %xmm1, 224(%rsp)

    # U_R
    movsd   56(%rsp), %xmm0
    movsd   %xmm0, 232(%rsp)
    movsd   64(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 240(%rsp)
    movsd   72(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 248(%rsp)
    movsd   80(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 256(%rsp)
    movsd   184(%rsp), %xmm1
    movsd   %xmm1, 264(%rsp)

    # F_L
    movsd   200(%rsp), %xmm0
    movsd   %xmm0, 272(%rsp)
    movsd   8(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   32(%rsp), %xmm1
    movsd   %xmm1, 280(%rsp)
    movsd   16(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 288(%rsp)
    movsd   24(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 296(%rsp)
    movsd   176(%rsp), %xmm1
    addsd   32(%rsp), %xmm1
    mulsd   8(%rsp), %xmm1
    movsd   %xmm1, 304(%rsp)

    # F_R
    movsd   240(%rsp), %xmm0
    movsd   %xmm0, 312(%rsp)
    movsd   64(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   88(%rsp), %xmm1
    movsd   %xmm1, 320(%rsp)
    movsd   72(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 328(%rsp)
    movsd   80(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 336(%rsp)
    movsd   184(%rsp), %xmm1
    addsd   88(%rsp), %xmm1
    mulsd   64(%rsp), %xmm1
    movsd   %xmm1, 344(%rsp)

    # N_L, N_R
    movsd   112(%rsp), %xmm0
    subsd   8(%rsp), %xmm0
    movsd   %xmm0, 144(%rsp)

    movsd   120(%rsp), %xmm0
    subsd   64(%rsp), %xmm0
    movsd   %xmm0, 152(%rsp)

    # q*
    movsd   240(%rsp), %xmm0
    mulsd   152(%rsp), %xmm0
    movsd   200(%rsp), %xmm1
    mulsd   144(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    addsd   32(%rsp), %xmm0
    subsd   88(%rsp), %xmm0

    movsd   56(%rsp), %xmm1
    mulsd   152(%rsp), %xmm1
    movsd   0(%rsp), %xmm2
    mulsd   144(%rsp), %xmm2
    subsd   %xmm2, %xmm1

    divsd   %xmm1, %xmm0
    movsd   %xmm0, 128(%rsp)

    # p*
    movsd   0(%rsp), %xmm1
    mulsd   144(%rsp), %xmm1
    movsd   128(%rsp), %xmm2
    subsd   8(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   32(%rsp), %xmm1
    movsd   %xmm1, 136(%rsp)

    # D_L, D_R
    movsd   112(%rsp), %xmm0
    subsd   128(%rsp), %xmm0
    movsd   %xmm0, 160(%rsp)

    movsd   120(%rsp), %xmm0
    subsd   128(%rsp), %xmm0
    movsd   %xmm0, 168(%rsp)

    # Ustar_L
    movsd   0(%rsp), %xmm0
    mulsd   144(%rsp), %xmm0
    divsd   160(%rsp), %xmm0
    movsd   %xmm0, 352(%rsp)
    movsd   128(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 360(%rsp)

    movsd   0(%rsp), %xmm1
    mulsd   16(%rsp), %xmm1
    mulsd   144(%rsp), %xmm1
    divsd   160(%rsp), %xmm1
    movsd   %xmm1, 368(%rsp)

    movsd   0(%rsp), %xmm1
    mulsd   24(%rsp), %xmm1
    mulsd   144(%rsp), %xmm1
    divsd   160(%rsp), %xmm1
    movsd   %xmm1, 376(%rsp)

    movsd   176(%rsp), %xmm1
    mulsd   144(%rsp), %xmm1
    movsd   136(%rsp), %xmm2
    mulsd   128(%rsp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   32(%rsp), %xmm2
    mulsd   8(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   160(%rsp), %xmm1
    movsd   %xmm1, 384(%rsp)

    # Ustar_R
    movsd   56(%rsp), %xmm0
    mulsd   152(%rsp), %xmm0
    divsd   168(%rsp), %xmm0
    movsd   %xmm0, 392(%rsp)
    movsd   128(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 400(%rsp)

    movsd   56(%rsp), %xmm1
    mulsd   72(%rsp), %xmm1
    mulsd   152(%rsp), %xmm1
    divsd   168(%rsp), %xmm1
    movsd   %xmm1, 408(%rsp)

    movsd   56(%rsp), %xmm1
    mulsd   80(%rsp), %xmm1
    mulsd   152(%rsp), %xmm1
    divsd   168(%rsp), %xmm1
    movsd   %xmm1, 416(%rsp)

    movsd   184(%rsp), %xmm1
    mulsd   152(%rsp), %xmm1
    movsd   136(%rsp), %xmm2
    mulsd   128(%rsp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   88(%rsp), %xmm2
    mulsd   64(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   168(%rsp), %xmm1
    movsd   %xmm1, 424(%rsp)

    # ---- choose HLLC vs HLLE ----
    test    %r8, %r8
    jz      .Ldo_hllc
    movq    (%r11), %rax
    orq     8(%r11), %rax
    test    %rax, %rax
    jz      .Ldo_hllc
    jmp     .Ldo_hlle

.Ldo_hllc:
    pxor    %xmm1, %xmm1
    movsd   112(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jae     .Lhllc_FL
    movsd   128(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jae     .Lhllc_starL
    movsd   120(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jae     .Lhllc_starR
    jmp     .Lhllc_FR

.Lhllc_FL:
    movsd   272(%rsp), %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   280(%rsp), %xmm0
    movsd   %xmm0, 8(%r9)
    movsd   288(%rsp), %xmm0
    movsd   %xmm0, 16(%r9)
    movsd   296(%rsp), %xmm0
    movsd   %xmm0, 24(%r9)
    movsd   304(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext

.Lhllc_FR:
    movsd   312(%rsp), %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   320(%rsp), %xmm0
    movsd   %xmm0, 8(%r9)
    movsd   328(%rsp), %xmm0
    movsd   %xmm0, 16(%r9)
    movsd   336(%rsp), %xmm0
    movsd   %xmm0, 24(%r9)
    movsd   344(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext

.Lhllc_starL:
    movsd   112(%rsp), %xmm3
    movsd   352(%rsp), %xmm0
    subsd   192(%rsp), %xmm0
    mulsd   %xmm3, %xmm0
    addsd   272(%rsp), %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   360(%rsp), %xmm0
    subsd   200(%rsp), %xmm0
    mulsd   %xmm3, %xmm0
    addsd   280(%rsp), %xmm0
    movsd   %xmm0, 8(%r9)
    movsd   368(%rsp), %xmm0
    subsd   208(%rsp), %xmm0
    mulsd   %xmm3, %xmm0
    addsd   288(%rsp), %xmm0
    movsd   %xmm0, 16(%r9)
    movsd   376(%rsp), %xmm0
    subsd   216(%rsp), %xmm0
    mulsd   %xmm3, %xmm0
    addsd   296(%rsp), %xmm0
    movsd   %xmm0, 24(%r9)
    movsd   384(%rsp), %xmm0
    subsd   224(%rsp), %xmm0
    mulsd   %xmm3, %xmm0
    addsd   304(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext

.Lhllc_starR:
    movsd   120(%rsp), %xmm3
    movsd   392(%rsp), %xmm0
    subsd   232(%rsp), %xmm0
    mulsd   %xmm3, %xmm0
    addsd   312(%rsp), %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   400(%rsp), %xmm0
    subsd   240(%rsp), %xmm0
    mulsd   %xmm3, %xmm0
    addsd   320(%rsp), %xmm0
    movsd   %xmm0, 8(%r9)
    movsd   408(%rsp), %xmm0
    subsd   248(%rsp), %xmm0
    mulsd   %xmm3, %xmm0
    addsd   328(%rsp), %xmm0
    movsd   %xmm0, 16(%r9)
    movsd   416(%rsp), %xmm0
    subsd   256(%rsp), %xmm0
    mulsd   %xmm3, %xmm0
    addsd   336(%rsp), %xmm0
    movsd   %xmm0, 24(%r9)
    movsd   424(%rsp), %xmm0
    subsd   264(%rsp), %xmm0
    mulsd   %xmm3, %xmm0
    addsd   344(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext

.Ldo_hlle:
    pxor    %xmm1, %xmm1
    movsd   112(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    ja      .Lhlle_FL
    movsd   120(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb      .Lhlle_FR
    # mixed case
    movsd   120(%rsp), %xmm5
    movsd   112(%rsp), %xmm6
    movsd   %xmm5, %xmm7
    subsd   %xmm6, %xmm7
    movsd   %xmm5, %xmm4
    mulsd   %xmm6, %xmm4
    xor     %eax, %eax
.Lhlle_mix:
    movsd   272(%rsp,%rax,8), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   312(%rsp,%rax,8), %xmm2
    mulsd   %xmm6, %xmm2
    subsd   %xmm2, %xmm0
    movsd   232(%rsp,%rax,8), %xmm2
    subsd   192(%rsp,%rax,8), %xmm2
    mulsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, (%r9,%rax,8)
    inc     %rax
    cmp     $5, %rax
    jl      .Lhlle_mix
    jmp     .Lnext

.Lhlle_FL:
    movsd   272(%rsp), %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   280(%rsp), %xmm0
    movsd   %xmm0, 8(%r9)
    movsd   288(%rsp), %xmm0
    movsd   %xmm0, 16(%r9)
    movsd   296(%rsp), %xmm0
    movsd   %xmm0, 24(%r9)
    movsd   304(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext

.Lhlle_FR:
    movsd   312(%rsp), %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   320(%rsp), %xmm0
    movsd   %xmm0, 8(%r9)
    movsd   328(%rsp), %xmm0
    movsd   %xmm0, 16(%r9)
    movsd   336(%rsp), %xmm0
    movsd   %xmm0, 24(%r9)
    movsd   344(%rsp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext

.Lzeroflux:
    pxor    %xmm0, %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   %xmm0, 8(%r9)
    movsd   %xmm0, 16(%r9)
    movsd   %xmm0, 24(%r9)
    movsd   %xmm0, 32(%r9)

.Lnext:
    add     $56, %rdx
    add     $56, %r10
    add     $8, %r11
    add     $40, %r9
    dec     %rdi
    jnz     .Lloop

    add     $448, %rsp
    ret
