# spark_riemann: HLLC Riemann solver with HLLE switch
# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
# rdi=n rsi=qm rdx=qp rcx=shock r8=hybrid xmm0=tiny r9=flux

        .text

# Compute F (5 doubles at o(%rsp)) and U (5 doubles at 80+o(%rsp))
# for the state at base register b.
.macro SIDEF b, o
        movsd   8(\b), %xmm1            # u
        movsd   16(\b), %xmm2           # v
        movsd   24(\b), %xmm3           # w
        movsd   (\b), %xmm4             # rho
        movsd   %xmm4, 80+\o(%rsp)      # U0 = rho
        movapd  %xmm1, %xmm5
        mulsd   %xmm1, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   %xmm2, %xmm6
        addsd   %xmm6, %xmm5
        movapd  %xmm3, %xmm6
        mulsd   %xmm3, %xmm6
        addsd   %xmm6, %xmm5            # |u|^2
        mulsd   %xmm4, %xmm5
        mulsd   .Lhalf(%rip), %xmm5
        addsd   48(\b), %xmm5           # E
        movsd   %xmm5, 112+\o(%rsp)     # U4 = E
        movapd  %xmm4, %xmm6
        mulsd   %xmm1, %xmm6            # m = rho*u
        movsd   %xmm6, \o(%rsp)         # F0
        movsd   %xmm6, 88+\o(%rsp)      # U1
        movapd  %xmm4, %xmm7
        mulsd   %xmm2, %xmm7
        movsd   %xmm7, 96+\o(%rsp)      # U2 = rho*v
        movapd  %xmm4, %xmm7
        mulsd   %xmm3, %xmm7
        movsd   %xmm7, 104+\o(%rsp)     # U3 = rho*w
        movapd  %xmm6, %xmm7
        mulsd   %xmm1, %xmm7
        addsd   32(\b), %xmm7
        movsd   %xmm7, 8+\o(%rsp)       # F1 = m*u + p
        movapd  %xmm6, %xmm7
        mulsd   %xmm2, %xmm7
        movsd   %xmm7, 16+\o(%rsp)      # F2 = m*v
        movapd  %xmm6, %xmm7
        mulsd   %xmm3, %xmm7
        movsd   %xmm7, 24+\o(%rsp)      # F3 = m*w
        movapd  %xmm5, %xmm7
        addsd   32(\b), %xmm7
        mulsd   %xmm1, %xmm7
        movsd   %xmm7, 32+\o(%rsp)      # F4 = (E+p)*u
.endm

# tiny check of value at addr: jump to .Lzero if 0 < x < tau
.macro TINYCHK addr
        movsd   \addr, %xmm1
        ucomisd %xmm15, %xmm1
        jbe     1f
        ucomisd %xmm1, %xmm0
        ja      .Lzero
1:
.endm

        .globl  spark_riemann
        .type   spark_riemann, @function
spark_riemann:
        pushq   %rbx
        pushq   %r12
        subq    $160, %rsp

        xorl    %eax, %eax              # f = 0
        movq    %rdx, %r10              # L ptr = qp + 56*f
        leaq    56(%rsi), %r11          # R ptr = qm + 56*(f+1)
        movq    %r9, %r12               # flux ptr
        xorpd   %xmm15, %xmm15          # 0.0

.Lloop:
        TINYCHK 0(%r10)
        TINYCHK 32(%r10)
        TINYCHK 0(%r11)
        TINYCHK 32(%r11)

        # sound speeds
        movsd   40(%r10), %xmm1
        mulsd   32(%r10), %xmm1
        divsd   (%r10), %xmm1
        sqrtsd  %xmm1, %xmm1            # cL
        movsd   40(%r11), %xmm2
        mulsd   32(%r11), %xmm2
        divsd   (%r11), %xmm2
        sqrtsd  %xmm2, %xmm2            # cR
        movsd   8(%r10), %xmm13
        subsd   %xmm1, %xmm13
        movsd   8(%r11), %xmm4
        subsd   %xmm2, %xmm4
        minsd   %xmm4, %xmm13           # SL
        movsd   8(%r10), %xmm14
        addsd   %xmm1, %xmm14
        movsd   8(%r11), %xmm6
        addsd   %xmm2, %xmm6
        maxsd   %xmm6, %xmm14           # SR

        SIDEF   %r10, 0
        SIDEF   %r11, 40

        testq   %r8, %r8
        jz      .Lhllc
        movq    (%rcx,%rax,8), %rbx
        orq     8(%rcx,%rax,8), %rbx
        jnz     .Lhlle

.Lhllc:
        ucomisd %xmm15, %xmm13
        jae     .LcopyL                 # SL >= 0

        # q*
        movapd  %xmm14, %xmm1
        subsd   8(%r11), %xmm1
        mulsd   (%r11), %xmm1           # aR = rhoR*(SR-uR)
        movapd  %xmm13, %xmm2
        subsd   8(%r10), %xmm2
        mulsd   (%r10), %xmm2           # aL = rhoL*(SL-uL)
        movapd  %xmm1, %xmm3
        mulsd   8(%r11), %xmm3
        movapd  %xmm2, %xmm4
        mulsd   8(%r10), %xmm4
        subsd   %xmm4, %xmm3
        addsd   32(%r10), %xmm3
        subsd   32(%r11), %xmm3
        movapd  %xmm1, %xmm4
        subsd   %xmm2, %xmm4
        divsd   %xmm4, %xmm3
        movapd  %xmm3, %xmm12           # q*
        # p* = aL*(q*-uL) + pL
        movapd  %xmm12, %xmm11
        subsd   8(%r10), %xmm11
        mulsd   %xmm2, %xmm11
        addsd   32(%r10), %xmm11        # p*

        ucomisd %xmm15, %xmm12
        jb      .Lqneg
        movq    %r10, %rbx
        movq    %rsp, %rdx
        movapd  %xmm13, %xmm10          # S = SL
        jmp     .Lstar
