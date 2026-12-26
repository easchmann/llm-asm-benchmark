# spark_riemann: x86-64 SysV, AT&T syntax, GAS
#
# void spark_riemann(long n, const double *qm, const double *qp,
#                     const long *shock, long hybrid, double tiny,
#                     double *flux)
#
# enum { DENS=0, VELX=1, VELY=2, VELZ=3, PRES=4, GAMC=5, RHOE=6 };

    .text
    .globl spark_riemann
    .type spark_riemann,@function

spark_riemann:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $320, %rsp

    # stack layout (relative to rsp after sub):
    #   0: tiny
    #   8: hybrid
    #  16: SL
    #  24: SR
    #  32: UL0  40: UL1  48: UL2  56: UL3  64: UL4
    #  72: UR0  80: UR1  88: UR2  96: UR3 104: UR4
    # 112: FL0 120: FL1 128: FL2 136: FL3 144: FL4
    # 152: FR0 160: FR1 168: FR2 176: FR3 184: FR4
    # 192: qs  200: nL  208: dL  216: nR  224: dR
    # 232: ps  240: US0 248: US1 256: US2 264: US3 272: US4
    # 280: S   288: Uoff 296: FFoff

    movsd   %xmm0, 0(%rsp)        # tiny
    movq    %r8, 8(%rsp)          # hybrid

    movq    %rdi, %r12            # n
    movq    %rsi, %r13            # qm
    movq    %rdx, %r14            # qp
    movq    %rcx, %rbx            # shock
    movq    %r9,  %rbp            # flux

    xorq    %r10, %r10            # f = 0

.Lloop:
    cmpq    %r12, %r10
    jg      .Ldone

    movq    %r10, %rax
    imulq   $7, %rax, %rax
    leaq    (%r14,%rax,8), %r8    # L = qp + 7*f

    movq    %r10, %rax
    addq    $1, %rax
    imulq   $7, %rax, %rax
    leaq    (%r13,%rax,8), %r9    # R = qm + 7*(f+1)

    movq    %r10, %rax
    imulq   $5, %rax, %rax
    leaq    (%rbp,%rax,8), %rcx   # F = flux + 5*f

    movsd   0(%rsp), %xmm15       # tiny
    xorpd   %xmm14, %xmm14        # zero

    movsd   (%r8), %xmm6          # rL
    comisd  %xmm15, %xmm6
    jae     1f
    comisd  %xmm14, %xmm6
    jbe     1f
    jmp     .Lzeroflux
1:
    movsd   (%r9), %xmm6          # rR
    comisd  %xmm15, %xmm6
    jae     2f
    comisd  %xmm14, %xmm6
    jbe     2f
    jmp     .Lzeroflux
2:
    movsd   32(%r8), %xmm6        # pL
    comisd  %xmm15, %xmm6
    jae     3f
    comisd  %xmm14, %xmm6
    jbe     3f
    jmp     .Lzeroflux
3:
    movsd   32(%r9), %xmm6        # pR
    comisd  %xmm15, %xmm6
    jae     4f
    comisd  %xmm14, %xmm6
    jbe     4f
    jmp     .Lzeroflux
4:
    jmp     .Lmain

.Lzeroflux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rcx)
    movsd   %xmm0, 8(%rcx)
    movsd   %xmm0, 16(%rcx)
    movsd   %xmm0, 24(%rcx)
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext

