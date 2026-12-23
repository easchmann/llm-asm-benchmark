# spark_weno - WENO-Z reconstruction
# void spark_weno(long n, const double *q, const double *flat, double smalldens, double smallpres, double *qm, double *qp)

    .file   "spark_weno.s"
    .globl  spark_weno
    .type   spark_weno, @function

    .section .rodata
    .align 8
.LC_1_3:
    .double 0.333333333333333314829616256247
.LC_5_6:
    .double 0.833333333333333370340556219298
.LC_1_6:
    .double 0.166666666666666657414808128124
.LC_7_6:
    .double 1.166666666666666629659443780702
.LC_11_6:
    .double 1.833333333333333259659443780702
.LC_0_1:
    .double 0.1
.LC_0_3:
    .double 0.3
.LC_0_6:
    .double 0.6
.LC_eps:
    .double 1.0e-36
.LC_13_12:
    .double 1.083333333333333300000000000000
.LC_1_4:
    .double 0.25
.LC_1_0:
    .double 1.0
.LC_signmask:
    .quad 0x7FFFFFFFFFFFFFFF

    .text

spark_weno:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $320, %rsp

    # System V calling convention:
    # arg0 (n): rdi
    # arg1 (q): rsi
    # arg2 (flat): rdx
    # arg3 (smalldens): xmm0
    # arg4 (smallpres): xmm1
    # arg5 (qm): rcx
    # arg6 (qp): r8

    # Save arguments
    movq    %rdi, 288(%rsp)   # n
    movq    %rsi, 280(%rsp)   # q
    movq    %rdx, 272(%rsp)   # flat
    movsd   %xmm0, 264(%rsp)  # smalldens
    movsd   %xmm1, 256(%rsp)  # smallpres
    movq    %rcx, 248(%rsp)   # qm
    movq    %r8,  240(%rsp)   # qp

    # Load n to check for early exit
    movq    288(%rsp), %rax
    cmpq    $0, %rax
    je      .Ldone

    # Set up pointers
    movq    280(%rsp), %rbx     # rbx = q
    movq    272(%rsp), %rcx     # rcx = flat
    movq    248(%rsp), %r10     # r10 = qm
    movq    240(%rsp), %r11     # r11 = qp

    # Outer loop over cells i = 0 to n-1
    xorl    %eax, %eax         # i = 0

.Louter_loop:
    # i in eax
    # Compute base offset for q: 56*i
    movq    %rax, %rdx
    imulq   $56, %rdx, %rdx    # rdx = 56*i

    # Inner loop over variables v = 0 to 6
    xorl    %ecx, %ecx         # v = 0

