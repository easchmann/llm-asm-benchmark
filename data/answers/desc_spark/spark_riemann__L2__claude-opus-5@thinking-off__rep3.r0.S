    .text
    .globl spark_riemann
    .type spark_riemann, @function

# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny,
#                    double *flux)
# rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux

spark_riemann:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $208, %rsp

    #  Frame (offsets from rsp):
    #    0.. 39 : UL[5]
    #   40.. 79 : UR[5]
    #   80..119 : FL[5]
    #  120..159 : FR[5]
    #  160      : tiny
    #  168      : hybrid
    #  176      : n
    #  184      : SL save
    #  192      : SR save

    movsd   %xmm0, 160(%rsp)
    mov     %r8, 168(%rsp)
    mov     %rdi, 176(%rsp)

    mov     %rdx, %r12              # qp + 7*f  (left state of face f)
    lea     56(%rsi), %r13          # qm + 7*(f+1) (right state of face f)
    mov     %r9, %r14               # flux + 5*f
    mov     %rcx, %r15              # shock
    xor     %rbx, %rbx              # f = 0

.Lface:
    movsd   0(%r12), %xmm8          # rhoL
    movsd   32(%r12), %xmm10        # pL
    movsd   0(%r13), %xmm12         # rhoR
    movsd   32(%r13), %xmm14        # pR

    # --- tiny test: bad if any of rhoL,pL,rhoR,pR < tiny (all are > 0) ---
    movsd   160(%rsp), %xmm7
    xor     %eax, %eax
    movapd  %xmm8, %xmm0
    cmpltsd %xmm7, %xmm0
    movmskpd %xmm0, %edx
    or      %edx, %eax
    movapd  %xmm10, %xmm0
    cmpltsd %xmm7, %xmm0
    movmskpd %xmm0, %edx
    or      %edx, %eax
    movapd  %xmm12, %xmm0
    cmpltsd %xmm7, %xmm0
    movmskpd %xmm0, %edx
    or      %edx, %eax
    movapd  %xmm14, %xmm0
    cmpltsd %xmm7, %xmm0
    movmskpd %xmm0, %edx
    or      %edx, %eax
    test    $1, %eax
    jnz     .Lzero

    # --- sound speeds ---
    movsd   40(%r12), %xmm11
    mulsd   %xmm10, %xmm11
    divsd   %xmm8, %xmm11
    sqrtsd  %xmm11, %xmm11          # cL
    movsd   40(%r13), %xmm15
    mulsd   %xmm14, %xmm15
    divsd   %xmm12, %xmm15
    sqrtsd  %xmm15, %xmm15          # cR

    movsd   8(%r12), %xmm9          # uL
    movsd   8(%r13), %xmm13         # uR

    movapd  %xmm9, %xmm1
    subsd   %xmm11, %xmm1
    movapd  %xmm13, %xmm0
    subsd   %xmm15, %xmm0
    minsd   %xmm0, %xmm1            # SL

    movapd  %xmm9, %xmm2
    addsd   %xmm11, %xmm2
    movapd  %xmm13, %xmm0
    addsd   %xmm15, %xmm0
    maxsd   %xmm0, %xmm2            # SR

    # --- left conserved / flux ---
    movsd   16(%r12), %xmm3         # vL
    movsd   24(%r12), %xmm4         # wL

    movapd  %xmm9, %xmm5
    mulsd   %xmm5, %xmm5
    movapd  %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm4, %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm8, %xmm5
    mulsd   .LChalf(%rip), %xmm5
    addsd   48(%r12), %xmm5
    movapd  %xmm5, %xmm11           # EL

    movsd   %xmm8, 0(%rsp)
    movapd  %xmm8, %xmm7
    mulsd   %xmm9, %xmm7            # rhoL*uL
    movsd   %xmm7, 8(%rsp)
    movapd  %xmm8, %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, 16(%rsp)
    movapd  %xmm8, %xmm0
    mulsd   %xmm4, %xmm0
    movsd   %xmm0, 24(%rsp)
    movsd   %xmm11, 32(%rsp)

    movsd   %xmm7, 80(%rsp)
    movapd  %xmm7, %xmm0
    mulsd   %xmm9, %xmm0
    addsd   %xmm10, %xmm0
    movsd   %xmm0, 88(%rsp)
    movapd  %xmm7, %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, 96(%rsp)
    movapd  %xmm7, %xmm0
    mulsd   %xmm4, %xmm0
    movsd   %xmm0, 104(%rsp)
    movapd  %xmm11, %xmm0
    addsd   %xmm10, %xmm0
    mulsd   %xmm9, %xmm0
    movsd   %xmm0, 112(%rsp)

    # --- right conserved / flux ---
    movsd   16(%r13), %xmm3         # vR
    movsd   24(%r13), %xmm4         # wR

    movapd  %xmm13, %xmm5
    mulsd   %xmm5, %xmm5
    movapd  %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm4, %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm12, %xmm5
    mulsd   .LChalf(%rip), %xmm5
    addsd   48(%r13), %xmm5
    movapd  %xmm5, %xmm15           # ER

    movsd   %xmm12, 40(%rsp)
    movapd  %xmm12, %xmm7
    mulsd   %xmm13, %xmm7           # rhoR*uR
    movsd   %xmm7, 48(%rsp)
    movapd  %xmm12, %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, 56(%rsp)
    movapd  %xmm12, %xmm0
    mulsd   %xmm4, %xmm0
    movsd   %xmm0, 64(%rsp)
    movsd   %xmm15, 72(%rsp)

    movsd   %xmm7, 120(%rsp)
    movapd  %xmm7, %xmm0
    mulsd   %xmm13, %xmm0
    addsd   %xmm14, %xmm0
    movsd   %xmm0, 128(%rsp)
    movapd  %xmm7, %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, 136(%rsp)
    movapd  %xmm7, %xmm0
    mulsd   %xmm4, %xmm0
    movsd   %xmm0, 144(%rsp)
    movapd  %xmm15, %xmm0
    addsd   %xmm14, %xmm0
    mulsd   %xmm13, %xmm0
    movsd   %xmm0, 152(%rsp)

    # --- scheme selection ---
    cmpq    $0, 168(%rsp)
    je      .Lhllc
    mov     (%r15,%rbx,8), %rax     # shock of cell f-1
    or      8(%r15,%rbx,8), %rax    # shock of cell f
    jnz     .Lhlle

