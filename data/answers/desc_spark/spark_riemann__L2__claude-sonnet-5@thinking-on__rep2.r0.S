# spark_riemann: HLLC/HLLE Riemann solver with hybrid shock switch
# void spark_riemann(long n, const double *qm, const double *qp,
#                     const long *shock, long hybrid, double tiny,
#                     double *flux)
#
# SysV AMD64 argument classification:
#   integer-class args (n, qm, qp, shock, hybrid, flux) -> rdi, rsi, rdx, rcx, r8, r9
#   float-class args (tiny) -> xmm0

    .text
    .globl spark_riemann
    .type spark_riemann, @function
spark_riemann:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $336, %rsp
    movq    %rsp, %rbp          # rbp = scratch buffer base (336 bytes)

    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # qm
    movq    %rdx, %r14          # qp
    movq    %rcx, %r15          # shock
    movq    %r8,  %rbx          # hybrid
    movsd   %xmm0, %xmm15       # tiny  (kept resident for whole function)

    movq    %r12, %rax
    incq    %rax                # rax = n+1  (number of faces)

    movq    %r14, %r8           # r8  = qpL_ptr  = qp  + 56*f   (f=0)
    leaq    56(%r13), %r10      # r10 = qmR_ptr  = qm  + 56*(f+1)
    movq    %r15, %r11          # r11 = shockL_ptr = shock + 8*f
    # r9 already holds flux pointer = flux + 40*f  (f=0)

.Lloop_top:
    testq   %rax, %rax
    jz      .Lloop_end

    # ---- degenerate state check: (0<rho<tau) or (0<p<tau) on either side ----
    xorpd   %xmm1, %xmm1
    movsd   (%r8), %xmm0           # rho_L
    comisd  %xmm1, %xmm0
    jbe     .Lchk2
    comisd  %xmm15, %xmm0
    jb      .Lzeroflux
.Lchk2:
    movsd   (%r10), %xmm0          # rho_R
    comisd  %xmm1, %xmm0
    jbe     .Lchk3
    comisd  %xmm15, %xmm0
    jb      .Lzeroflux
.Lchk3:
    movsd   32(%r8), %xmm0         # p_L
    comisd  %xmm1, %xmm0
    jbe     .Lchk4
    comisd  %xmm15, %xmm0
    jb      .Lzeroflux
.Lchk4:
    movsd   32(%r10), %xmm0        # p_R
    comisd  %xmm1, %xmm0
    jbe     .Lmaincalc
    comisd  %xmm15, %xmm0
    jb      .Lzeroflux