.Lmain:
    movsd   (%r8), %xmm0          # rL
    movsd   8(%r8), %xmm1         # uL
    movsd   32(%r8), %xmm2        # pL
    movsd   (%r9), %xmm3          # rR
    movsd   8(%r9), %xmm4         # uR
    movsd   32(%r9), %xmm5        # pR

    movsd   40(%r8), %xmm6        # gammaL
    mulsd   %xmm2, %xmm6
    divsd   %xmm0, %xmm6
    sqrtsd  %xmm6, %xmm6          # cL

    movsd   40(%r9), %xmm7        # gammaR
    mulsd   %xmm5, %xmm7
    divsd   %xmm3, %xmm7
    sqrtsd  %xmm7, %xmm7          # cR

    movsd   %xmm1, %xmm8
    subsd   %xmm6, %xmm8          # uL-cL
    movsd   %xmm4, %xmm9
    subsd   %xmm7, %xmm9          # uR-cR
    movsd   %xmm8, %xmm10
    minsd   %xmm9, %xmm10         # SL

    movsd   %xmm1, %xmm11
    addsd   %xmm6, %xmm11         # uL+cL
    movsd   %xmm4, %xmm12
    addsd   %xmm7, %xmm12         # uR+cR
    movsd   %xmm11, %xmm13
    maxsd   %xmm12, %xmm13        # SR

    movsd   %xmm10, 16(%rsp)      # SL
    movsd   %xmm13, 24(%rsp)      # SR

    movsd   16(%r8), %xmm0        # velyL
    movsd   24(%r8), %xmm1        # velzL
    movsd   16(%r9), %xmm2        # velyR
    movsd   24(%r9), %xmm3        # velzR

    movsd   (%r8), %xmm4          # rL
    movsd   8(%r8), %xmm5         # uL
    movsd   (%r9), %xmm7          # rR
    movsd   8(%r9), %xmm8         # uR

    movsd   %xmm4, 32(%rsp)       # UL0
    movsd   %xmm4, %xmm10
    mulsd   %xmm5, %xmm10
    movsd   %xmm10, 40(%rsp)      # UL1
    movsd   %xmm4, %xmm11
    mulsd   %xmm0, %xmm11
    movsd   %xmm11, 48(%rsp)      # UL2
    movsd   %xmm4, %xmm12
    mulsd   %xmm1, %xmm12
    movsd   %xmm12, 56(%rsp)      # UL3

    movsd   %xmm5, %xmm13
    mulsd   %xmm5, %xmm13
    movsd   %xmm0, %xmm9
    mulsd   %xmm0, %xmm9
    addsd   %xmm9, %xmm13
    movsd   %xmm1, %xmm9
    mulsd   %xmm1, %xmm9
    addsd   %xmm9, %xmm13          # u2L

    movsd   %xmm4, %xmm9
    mulsd   %xmm13, %xmm9
    mulsd   .Lhalf(%rip), %xmm9
    movsd   48(%r8), %xmm13        # rhoeL
    addsd   %xmm13, %xmm9
    movsd   %xmm9, 64(%rsp)        # UL4

    movsd   %xmm7, 72(%rsp)
    movsd   %xmm7, %xmm10
    mulsd   %xmm8, %xmm10
    movsd   %xmm10, 80(%rsp)
    movsd   %xmm7, %xmm11
    mulsd   %xmm2, %xmm11
    movsd   %xmm11, 88(%rsp)
    movsd   %xmm7, %xmm12
    mulsd   %xmm3, %xmm12
    movsd   %xmm12, 96(%rsp)

    movsd   %xmm8, %xmm13
    mulsd   %xmm8, %xmm13
    movsd   %xmm2, %xmm9
    mulsd   %xmm2, %xmm9
    addsd   %xmm9, %xmm13
    movsd   %xmm3, %xmm9
    mulsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm13           # u2R

    movsd   %xmm7, %xmm9
    mulsd   %xmm13, %xmm9
    mulsd   .Lhalf(%rip), %xmm9
    movsd   48(%r9), %xmm13         # rhoeR
    addsd   %xmm13, %xmm9
    movsd   %xmm9, 104(%rsp)        # UR4

    # FL
    movsd   40(%rsp), %xmm0         # FL0 = UL1
    movsd   %xmm0, 112(%rsp)
    movsd   %xmm0, %xmm1
    mulsd   8(%r8), %xmm1
    addsd   32(%r8), %xmm1
    movsd   %xmm1, 120(%rsp)        # FL1
    movsd   16(%r8), %xmm2
    movsd   %xmm0, %xmm3
    mulsd   %xmm2, %xmm3
    movsd   %xmm3, 128(%rsp)        # FL2
    movsd   24(%r8), %xmm4b
    movsd   24(%r8), %xmm4
    movsd   %xmm0, %xmm5
    mulsd   %xmm4, %xmm5
    movsd   %xmm5, 136(%rsp)        # FL3
    movsd   64(%rsp), %xmm6
    addsd   32(%r8), %xmm6
    mulsd   8(%r8), %xmm6
    movsd   %xmm6, 144(%rsp)        # FL4

    # FR
    movsd   80(%rsp), %xmm0         # FR0 = UR1
    movsd   %xmm0, 152(%rsp)
    movsd   %xmm0, %xmm1
    mulsd   8(%r9), %xmm1
    movsd   32(%r9), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 160(%rsp)        # FR1
    movsd   16(%r9), %xmm3
    movsd   %xmm0, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, 168(%rsp)        # FR2
    movsd   24(%r9), %xmm5
    movsd   %xmm0, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 176(%rsp)        # FR3
    movsd   104(%rsp), %xmm7
    addsd   %xmm2, %xmm7
    mulsd   8(%r9), %xmm7
    movsd   %xmm7, 184(%rsp)        # FR4

    movq    8(%rsp), %rax
    testq   %rax, %rax
    jz      .Lnoshock

    movq    (%rbx,%r10,8), %rax
    movq    8(%rbx,%r10,8), %rdx
    orq     %rdx, %rax
    jz      .Lnoshock

    movsd   16(%rsp), %xmm10        # SL
    movsd   24(%rsp), %xmm13        # SR
    xorpd   %xmm14, %xmm14
    comisd  %xmm14, %xmm10
    jbe     .Lshock_check_SR
    movsd   112(%rsp), %xmm0
    movsd   %xmm0, (%rcx)
    movsd   120(%rsp), %xmm0
    movsd   %xmm0, 8(%rcx)
    movsd   128(%rsp), %xmm0
    movsd   %xmm0, 16(%rcx)
    movsd   136(%rsp), %xmm0
    movsd   %xmm0, 24(%rcx)
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext

.Lshock_check_SR:
    comisd  %xmm13, %xmm14
    jbe     .Lshock_hll
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, (%rcx)
    movsd   160(%rsp), %xmm0
    movsd   %xmm0, 8(%rcx)
    movsd   168(%rsp), %xmm0
    movsd   %xmm0, 16(%rcx)
    movsd   176(%rsp), %xmm0
    movsd   %xmm0, 24(%rcx)
    movsd   184(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext

.Lshock_hll:
    movsd   %xmm13, %xmm9
    movsd   %xmm10, %xmm11
    movsd   %xmm9, %xmm12
    subsd   %xmm11, %xmm12           # SR-SL
    xorl    %r15d, %r15d
.Lhll_loop:
    movq    %r15, %rdx
    movsd   112(%rsp,%rdx,8), %xmm3  # FL[v]
    mulsd   %xmm9, %xmm3
    movsd   152(%rsp,%rdx,8), %xmm4  # FR[v]
    mulsd   %xmm11, %xmm4
    subsd   %xmm4, %xmm3
    movsd   32(%rsp,%rdx,8), %xmm5   # UL[v]
    movsd   72(%rsp,%rdx,8), %xmm6   # UR[v]
    subsd   %xmm5, %xmm6
    mulsd   %xmm9, %xmm6
    mulsd   %xmm11, %xmm6
    addsd   %xmm6, %xmm3
    divsd   %xmm12, %xmm3
    movsd   %xmm3, (%rcx,%rdx,8)
    incq    %r15
    cmpq    $5, %r15
    jl      .Lhll_loop
    jmp     .Lnext

.Lnoshock:
    movsd   16(%rsp), %xmm10
    xorpd   %xmm14, %xmm14
    comisd  %xmm14, %xmm10
    jb      .Lhllc
    movsd   112(%rsp), %xmm0
    movsd   %xmm0, (%rcx)
    movsd   120(%rsp), %xmm0
    movsd   %xmm0, 8(%rcx)
    movsd   128(%rsp), %xmm0
    movsd   %xmm0, 16(%rcx)
    movsd   136(%rsp), %xmm0
    movsd   %xmm0, 24(%rcx)
    movsd   144(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext

.Lhllc:
    movsd   24(%rsp), %xmm13         # SR
    movsd   (%r8), %xmm0             # rL
    movsd   8(%r8), %xmm1            # uL
    movsd   32(%r8), %xmm2           # pL
    movsd   (%r9), %xmm3             # rR
    movsd   8(%r9), %xmm4            # uR
    movsd   32(%r9), %xmm5           # pR

    movsd   %xmm13, %xmm6
    subsd   %xmm4, %xmm6             # SR-uR
    movsd   %xmm3, %xmm7
    mulsd   %xmm4, %xmm7
    mulsd   %xmm6, %xmm7             # rR*uR*(SR-uR)

    movsd   16(%rsp), %xmm8          # SL
    movsd   %xmm8, %xmm9
    subsd   %xmm1, %xmm9             # SL-uL
    movsd   %xmm0, %xmm10
    mulsd   %xmm1, %xmm10
    mulsd   %xmm9, %xmm10            # rL*uL*(SL-uL)

    subsd   %xmm10, %xmm7
    addsd   %xmm2, %xmm7
    subsd   %xmm5, %xmm7             # numerator

    movsd   %xmm3, %xmm11
    mulsd   %xmm6, %xmm11            # rR*(SR-uR)
    movsd   %xmm0, %xmm12
    mulsd   %xmm9, %xmm12            # rL*(SL-uL)
    subsd   %xmm12, %xmm11           # denominator

    movsd   %xmm7, %xmm14
    divsd   %xmm11, %xmm14           # qs
    movsd   %xmm14, 192(%rsp)        # qs

    movsd   %xmm9, 200(%rsp)         # nL = SL-uL
    movsd   %xmm8, %xmm0
    subsd   %xmm14, %xmm0            # dL = SL-qs
    movsd   %xmm0, 208(%rsp)

    movsd   %xmm6, 216(%rsp)         # nR = SR-uR
    movsd   %xmm13, %xmm0
    subsd   %xmm14, %xmm0            # dR = SR-qs
    movsd   %xmm0, 224(%rsp)

    movsd   (%r8), %xmm0
    mulsd   200(%rsp), %xmm0         # *nL
    movsd   192(%rsp), %xmm1
    subsd   8(%r8), %xmm1            # qs-uL
    mulsd   %xmm1, %xmm0
    addsd   32(%r8), %xmm0           # +pL
    movsd   %xmm0, 232(%rsp)         # ps

    movsd   192(%rsp), %xmm14        # reload qs
    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm14
    jb      .Lhllc_right

    movsd   200(%rsp), %xmm3
    movsd   208(%rsp), %xmm4
    movsd   %xmm3, %xmm5
    divsd   %xmm4, %xmm5             # nL/dL
    movsd   32(%rsp), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 240(%rsp)         # US0
    movsd   %xmm6, %xmm7
    mulsd   %xmm14, %xmm7
    movsd   %xmm7, 248(%rsp)         # US1
    movsd   48(%rsp), %xmm8          # UL2
    mulsd   %xmm5, %xmm8
    movsd   %xmm8, 256(%rsp)         # US2
    movsd   56(%rsp), %xmm9          # UL3
    mulsd   %xmm5, %xmm9
    movsd   %xmm9, 264(%rsp)         # US3
    movsd   64(%rsp), %xmm10         # UL4
    mulsd   %xmm5, %xmm10
    movsd   232(%rsp), %xmm11        # ps
    mulsd   %xmm14, %xmm11
    movsd   32(%r8), %xmm12          # pL
    mulsd   8(%r8), %xmm12
    subsd   %xmm12, %xmm11
    divsd   %xmm4, %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm10, 272(%rsp)        # US4

    movsd   16(%rsp), %xmm0          # S = SL
    movsd   %xmm0, 280(%rsp)
    movq    $32, %rax
    movq    $112, %rdx
    jmp     .Lhllc_finish

.Lhllc_right:
    comisd  %xmm2, %xmm13
    jb      .Lhllc_fr

    movsd   216(%rsp), %xmm3
    movsd   224(%rsp), %xmm4
    movsd   %xmm3, %xmm5
    divsd   %xmm4, %xmm5
    movsd   72(%rsp), %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 240(%rsp)
    movsd   %xmm6, %xmm7
    mulsd   %xmm14, %xmm7
    movsd   %xmm7, 248(%rsp)
    movsd   88(%rsp), %xmm8
    mulsd   %xmm5, %xmm8
    movsd   %xmm8, 256(%rsp)
    movsd   96(%rsp), %xmm9
    mulsd   %xmm5, %xmm9
    movsd   %xmm9, 264(%rsp)
    movsd   104(%rsp), %xmm10
    mulsd   %xmm5, %xmm10
    movsd   232(%rsp), %xmm11
    mulsd   %xmm14, %xmm11
    movsd   32(%r9), %xmm12
    mulsd   8(%r9), %xmm12
    subsd   %xmm12, %xmm11
    divsd   %xmm4, %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm10, 272(%rsp)

    movsd   24(%rsp), %xmm0          # S = SR
    movsd   %xmm0, 280(%rsp)
    movq    $72, %rax
    movq    $152, %rdx
    jmp     .Lhllc_finish

.Lhllc_fr:
    movsd   152(%rsp), %xmm0
    movsd   %xmm0, (%rcx)
    movsd   160(%rsp), %xmm0
    movsd   %xmm0, 8(%rcx)
    movsd   168(%rsp), %xmm0
    movsd   %xmm0, 16(%rcx)
    movsd   176(%rsp), %xmm0
    movsd   %xmm0, 24(%rcx)
    movsd   184(%rsp), %xmm0
    movsd   %xmm0, 32(%rcx)
    jmp     .Lnext

.Lhllc_finish:
    movsd   280(%rsp), %xmm15        # S
    leaq    (%rsp,%rax), %r11        # U base ptr
    leaq    (%rsp,%rdx), %r15        # FF base ptr
    xorl    %r8d, %r8d
.Lfinish_loop:
    movq    %r8, %r9
    movsd   240(%rsp,%r9,8), %xmm0   # US[v]
    movsd   (%r11,%r9,8), %xmm1      # U[v]
    subsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   (%r15,%r9,8), %xmm2      # FF[v]
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%rcx,%r9,8)
    incq    %r8
    cmpq    $5, %r8
    jl      .Lfinish_loop
    jmp     .Lnext

.Lnext:
    incq    %r10
    jmp     .Lloop

.Ldone:
    add     $320, %rsp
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
.Lhalf:
    .quad 0x3FE0000000000000