# ------------------------- HLLC -------------------------
.Lhllc:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm1
    jae     .Lout_FL                # SL >= 0

    movapd  %xmm1, %xmm5
    subsd   %xmm9, %xmm5            # NL = SL - uL
    movapd  %xmm2, %xmm6
    subsd   %xmm13, %xmm6           # NR = SR - uR

    # qstar
    movapd  %xmm12, %xmm0
    mulsd   %xmm13, %xmm0
    mulsd   %xmm6, %xmm0            # rhoR*uR*NR
    movapd  %xmm8, %xmm3
    mulsd   %xmm9, %xmm3
    mulsd   %xmm5, %xmm3            # rhoL*uL*NL
    subsd   %xmm3, %xmm0
    addsd   %xmm10, %xmm0
    subsd   %xmm14, %xmm0
    movapd  %xmm12, %xmm3
    mulsd   %xmm6, %xmm3            # rhoR*NR
    movapd  %xmm8, %xmm4
    mulsd   %xmm5, %xmm4            # rhoL*NL
    subsd   %xmm4, %xmm3
    divsd   %xmm3, %xmm0
    movapd  %xmm0, %xmm3            # qstar

    # pstar = rhoL*NL*(qstar-uL) + pL
    movapd  %xmm3, %xmm4
    subsd   %xmm9, %xmm4
    mulsd   %xmm8, %xmm4
    mulsd   %xmm5, %xmm4
    addsd   %xmm10, %xmm4           # pstar

    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm3
    jb      .Lhllc_R                # qstar < 0

    # ---- F_L + SL*(U*_L - U_L) ----
    movapd  %xmm1, %xmm7
    subsd   %xmm3, %xmm7            # DL = SL - qstar
    movapd  %xmm8, %xmm6
    mulsd   %xmm5, %xmm6
    divsd   %xmm7, %xmm6            # k = rhoL*NL/DL

    movapd  %xmm6, %xmm0
    subsd   0(%rsp), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   80(%rsp), %xmm0
    movsd   %xmm0, 0(%r14)

    movapd  %xmm6, %xmm0
    mulsd   %xmm3, %xmm0
    subsd   8(%rsp), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   88(%rsp), %xmm0
    movsd   %xmm0, 8(%r14)

    movapd  %xmm6, %xmm0
    mulsd   16(%r12), %xmm0
    subsd   16(%rsp), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   96(%rsp), %xmm0
    movsd   %xmm0, 16(%r14)

    movapd  %xmm6, %xmm0
    mulsd   24(%r12), %xmm0
    subsd   24(%rsp), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   104(%rsp), %xmm0
    movsd   %xmm0, 24(%r14)

    movapd  %xmm11, %xmm0           # EL
    mulsd   %xmm5, %xmm0            # EL*NL
    movapd  %xmm4, %xmm2
    mulsd   %xmm3, %xmm2            # pstar*qstar
    addsd   %xmm2, %xmm0
    movapd  %xmm10, %xmm2
    mulsd   %xmm9, %xmm2            # pL*uL
    subsd   %xmm2, %xmm0
    divsd   %xmm7, %xmm0            # E*_L
    subsd   32(%rsp), %xmm0
    mulsd   %xmm1, %xmm0
    addsd   112(%rsp), %xmm0
    movsd   %xmm0, 32(%r14)
    jmp     .Lnext