.Lmaincalc:
    # ---- c_L, c_R ----
    movsd   40(%r8), %xmm0
    mulsd   32(%r8), %xmm0
    divsd   (%r8), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 0(%rbp)         # c_L

    movsd   40(%r10), %xmm0
    mulsd   32(%r10), %xmm0
    divsd   (%r10), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, 8(%rbp)         # c_R

    # ---- S_L, S_R ----
    movsd   8(%r8), %xmm0
    subsd   0(%rbp), %xmm0
    movsd   8(%r10), %xmm2
    subsd   8(%rbp), %xmm2
    minsd   %xmm2, %xmm0
    movsd   %xmm0, 16(%rbp)        # S_L

    movsd   8(%r8), %xmm0
    addsd   0(%rbp), %xmm0
    movsd   8(%r10), %xmm2
    addsd   8(%rbp), %xmm2
    maxsd   %xmm2, %xmm0
    movsd   %xmm0, 24(%rbp)        # S_R

    # ---- E_L ----
    movsd   8(%r8), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%r8), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    movsd   24(%r8), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    mulsd   (%r8), %xmm0
    mulsd   .Lconst_half(%rip), %xmm0
    addsd   48(%r8), %xmm0
    movsd   %xmm0, 32(%rbp)        # E_L

    # ---- E_R ----
    movsd   8(%r10), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%r10), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    movsd   24(%r10), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    mulsd   (%r10), %xmm0
    mulsd   .Lconst_half(%rip), %xmm0
    addsd   48(%r10), %xmm0
    movsd   %xmm0, 40(%rbp)        # E_R

    # ---- N_R, N_L ----
    movsd   24(%rbp), %xmm0
    subsd   8(%r10), %xmm0
    movsd   %xmm0, 72(%rbp)        # N_R

    movsd   16(%rbp), %xmm1
    subsd   8(%r8), %xmm1
    movsd   %xmm1, 64(%rbp)        # N_L

    # ---- q* ----
    movsd   (%r10), %xmm2
    mulsd   8(%r10), %xmm2
    mulsd   %xmm0, %xmm2           # term1 = rho_R*u_R*N_R
    movsd   (%r8), %xmm3
    mulsd   8(%r8), %xmm3
    mulsd   %xmm1, %xmm3           # term2 = rho_L*u_L*N_L
    subsd   %xmm3, %xmm2
    addsd   32(%r8), %xmm2
    subsd   32(%r10), %xmm2        # numerator

    movsd   (%r10), %xmm4
    mulsd   %xmm0, %xmm4            # rho_R*N_R
    movsd   (%r8), %xmm5
    mulsd   %xmm1, %xmm5            # rho_L*N_L
    subsd   %xmm5, %xmm4            # denom

    divsd   %xmm4, %xmm2
    movsd   %xmm2, 48(%rbp)         # q*

    # ---- D_L, D_R ----
    movsd   16(%rbp), %xmm0
    subsd   48(%rbp), %xmm0
    movsd   %xmm0, 80(%rbp)         # D_L

    movsd   24(%rbp), %xmm0
    subsd   48(%rbp), %xmm0
    movsd   %xmm0, 88(%rbp)         # D_R

    # ---- p* ----
    movsd   48(%rbp), %xmm0
    subsd   8(%r8), %xmm0
    mulsd   64(%rbp), %xmm0
    mulsd   (%r8), %xmm0
    addsd   32(%r8), %xmm0
    movsd   %xmm0, 56(%rbp)         # p*

    # ---- U_L ----
    movsd   (%r8), %xmm0
    movsd   %xmm0, 96(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   8(%r8), %xmm1
    movsd   %xmm1, 104(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   16(%r8), %xmm1
    movsd   %xmm1, 112(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   24(%r8), %xmm1
    movsd   %xmm1, 120(%rbp)
    movsd   32(%rbp), %xmm1
    movsd   %xmm1, 128(%rbp)

    # ---- U_R ----
    movsd   (%r10), %xmm0
    movsd   %xmm0, 136(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   8(%r10), %xmm1
    movsd   %xmm1, 144(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   16(%r10), %xmm1
    movsd   %xmm1, 152(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   24(%r10), %xmm1
    movsd   %xmm1, 160(%rbp)
    movsd   40(%rbp), %xmm1
    movsd   %xmm1, 168(%rbp)

    # ---- F_L ----
    movsd   104(%rbp), %xmm0
    movsd   %xmm0, 176(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   8(%r8), %xmm1
    addsd   32(%r8), %xmm1
    movsd   %xmm1, 184(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   16(%r8), %xmm1
    movsd   %xmm1, 192(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   24(%r8), %xmm1
    movsd   %xmm1, 200(%rbp)
    movsd   32(%rbp), %xmm1
    addsd   32(%r8), %xmm1
    mulsd   8(%r8), %xmm1
    movsd   %xmm1, 208(%rbp)

    # ---- F_R ----
    movsd   144(%rbp), %xmm0
    movsd   %xmm0, 216(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   8(%r10), %xmm1
    addsd   32(%r10), %xmm1
    movsd   %xmm1, 224(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   16(%r10), %xmm1
    movsd   %xmm1, 232(%rbp)
    movsd   %xmm0, %xmm1
    mulsd   24(%r10), %xmm1
    movsd   %xmm1, 240(%rbp)
    movsd   40(%rbp), %xmm1
    addsd   32(%r10), %xmm1
    mulsd   8(%r10), %xmm1
    movsd   %xmm1, 248(%rbp)

    # ---- U*_L ----
    movsd   (%r8), %xmm0
    mulsd   64(%rbp), %xmm0
    divsd   80(%rbp), %xmm0
    movsd   %xmm0, 256(%rbp)

    movsd   %xmm0, %xmm1
    mulsd   48(%rbp), %xmm1
    movsd   %xmm1, 264(%rbp)

    movsd   16(%r8), %xmm1
    mulsd   64(%rbp), %xmm1
    mulsd   (%r8), %xmm1
    divsd   80(%rbp), %xmm1
    movsd   %xmm1, 272(%rbp)

    movsd   24(%r8), %xmm1
    mulsd   64(%rbp), %xmm1
    mulsd   (%r8), %xmm1
    divsd   80(%rbp), %xmm1
    movsd   %xmm1, 280(%rbp)

    movsd   32(%rbp), %xmm1
    mulsd   64(%rbp), %xmm1
    movsd   56(%rbp), %xmm2
    mulsd   48(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   32(%r8), %xmm2
    mulsd   8(%r8), %xmm2
    subsd   %xmm2, %xmm1
    divsd   80(%rbp), %xmm1
    movsd   %xmm1, 288(%rbp)

    # ---- U*_R ----
    movsd   (%r10), %xmm0
    mulsd   72(%rbp), %xmm0
    divsd   88(%rbp), %xmm0
    movsd   %xmm0, 296(%rbp)

    movsd   %xmm0, %xmm1
    mulsd   48(%rbp), %xmm1
    movsd   %xmm1, 304(%rbp)

    movsd   16(%r10), %xmm1
    mulsd   72(%rbp), %xmm1
    mulsd   (%r10), %xmm1
    divsd   88(%rbp), %xmm1
    movsd   %xmm1, 312(%rbp)

    movsd   24(%r10), %xmm1
    mulsd   72(%rbp), %xmm1
    mulsd   (%r10), %xmm1
    divsd   88(%rbp), %xmm1
    movsd   %xmm1, 320(%rbp)

    movsd   40(%rbp), %xmm1
    mulsd   72(%rbp), %xmm1
    movsd   56(%rbp), %xmm2
    mulsd   48(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   32(%r10), %xmm2
    mulsd   8(%r10), %xmm2
    subsd   %xmm2, %xmm1
    divsd   88(%rbp), %xmm1
    movsd   %xmm1, 328(%rbp)

    # ---- choose HLLC or HLLE ----
    testq   %rbx, %rbx
    jz      .LdoHLLC
    movq    (%r11), %rcx
    orq     8(%r11), %rcx
    jz      .LdoHLLC
    jmp     .LdoHLLE

.LdoHLLC:
    movsd   16(%rbp), %xmm0         # S_L
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lhllc_FL
    movsd   48(%rbp), %xmm2         # q*
    comisd  %xmm1, %xmm2
    jae     .Lhllc_case2
    movsd   24(%rbp), %xmm3         # S_R
    comisd  %xmm1, %xmm3
    jae     .Lhllc_case3
    jmp     .Lhllc_FR

.Lhllc_FL:
    movsd   176(%rbp), %xmm0
    movsd   %xmm0, (%r9)
    movsd   184(%rbp), %xmm0
    movsd   %xmm0, 8(%r9)
    movsd   192(%rbp), %xmm0
    movsd   %xmm0, 16(%r9)
    movsd   200(%rbp), %xmm0
    movsd   %xmm0, 24(%r9)
    movsd   208(%rbp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext

.Lhllc_case2:
    movsd   256(%rbp), %xmm4
    subsd   96(%rbp), %xmm4
    mulsd   %xmm0, %xmm4
    addsd   176(%rbp), %xmm4
    movsd   %xmm4, (%r9)

    movsd   264(%rbp), %xmm4
    subsd   104(%rbp), %xmm4
    mulsd   %xmm0, %xmm4
    addsd   184(%rbp), %xmm4
    movsd   %xmm4, 8(%r9)

    movsd   272(%rbp), %xmm4
    subsd   112(%rbp), %xmm4
    mulsd   %xmm0, %xmm4
    addsd   192(%rbp), %xmm4
    movsd   %xmm4, 16(%r9)

    movsd   280(%rbp), %xmm4
    subsd   120(%rbp), %xmm4
    mulsd   %xmm0, %xmm4
    addsd   200(%rbp), %xmm4
    movsd   %xmm4, 24(%r9)

    movsd   288(%rbp), %xmm4
    subsd   128(%rbp), %xmm4
    mulsd   %xmm0, %xmm4
    addsd   208(%rbp), %xmm4
    movsd   %xmm4, 32(%r9)
    jmp     .Lnext

.Lhllc_case3:
    movsd   296(%rbp), %xmm4
    subsd   136(%rbp), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   216(%rbp), %xmm4
    movsd   %xmm4, (%r9)

    movsd   304(%rbp), %xmm4
    subsd   144(%rbp), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   224(%rbp), %xmm4
    movsd   %xmm4, 8(%r9)

    movsd   312(%rbp), %xmm4
    subsd   152(%rbp), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   232(%rbp), %xmm4
    movsd   %xmm4, 16(%r9)

    movsd   320(%rbp), %xmm4
    subsd   160(%rbp), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   240(%rbp), %xmm4
    movsd   %xmm4, 24(%r9)

    movsd   328(%rbp), %xmm4
    subsd   168(%rbp), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   248(%rbp), %xmm4
    movsd   %xmm4, 32(%r9)
    jmp     .Lnext

.Lhllc_FR:
    movsd   216(%rbp), %xmm0
    movsd   %xmm0, (%r9)
    movsd   224(%rbp), %xmm0
    movsd   %xmm0, 8(%r9)
    movsd   232(%rbp), %xmm0
    movsd   %xmm0, 16(%r9)
    movsd   240(%rbp), %xmm0
    movsd   %xmm0, 24(%r9)
    movsd   248(%rbp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext

.LdoHLLE:
    movsd   16(%rbp), %xmm0          # S_L
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lhlle_FL
    movsd   24(%rbp), %xmm2          # S_R
    comisd  %xmm1, %xmm2
    jb      .Lhlle_FR

    movsd   %xmm2, %xmm3
    subsd   %xmm0, %xmm3             # S_R - S_L
    movsd   %xmm2, %xmm4
    mulsd   %xmm0, %xmm4             # S_R*S_L

    movsd   176(%rbp), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   216(%rbp), %xmm6
    mulsd   %xmm0, %xmm6
    subsd   %xmm6, %xmm5
    movsd   136(%rbp), %xmm7
    subsd   96(%rbp), %xmm7
    mulsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm5
    divsd   %xmm3, %xmm5
    movsd   %xmm5, (%r9)

    movsd   184(%rbp), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   224(%rbp), %xmm6
    mulsd   %xmm0, %xmm6
    subsd   %xmm6, %xmm5
    movsd   144(%rbp), %xmm7
    subsd   104(%rbp), %xmm7
    mulsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm5
    divsd   %xmm3, %xmm5
    movsd   %xmm5, 8(%r9)

    movsd   192(%rbp), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   232(%rbp), %xmm6
    mulsd   %xmm0, %xmm6
    subsd   %xmm6, %xmm5
    movsd   152(%rbp), %xmm7
    subsd   112(%rbp), %xmm7
    mulsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm5
    divsd   %xmm3, %xmm5
    movsd   %xmm5, 16(%r9)

    movsd   200(%rbp), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   240(%rbp), %xmm6
    mulsd   %xmm0, %xmm6
    subsd   %xmm6, %xmm5
    movsd   160(%rbp), %xmm7
    subsd   120(%rbp), %xmm7
    mulsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm5
    divsd   %xmm3, %xmm5
    movsd   %xmm5, 24(%r9)

    movsd   208(%rbp), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   248(%rbp), %xmm6
    mulsd   %xmm0, %xmm6
    subsd   %xmm6, %xmm5
    movsd   168(%rbp), %xmm7
    subsd   128(%rbp), %xmm7
    mulsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm5
    divsd   %xmm3, %xmm5
    movsd   %xmm5, 32(%r9)

    jmp     .Lnext

.Lhlle_FL:
    movsd   176(%rbp), %xmm0
    movsd   %xmm0, (%r9)
    movsd   184(%rbp), %xmm0
    movsd   %xmm0, 8(%r9)
    movsd   192(%rbp), %xmm0
    movsd   %xmm0, 16(%r9)
    movsd   200(%rbp), %xmm0
    movsd   %xmm0, 24(%r9)
    movsd   208(%rbp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext

.Lhlle_FR:
    movsd   216(%rbp), %xmm0
    movsd   %xmm0, (%r9)
    movsd   224(%rbp), %xmm0
    movsd   %xmm0, 8(%r9)
    movsd   232(%rbp), %xmm0
    movsd   %xmm0, 16(%r9)
    movsd   240(%rbp), %xmm0
    movsd   %xmm0, 24(%r9)
    movsd   248(%rbp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext

.Lzeroflux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r9)
    movsd   %xmm0, 8(%r9)
    movsd   %xmm0, 16(%r9)
    movsd   %xmm0, 24(%r9)
    movsd   %xmm0, 32(%r9)

.Lnext:
    addq    $56, %r8
    addq    $56, %r10
    addq    $8, %r11
    addq    $40, %r9
    decq    %rax
    jmp     .Lloop_top

.Lloop_end:
    addq    $336, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.Lconst_half:
    .double 0.5
