# spark_weno - WENO-Z reconstruction
# void spark_weno(long n, const double *q, const double *flat, double smalldens, double smallpres, double *qm, double *qp)

    .file   "spark_weno.s"
    .globl  spark_weno
    .type   spark_weno, @function

    .section .rodata
    .align 8
.LC_1_3:
    .double 1.0/3.0
.LC_5_6:
    .double 5.0/6.0
.LC_1_6:
    .double 1.0/6.0
.LC_7_6:
    .double 7.0/6.0
.LC_11_6:
    .double 11.0/6.0
.LC_0_1:
    .double 0.1
.LC_0_3:
    .double 0.3
.LC_0_6:
    .double 0.6
.LC_eps:
    .double 1e-36
.LC_13_12:
    .double 13.0/12.0
.LC_1_4:
    .double 0.25
.LC_1_0:
    .double 1.0
.LC_signmask:
    .double 0x7FFFFFFFFFFFFFFF  # mask to clear sign bit

    .text

spark_weno:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $64, %rsp

    # System V calling convention:
    # arg0 (n): rdi
    # arg1 (q): rsi
    # arg2 (flat): rdx
    # arg3 (smalldens): rcx
    # arg4 (smallpres): r8
    # arg5 (qm): r9
    # arg6 (qp): [rbp+8]

    # Save arguments
    movq    %rdi, 56(%rsp)   # n
    movq    %rsi, 48(%rsp)   # q
    movq    %rdx, 40(%rsp)   # flat
    movq    %rcx, 32(%rsp)   # smalldens (double)
    movq    %r8,  24(%rsp)   # smallpres (double)
    movq    %r9,  16(%rsp)   # qm
    movq    8(%rbp), 8(%rsp) # qp (7th arg)

    # Load n to check for early exit
    movq    56(%rsp), %rax
    cmpq    $0, %rax
    je      .Ldone

    # Set up pointers
    movq    48(%rsp), %rbx     # rbx = q
    movq    40(%rsp), %rcx     # rcx = flat
    movq    16(%rsp), %r8      # r8 = qm
    movq    8(%rsp),  %r9      # r9 = qp
    movq    32(%rsp), %xmm0    # xmm0 = smalldens
    movq    %xmm0, 0(%rsp)
    movq    24(%rsp), %xmm0    # xmm0 = smallpres
    movq    %xmm0, 8(%rsp)

    # Pre-load constants into memory (will be used frequently)
    # Actually, let's load them as needed to save registers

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
    sall    $3, %rdi           # rdi = 8*v
    addq    %rdx, %rdi         # rdi = 56*i + 8*v

    # Load q values for cells i-2, i-1, i, i+1, i+2 for variable v
    # q_{i-2}[v] = q[rdi]
    # q_{i-1}[v] = q[rdi + 56]
    # q_i[v]     = q[rdi + 112]
    # q_{i+1}[v] = q[rdi + 168]
    # q_{i+2}[v] = q[rdi + 224]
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
    # First term: qim2 - 2*qim1 + qi
    movsd   24(%rsp), %xmm5
    addsd   24(%rsp), %xmm5        # 2*qim1
    movsd   16(%rsp), %xmm6
    subsd   %xmm5, %xmm6           # qim2 - 2*qim1
    addsd   32(%rsp), %xmm6        # qim2 - 2*qim1 + qi
    mulsd   %xmm6, %xmm6           # square
    mulsd   .LC_13_12(%rip), %xmm6 # * 13/12
    # Second term: qim2 - 4*qim1 + 3*qi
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
    # Second term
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
    # Second term: 3*qi - 4*qip1 + qip2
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
    # Absolute value: clear sign bit
    # For double, we can use andpd with mask
    # Load mask
    movq    .LC_signmask(%rip), %xmm6
    andpd   %xmm6, %xmm5
    movsd   %xmm5, 128(%rsp)       # store tau5

    # Compute alpha factors
    # Load eps
    movsd   .LC_eps(%rip), %xmm6
    # factor1 = 1 + tau5/(beta1 + eps)
    movsd   104(%rsp), %xmm0
    addsd   %xmm6, %xmm0
    movsd   128(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   .LC_1_0(%rip), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, 136(%rsp)
    # factor2 = 1 + tau5/(beta2 + eps)
    movsd   112(%rsp), %xmm0
    addsd   %xmm6, %xmm0
    movsd   128(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .LC_1_0(%rip), %xmm1
    movsd   %xmm1, 144(%rsp)
    # factor3 = 1 + tau5/(beta3 + eps)
    movsd   120(%rsp), %xmm0
    addsd   %xmm6, %xmm0
    movsd   128(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   .LC_1_0(%rip), %xmm1
    movsd   %xmm1, 152(%rsp)

    # Compute alpha+_k and alpha-_k
    # alpha+_1 = 0.1 * factor1
    movsd   136(%rsp), %xmm0
    mulsd   .LC_0_1(%rip), %xmm0
    movsd   %xmm0, 160(%rsp)
    # alpha+_2 = 0.6 * factor2
    movsd   144(%rsp), %xmm0
    mulsd   .LC_0_6(%rip), %xmm0
    movsd   %xmm0, 168(%rsp)
    # alpha+_3 = 0.3 * factor3
    movsd   152(%rsp), %xmm0
    mulsd   .LC_0_3(%rip), %xmm0
    movsd   %xmm0, 176(%rsp)
    # alpha-_1 = 0.3 * factor1
    movsd   136(%rsp), %xmm0
    mulsd   .LC_0_3(%rip), %xmm0
    movsd   %xmm0, 184(%rsp)
    # alpha-_2 = 0.6 * factor2
    movsd   144(%rsp), %xmm0
    mulsd   .LC_0_6(%rip), %xmm0
    movsd   %xmm0, 192(%rsp)
    # alpha-_3 = 0.1 * factor3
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

    # Compute omega+_k = alpha+_k / sum_alpha_plus
    movsd   160(%rsp), %xmm0
    divsd   208(%rsp), %xmm0
    movsd   %xmm0, 224(%rsp)
    movsd   168(%rsp), %xmm0
    divsd   208(%rsp), %xmm0
    movsd   %xmm0, 232(%rsp)
    movsd   176(%rsp), %xmm0
    divsd   208(%rsp), %xmm0
    movsd   %xmm0, 240(%rsp)
    # Compute omega-_k = alpha-_k / sum_alpha_minus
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
    sall    $3, %rdx               # 8*i
    leaq    (%rcx, %rdx), %rax
    movsd   (%rax), %xmm0          # f

    # Compute u+ = f * sum(omega+_k * P_k) + (1-f) * qi
    # sum = omega+_1*P1 + omega+_2*P2 + omega+_3*P3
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
    # u+ = f*sum + (1-f)*qi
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
    # u- = f*sum + (1-f)*qi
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
    # Check if product <= 0
    # Use ucomisd to compare with 0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    # If product <= 0, then CF or ZF is set (for ordered comparison)
    # Actually, ucomisd src, dst: compares dst with src
    # ucomisd %xmm1, %xmm0: compares xmm0 with 0
    # CF=1 if xmm0 > 0, ZF=1 if xmm0 == 0
    # We want: if xmm0 <= 0, i.e., NOT (xmm0 > 0) and NOT (xmm0 < 0 and not zero)
    # Simpler: if CF is clear and (ZF or SF is clear)... this is getting complex
    # Let's use: if product <= 0, jump to override
    # ucomisd sets: CF=1 if xmm0 > 0, ZF=1 if xmm0 == 0
    # So if CF=0 and ZF=1, or CF=0 and ZF=0 and SF=1 (negative), then <= 0
    # Actually, for product <= 0: either product == 0 (ZF=1) or product < 0 (SF=1, ZF=0)
    # So: if ZF=1 or (SF=1 and ZF=0), override
    jz      .Ldo_override
    js      .Ldo_override
    jmp     .Lno_override

.Ldo_override:
    movsd   32(%rsp), %xmm0
    movsd   %xmm0, 272(%rsp)       # u+ = qi
    movsd   %xmm0, 280(%rsp)       # u- = qi

.Lno_override:
    # Store u- in qm[i][v] and u+ in qp[i][v]
    # qm[i][v] = qm + 56*i + 8*v
    # qp[i][v] = qp + 56*i + 8*v
    # We already have rdx = 8*i from earlier, but let's recompute to be safe
    movq    %rax, %rdx
    # Wait, rax was used for flat[i], so 8*i was in rdx before that
    # Let's recompute: 56*i + 8*v
    movq    %rcx, %rdi             # v
    sall    $3, %rdi               # 8*v
    # Need 56*i: i is in eax
    movq    %rax, %rsi
    imulq   $56, %rsi, %rsi
    addq    %rdi, %rsi             # 56*i + 8*v
    # Store u- in qm
    movsd   280(%rsp), %xmm0
    leaq    (%r8, %rsi), %rax
    movsd   %xmm0, (%rax)
    # Store u+ in qp
    movsd   272(%rsp), %xmm0
    leaq    (%r9, %rsi), %rax
    movsd   %xmm0, (%rax)

    # Next variable
    incq    %rcx
    cmpq    $7, %rcx
    jl      .Linner_loop

    # Next cell
    incq    %rax
    movq    56(%rsp), %rdx
    cmpq    %rax, %rdx
    jl      .Louter_loop

    # Clamping pass: for each cell i and variable v, if v==0 (rho) or v==4 (pressure), clamp
    xorl    %eax, %eax             # i = 0

.Lclamp_loop:
    movq    %rax, %rdx
    imulq   $56, %rdx, %rdx        # 56*i
    xorl    %ecx, %ecx             # v = 0

.Lclamp_var_loop:
    movq    %rcx, %rdi
    sall    $3, %rdi               # 8*v
    addq    %rdx, %rdi             # 56*i + 8*v
    # Check if v==0 (rho) or v==4 (pressure)
    cmpl    $0, %ecx
    je      .Lclamp_rho
    cmpl    $4, %ecx
    je      .Lclamp_pres
    jmp     .Lnext_clamp

.Lclamp_rho:
    # Clamp rho in qm and qp
    movsd   0(%rsp), %xmm0         # smalldens
    leaq    (%r8, %rdi), %rax
    movsd   (%rax), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lskip_qm_rho
    movsd   %xmm0, (%rax)
.Lskip_qm_rho:
    leaq    (%r9, %rdi), %rax
    movsd   (%rax), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lskip_qp_rho
    movsd   %xmm0, (%rax)
.Lskip_qp_rho:
    jmp     .Lnext_clamp

.Lclamp_pres:
    # Clamp pressure in qm and qp
    movsd   8(%rsp), %xmm0         # smallpres
    leaq    (%r8, %rdi), %rax
    movsd   (%rax), %xmm1
    comisd  %xmm0, %xmm1
    jae     .Lskip_qm_pres
    movsd   %xmm0, (%rax)
.Lskip_qm_pres:
    leaq    (%r9, %rdi), %rax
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
    movq    56(%rsp), %rdx
    cmpq    %rax, %rdx
    jl      .Lclamp_loop

.Ldone:
    addq    $64, %rsp
    popq    %rbp
    ret

    .size   spark_weno, .-spark_weno
    .section .note.GNU-stack, "", @progbits