.Lhllc_R:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm2
    jb      .Lout_FR                # SR < 0

    # ---- F_R + SR*(U*_R - U_R) ----
    movapd  %xmm2, %xmm7
    subsd   %xmm3, %xmm7            # DR = SR - qstar
    movapd  %xmm12, %xmm5
    mulsd   %xmm6, %xmm5            # rhoR*NR
    divsd   %xmm7, %xmm5            # k = rhoR*NR/DR

    movapd  %xmm5, %xmm0
    subsd   40(%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    addsd   120(%rsp), %xmm0
    movsd   %xmm0, 0(%r14)

    movapd  %xmm5, %xmm0
    mulsd   %xmm3, %xmm0
    subsd   48(%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    addsd   128(%rsp), %xmm0
    movsd   %xmm0, 8(%r14)

    movapd  %xmm5, %xmm0
    mulsd   16(%r13), %xmm0
    subsd   56(%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    addsd   136(%rsp), %xmm0
    movsd   %xmm0, 16(%r14)

    movapd  %xmm5, %xmm0
    mulsd   24(%r13), %xmm0
    subsd   64(%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    addsd   144(%rsp), %xmm0
    movsd   %xmm0, 24(%r14)

    movapd  %xmm15, %xmm0           # ER
    mulsd   %xmm6, %xmm0            # ER*NR
    movapd  %xmm4, %xmm1
    mulsd   %xmm3, %xmm1            # pstar*qstar
    addsd   %xmm1, %xmm0
    movapd  %xmm14, %xmm1
    mulsd   %xmm13, %xmm1           # pR*uR
    subsd   %xmm1, %xmm0
    divsd   %xmm7, %xmm0            # E*_R
    subsd   72(%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    addsd   152(%rsp), %xmm0
    movsd   %xmm0, 32(%r14)
    jmp     .Lnext

# ------------------------- HLLE -------------------------
.Lhlle:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm1
    ja      .Lout_FL                # SL > 0
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm2
    jb      .Lout_FR                # SR < 0

    movapd  %xmm2, %xmm5
    subsd   %xmm1, %xmm5            # SR - SL
    movapd  %xmm2, %xmm6
    mulsd   %xmm1, %xmm6            # SR*SL
    xor     %eax, %eax
.Lhlle_v:
    movsd   80(%rsp,%rax,8), %xmm0  # FL
    mulsd   %xmm2, %xmm0
    movsd   120(%rsp,%rax,8), %xmm3 # FR
    mulsd   %xmm1, %xmm3
    subsd   %xmm3, %xmm0
    movsd   40(%rsp,%rax,8), %xmm3  # UR
    subsd   0(%rsp,%rax,8), %xmm3
    mulsd   %xmm6, %xmm3
    addsd   %xmm3, %xmm0
    divsd   %xmm5, %xmm0
    movsd   %xmm0, (%r14,%rax,8)
    inc     %rax
    cmp     $5, %rax
    jb      .Lhlle_v
    jmp     .Lnext

# ------------------------- stores -------------------------
.Lout_FL:
    movsd   80(%rsp), %xmm0
    movsd   %xmm0, 0(%r14)
    movsd   88(%rsp), %xmm0
    movsd   %xmm0, 8(%r14)
    movsd   96(%rsp), %xmm0
    movsd   %xmm0, 16(%r14)
    movsd   104(%rsp), %xmm0
    movsd   %xmm0, 24(%r14)
    movsd   112(%rsp), %xmm0
    movsd   %xmm0, 32(%r14)
    jmp     .Lnext

.Lout_FR:
    movsd   120(%rsp), %xmm0
    movsd   %xmm0, 0(%r14)
    movsd   128(%rsp), %xmm0
    movsd   %xmm0, 8(%r14)
    movsd   136(%rsp), %xmm0
    movsd   %xmm0, 16(%r14)
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 24(%r14)
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, 32(%r14)
    jmp     .Lnext

.Lzero:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r14)
    movsd   %xmm0, 8(%r14)
    movsd   %xmm0, 16(%r14)
    movsd   %xmm0, 24(%r14)
    movsd   %xmm0, 32(%r14)

.Lnext:
    add     $56, %r12
    add     $56, %r13
    add     $40, %r14
    inc     %rbx
    cmp     176(%rsp), %rbx
    jle     .Lface

    add     $208, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.LChalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