.Lqneg:
        ucomisd %xmm15, %xmm14
        jb      .LcopyR                 # SR < 0
        movq    %r11, %rbx
        leaq    40(%rsp), %rdx
        movapd  %xmm14, %xmm10          # S = SR

.Lstar:
        movsd   (%rbx), %xmm1           # rho
        movapd  %xmm10, %xmm2
        subsd   8(%rbx), %xmm2          # N = S - u
        movapd  %xmm10, %xmm3
        subsd   %xmm12, %xmm3           # D = S - q*
        movapd  %xmm1, %xmm4
        mulsd   %xmm2, %xmm4
        divsd   %xmm3, %xmm4            # k = rho*N/D
        # comp 0
        movapd  %xmm4, %xmm5
        subsd   %xmm1, %xmm5
        mulsd   %xmm10, %xmm5
        addsd   0(%rdx), %xmm5
        movsd   %xmm5, 0(%r12)
        # comp 1: k*q* - rho*u
        movapd  %xmm4, %xmm5
        mulsd   %xmm12, %xmm5
        subsd   88(%rdx), %xmm5
        mulsd   %xmm10, %xmm5
        addsd   8(%rdx), %xmm5
        movsd   %xmm5, 8(%r12)
        # comp 2,3: (k - rho)*v, (k - rho)*w
        movapd  %xmm4, %xmm7
        subsd   %xmm1, %xmm7
        movapd  %xmm7, %xmm5
        mulsd   16(%rbx), %xmm5
        mulsd   %xmm10, %xmm5
        addsd   16(%rdx), %xmm5
        movsd   %xmm5, 16(%r12)
        movapd  %xmm7, %xmm5
        mulsd   24(%rbx), %xmm5
        mulsd   %xmm10, %xmm5
        addsd   24(%rdx), %xmm5
        movsd   %xmm5, 24(%r12)
        # comp 4: (E*N + p*q* - p*u)/D - E
        movsd   112(%rdx), %xmm9        # E
        movapd  %xmm9, %xmm5
        mulsd   %xmm2, %xmm5
        movapd  %xmm11, %xmm6
        mulsd   %xmm12, %xmm6
        addsd   %xmm6, %xmm5
        movsd   32(%rbx), %xmm6
        mulsd   8(%rbx), %xmm6
        subsd   %xmm6, %xmm5
        divsd   %xmm3, %xmm5
        subsd   %xmm9, %xmm5
        mulsd   %xmm10, %xmm5
        addsd   32(%rdx), %xmm5
        movsd   %xmm5, 32(%r12)
        jmp     .Lnext

.Lhlle:
        ucomisd %xmm15, %xmm13
        ja      .LcopyL                 # SL > 0
        ucomisd %xmm15, %xmm14
        jb      .LcopyR                 # SR < 0
        movapd  %xmm14, %xmm8
        subsd   %xmm13, %xmm8           # SR - SL
        movapd  %xmm14, %xmm7
        mulsd   %xmm13, %xmm7           # SR*SL
        xorl    %ebx, %ebx
2:
        movsd   (%rsp,%rbx,8), %xmm1
        mulsd   %xmm14, %xmm1
        movsd   40(%rsp,%rbx,8), %xmm2
        mulsd   %xmm13, %xmm2
        subsd   %xmm2, %xmm1
        movsd   120(%rsp,%rbx,8), %xmm2
        subsd   80(%rsp,%rbx,8), %xmm2
        mulsd   %xmm7, %xmm2
        addsd   %xmm2, %xmm1
        divsd   %xmm8, %xmm1
        movsd   %xmm1, (%r12,%rbx,8)
        incq    %rbx
        cmpq    $5, %rbx
        jb      2b
        jmp     .Lnext

.LcopyL:
        movq    %rsp, %rdx
        jmp     .Lcopy
.LcopyR:
        leaq    40(%rsp), %rdx
.Lcopy:
        movsd   0(%rdx), %xmm1
        movsd   %xmm1, 0(%r12)
        movsd   8(%rdx), %xmm1
        movsd   %xmm1, 8(%r12)
        movsd   16(%rdx), %xmm1
        movsd   %xmm1, 16(%r12)
        movsd   24(%rdx), %xmm1
        movsd   %xmm1, 24(%r12)
        movsd   32(%rdx), %xmm1
        movsd   %xmm1, 32(%r12)
        jmp     .Lnext

.Lzero:
        movsd   %xmm15, 0(%r12)
        movsd   %xmm15, 8(%r12)
        movsd   %xmm15, 16(%r12)
        movsd   %xmm15, 24(%r12)
        movsd   %xmm15, 32(%r12)

.Lnext:
        addq    $56, %r10
        addq    $56, %r11
        addq    $40, %r12
        incq    %rax
        cmpq    %rdi, %rax
        jle     .Lloop

        addq    $160, %rsp
        popq    %r12
        popq    %rbx
        ret
        .size   spark_riemann, .-spark_riemann

        .section .rodata
        .align  8
.Lhalf:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