.Linner_loop:
    # v in ecx
    # offset = 56*i + 8*v
    movq    %rcx, %rdi
    shlq    $3, %rdi           # rdi = 8*v
    addq    %rdx, %rdi         # rdi = 56*i + 8*v

    # Load q values for cells i-2, i-1, i, i+1, i+2 for variable v
    leaq    (%rbx, %rdi), %rax
    movsd   (%rax), %xmm0          # xmm0 = qim2
    movsd   56(%rax), %xmm1        # xmm1 = qim1
    movsd   112(%rax), %xmm2       # xmm2 = qi
    movsd   168(%rax), %xmm3       # xmm3 = qip1
    movsd   224(%rax), %xmm4       # xmm4 = qip2

    # Save to stack for reuse
    movsd   %xmm0, 16(%rsp)        # qim2
    movsd   %xmm1, 24(%rsp)        # qim1
    movsd   %xmm2, 32(%rsp)        # qi
    movsd   %xmm3, 40(%rsp)        # qip1
    movsd   %xmm4, 48(%rsp)        # qip2

    # Compute P1, P2, P3
    # P1 = (1/3)*qim2 - (7/6)*qim1 + (11/6)*qi
    movsd   16(%rsp), %xmm5
    mulsd   .LC_1_3(%rip), %xmm5
    movsd   24(%rsp), %xmm6
    mulsd   .LC_7_6(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   32(%rsp), %xmm6
    mulsd   .LC_11_6(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 56(%rsp)        # P1

    # P2 = -(1/6)*qim1 + (5/6)*qi + (1/3)*qip1
    movsd   24(%rsp), %xmm5
    mulsd   .LC_1_6(%rip), %xmm5
    movsd   32(%rsp), %xmm6
    mulsd   .LC_5_6(%rip), %xmm6
    subsd   %xmm5, %xmm6
    movsd   40(%rsp), %xmm5
    mulsd   .LC_1_3(%rip), %xmm5
    addsd   %xmm5, %xmm6
    movsd   %xmm6, 64(%rsp)        # P2

    # P3 = (1/3)*qi + (5/6)*qip1 - (1/6)*qip2
    movsd   32(%rsp), %xmm5
    mulsd   .LC_1_3(%rip), %xmm5
    movsd   40(%rsp), %xmm6
    mulsd   .LC_5_6(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   48(%rsp), %xmm6
    mulsd   .LC_1_6(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm5, 72(%rsp)        # P3

    # Compute M1, M2, M3
    # M1 = -(1/6)*qim2 + (5/6)*qim1 + (1/3)*qi
    movsd   16(%rsp), %xmm5
    mulsd   .LC_1_6(%rip), %xmm5
    movsd   24(%rsp), %xmm6
    mulsd   .LC_5_6(%rip), %xmm6
    subsd   %xmm5, %xmm6
    movsd   32(%rsp), %xmm5
    mulsd   .LC_1_3(%rip), %xmm5
    addsd   %xmm5, %xmm6
    movsd   %xmm6, 80(%rsp)        # M1

    # M2 = (1/3)*qim1 + (5/6)*qi - (1/6)*qip1
    movsd   24(%rsp), %xmm5
    mulsd   .LC_1_3(%rip), %xmm5
    movsd   32(%rsp), %xmm6
    mulsd   .LC_5_6(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   40(%rsp), %xmm6
    mulsd   .LC_1_6(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm5, 88(%rsp)        # M2

    # M3 = (11/6)*qi - (7/6)*qip1 + (1/3)*qip2
    movsd   32(%rsp), %xmm5
    mulsd   .LC_11_6(%rip), %xmm5
    movsd   40(%rsp), %xmm6
    mulsd   .LC_7_6(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   48(%rsp), %xmm6
    mulsd   .LC_1_3(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, 96(%rsp)        # M3

    # Compute beta1, beta2, beta3
    # beta1 = 13/12*(qim2 - 2*qim1 + qi)^2 + 1/4*(qim2 - 4*qim1 + 3*qi)^2
    movsd   24(%rsp), %xmm5
    addsd   24(%rsp), %xmm5        # 2*qim1
    movsd   16(%rsp), %xmm6
    subsd   %xmm5, %xmm6           # qim2 - 2*qim1
    addsd   32(%rsp), %xmm6        # qim2 - 2*qim1 + qi
    mulsd   %xmm6, %xmm6           # square
    mulsd   .LC_13_12(%rip), %xmm6 # * 13/12
    movsd   24(%rsp), %xmm5
    addsd   24(%rsp), %xmm5
    addsd   %xmm5, %xmm5           # 4*qim1
    movsd   16(%rsp), %xmm0
    subsd   %xmm5, %xmm0           # qim2 - 4*qim1
    movsd   32(%rsp), %xmm5
    addsd   32(%rsp), %xmm5
    addsd   %xmm5, %xmm5           # 3*qi
    addsd   %xmm5, %xmm0           # qim2 - 4*qim1 + 3*qi
    mulsd   %xmm0, %xmm0           # square
    mulsd   .LC_1_4(%rip), %xmm0   # * 1/4
    addsd   %xmm0, %xmm6           # beta1
    movsd   %xmm6, 104(%rsp)       # store beta1

    # beta2 = 13/12*(qim1 - 2*qi + qip1)^2 + 1/4*(qim1 - qip1)^2
    movsd   32(%rsp), %xmm5
    addsd   32(%rsp), %xmm5        # 2*qi
    movsd   24(%rsp), %xmm6
    subsd   %xmm5, %xmm6           # qim1 - 2*qi
    addsd   40(%rsp), %xmm6        # qim1 - 2*qi + qip1
    mulsd   %xmm6, %xmm6
    mulsd   .LC_13_12(%rip), %xmm6
    movsd   24(%rsp), %xmm5
    movsd   40(%rsp), %xmm0
    subsd   %xmm0, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .LC_1_4(%rip), %xmm5
    addsd   %xmm5, %xmm6
    movsd   %xmm6, 112(%rsp)       # store beta2

    # beta3 = 13/12*(qi - 2*qip1 + qip2)^2 + 1/4*(3*qi - 4*qip1 + qip2)^2
    movsd   40(%rsp), %xmm5
    addsd   40(%rsp), %xmm5        # 2*qip1
    movsd   32(%rsp), %xmm6
    subsd   %xmm5, %xmm6           # qi - 2*qip1
    addsd   48(%rsp), %xmm6        # qi - 2*qip1 + qip2
    mulsd   %xmm6, %xmm6
    mulsd   .LC_13_12(%rip), %xmm6
    movsd   32(%rsp), %xmm5
    addsd   32(%rsp), %xmm5
    addsd   %xmm5, %xmm5           # 3*qi
    movsd   40(%rsp), %xmm0
    addsd   40(%rsp), %xmm0
    addsd   %xmm0, %xmm0           # 4*qip1
    subsd   %xmm0, %xmm5           # 3*qi - 4*qip1
    addsd   48(%rsp), %xmm5        # + qip2
    mulsd   %xmm5, %xmm5
    mulsd   .LC_1_4(%rip), %xmm5
    addsd   %xmm5, %xmm6
    movsd   %xmm6, 120(%rsp)       # store beta3

    # tau5 = |beta1 - beta3|
    movsd   104(%rsp), %xmm5
    movsd   120(%rsp), %xmm6
    subsd   %xmm6, %xmm5
    movq    .LC_signmask(%rip), %xmm6
    andpd   %xmm6, %xmm5
    movsd   %xmm5, 128(%rsp)       # store tau5

    # Compute alpha factors
    movsd   .LC_eps(%rip), %xmm6
    movsd   104(%rsp), %xmm0
    addsd   %xmm6, %xmm0
    movsd   128(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   .LC_1_0(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 136(%rsp)
    movsd   112(%rsp), %xmm0
    addsd   %xmm6, %xmm0
    movsd   128(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .LC_1_0(%rip), %xmm1
    movsd   %xmm1, 144(%rsp)
    movsd   120(%rsp), %xmm0
    addsd   %xmm6, %xmm0
    movsd   128(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .LC_1_0(%rip), %xmm1
    movsd   %xmm1, 152(%rsp)

    # Compute alpha+_k and alpha-_k
    movsd   136(%rsp), %xmm0
    mulsd   .LC_0_1(%rip), %xmm0
    movsd   %xmm0, 160(%rsp)
    movsd   144(%rsp), %xmm0
    mulsd   .LC_0_6(%rip), %xmm0
    movsd   %xmm0, 168(%rsp)
    movsd   152(%rsp), %xmm0
    mulsd   .LC_0_3(%rip), %xmm0
    movsd   %xmm0, 176(%rsp)
    movsd   136(%rsp), %xmm0
    mulsd   .LC_0_3(%rip), %xmm0
    movsd   %xmm0, 184(%rsp)
    movsd   144(%rsp), %xmm0
    mulsd   .LC_0_6(%rip), %xmm0
    movsd   %xmm0, 192(%rsp)
    movsd   152(%rsp), %xmm0
    mulsd   .LC_0_1(%rip), %xmm0
    movsd   %xmm0, 200(%rsp)

    # Compute sum of alphas
    movsd   160(%rsp), %xmm0
    addsd   168(%rsp), %xmm0
    addsd   176(%rsp), %xmm0
    movsd   %xmm0, 208(%rsp)       # sum_alpha_plus
    movsd   184(%rsp), %xmm0
    addsd   192(%rsp), %xmm0
    addsd   200(%rsp), %xmm0
    movsd   %xmm0, 216(%rsp)       # sum_alpha_minus

    # Compute omega+_k and omega-_k
    movsd   160(%rsp), %xmm0
    divsd   208(%rsp), %xmm0
    movsd   %xmm0, 224(%rsp)
    movsd   168(%rsp), %xmm0
    divsd   208(%rsp), %xmm0
    movsd   %xmm0, 232(%rsp)
    movsd   176(%rsp), %xmm0
    divsd   208(%rsp), %xmm0
    movsd   %xmm0, 240(%rsp)
    movsd   184(%rsp), %xmm0
    divsd   216(%rsp), %xmm0
    movsd   %xmm0, 248(%rsp)
    movsd   192(%rsp), %xmm0
    divsd   216(%rsp), %xmm0
    movsd   %xmm0, 256(%rsp)
    movsd   200(%rsp), %xmm0
    divsd   216(%rsp), %xmm0
    movsd   %xmm0, 264(%rsp)

    # Load f = flat[i]
    movq    %rax, %rdx
    shlq    $3, %rdx               # 8*i
    leaq    (%rcx, %rdx), %rax
    movsd   (%rax), %xmm0          # f

    # Compute u+ = f * sum(omega+_k * P_k) + (1-f) * qi
    movsd   224(%rsp), %xmm1
    movsd   56(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   232(%rsp), %xmm3
    movsd   64(%rsp), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm1
    movsd   240(%rsp), %xmm3
    movsd   72(%rsp), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm1
    mulsd   %xmm0, %xmm1           # f*sum
    movsd   %xmm0, %xmm2
    movsd   .LC_1_0(%rip), %xmm3
    subsd   %xmm2, %xmm3           # 1-f
    movsd   32(%rsp), %xmm4
    mulsd   %xmm4, %xmm3           # (1-f)*qi
    addsd   %xmm3, %xmm1
    movsd   %xmm1, 272(%rsp)       # store u+

    # Compute u- = f * sum(omega-_k * M_k) + (1-f) * qi
    movsd   248(%rsp), %xmm1
    movsd   80(%rsp), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   256(%rsp), %xmm3
    movsd   88(%rsp), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm1
    movsd   264(%rsp), %xmm3
    movsd   96(%rsp), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm0, %xmm2
    movsd   .LC_1_0(%rip), %xmm3
    subsd   %xmm2, %xmm3
    movsd   32(%rsp), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm1
    movsd   %xmm1, 280(%rsp)       # store u-

    # Check if (u+ - qi)*(qi - u-) <= 0
    movsd   272(%rsp), %xmm0
    movsd   32(%rsp), %xmm1
    subsd   %xmm1, %xmm0           # u+ - qi
    movsd   32(%rsp), %xmm1
    movsd   280(%rsp), %xmm2
    subsd   %xmm2, %xmm1           # qi - u-
    mulsd   %xmm1, %xmm0           # product
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Ldo_override
    jmp     .Lno_override

.Ldo_override:
    movsd   32(%rsp), %xmm0
    movsd   %xmm0, 272(%rsp)       # u+ = qi
    movsd   %xmm0, 280(%rsp)       # u- = qi

.Lno_override:
    # Store u- in qm[i][v] and u+ in qp[i][v]
    movq    %rcx, %rdi
    shlq    $3, %rdi               # 8*v
    movq    %rax, %rsi
    imulq   $56, %rsi, %rsi
    addq    %rdi, %rsi             # 56*i + 8*v
    movsd   280(%rsp), %xmm0
    leaq    (%r10, %rsi), %rax
    movsd   %xmm0, (%rax)
    movsd   272(%rsp), %xmm0
    leaq    (%r11, %rsi), %rax
    movsd   %xmm0, (%rax)

    # Next variable
    incq    %rcx
    cmpq    $7, %rcx
    jl      .Linner_loop

    # Next cell
    incq    %rax
    movq    288(%rsp), %rdx
    cmpq    %rax, %rdx
    jl      .Louter_loop

    # Clamping pass
    xorl    %eax, %eax             # i = 0

.Lclamp_loop:
    movq    %rax, %rdx
    imulq   $56, %rdx, %rdx        # 56*i
    xorl    %ecx, %ecx             # v = 0

.Lclamp_var_loop:
    movq    %rcx, %rdi
    shlq    $3, %rdi               # 8*v
    addq    %rdx, %rdi             # 56*i + 8*v
    cmpl    $0, %ecx
    je      .Lclamp_rho
    cmpl    $4, %ecx
    je      .Lclamp_pres
    jmp     .Lnext_clamp

.Lclamp_rho:
    movsd   264(%rsp), %xmm0       # smalldens
    leaq    (%r10, %rdi), %rax
    movsd   (%rax), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lskip_qm_rho
    movsd   %xmm0, (%rax)
.Lskip_qm_rho:
    leaq    (%r11, %rdi), %rax
    movsd   (%rax), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lskip_qp_rho
    movsd   %xmm0, (%rax)
.Lskip_qp_rho:
    jmp     .Lnext_clamp

.Lclamp_pres:
    movsd   256(%rsp), %xmm0       # smallpres
    leaq    (%r10, %rdi), %rax
    movsd   (%rax), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lskip_qm_pres
    movsd   %xmm0, (%rax)
.Lskip_qm_pres:
    leaq    (%r11, %rdi), %rax
    movsd   (%rax), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lskip_qp_pres
    movsd   %xmm0, (%rax)
.Lskip_qp_pres:
    jmp     .Lnext_clamp

.Lnext_clamp:
    incq    %rcx
    cmpq    $7, %rcx
    jl      .Lclamp_var_loop

    incq    %rax
    movq    288(%rsp), %rdx
    cmpq    %rax, %rdx
    jl      .Lclamp_loop

.Ldone:
    addq    $320, %rsp
    popq    %rbp
    ret

    .size   spark_weno, .-spark_weno
    .section .note.GNU-stack, "", @progbits
