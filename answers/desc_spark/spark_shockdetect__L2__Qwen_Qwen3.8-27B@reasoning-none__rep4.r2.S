# spark_shockdetect - x86-64 Linux, System V ABI
# GNU assembler, AT&T syntax, SSE2

.text
.globl spark_shockdetect
.type spark_shockdetect, @function

spark_shockdetect:
    # rdi=n, rsi=q, xmm0=tiny, rdx=shock
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    movq    %rdi, %rbx        # n
    movsd   %xmm0, %xmm1      # tiny

    # Constants: 0.5, 0.1, sign mask
    movabs  $0x3FE0000000000000, %r12   # 0.5
    movabs  $0x3FB999999999999A, %r13   # 0.1
    movabs  $0x8000000000000000, %r14   # sign mask (for absolute value)

    cmpq    $0, %rbx
    jle     .Lret

    xorl    %eax, %eax        # i = 0

.Lloop:
    movslq  %eax, %rcx        # rcx = i (64-bit)
    # Cell i-1: q[7*(i-1+1)+v] = q[7*i+v], byte offset = 56*i
    # Cell i:   q[7*i+v], byte offset = 56*i + 56
    # Cell i+1: q[7*(i+1)+v] = q[7*i+7+v], byte offset = 56*i + 112
    leaq    56(%rsi, %rcx, 8), %r15   # base for cell i-1

    # Load p for three cells (offset 32 in each cell)
    movsd   32(%r15), %xmm0       # p_im1
    movsd   88(%r15), %xmm2       # p_i  (32+56)
    movsd   144(%r15), %xmm3      # p_ip1 (32+112)

    # p_min = min(p_im1, p_i, p_ip1)
    minsd   %xmm3, %xmm0
    minsd   %xmm2, %xmm0          # p_min in xmm0

    # Save p_min
    movupd  %xmm0, %xmm3          # xmm3 = p_min

    # Load u for three cells (offset 8 in each cell)
    movsd   8(%r15), %xmm5        # u_im1
    movsd   64(%r15), %xmm6       # u_i  (8+56)
    movsd   120(%r15), %xmm7      # u_ip1 (8+112)

    # D_i = 0.5*(u_ip1 - u_im1)
    subsd   %xmm5, %xmm7          # u_ip1 - u_im1
    movq    %r12, %xmm0           # 0.5
    mulsd   %xmm0, %xmm7          # D_i in xmm7

    # G_i = |0.5*(p_ip1 - p_im1)|
    movsd   32(%r15), %xmm5       # p_im1
    movsd   144(%r15), %xmm2      # p_ip1
    subsd   %xmm5, %xmm2          # p_ip1 - p_im1
    movq    %r12, %xmm0           # 0.5
    mulsd   %xmm0, %xmm2          # 0.5*(p_ip1-p_im1)
    movq    %r14, %xmm0           # sign mask
    xorps   %xmm0, %xmm2          # G_i = abs(...)

    # Now compute c for each cell: c = sqrt(gamma * p / max(rho, tiny))
    # tiny is in xmm1

    # c_im1: rho at 0, p at 32, gamma at 40 in cell i-1 (base r15)
    movsd   40(%r15), %xmm5       # gamma_im1
    movsd   32(%r15), %xmm6       # p_im1
    mulsd   %xmm6, %xmm5          # gamma * p
    movsd   (%r15), %xmm7         # rho_im1
    maxsd   %xmm1, %xmm7          # max(rho_im1, tiny)
    divsd   %xmm7, %xmm5          # (gamma*p)/max(rho,tiny)
    sqrtsd  %xmm5, %xmm5          # c_im1

    # c_i: rho at 56, p at 88, gamma at 96 in cell i (base r15)
    movsd   96(%r15), %xmm6       # gamma_i
    movsd   88(%r15), %xmm7       # p_i
    mulsd   %xmm7, %xmm6          # gamma * p
    movsd   56(%r15), %xmm0       # rho_i
    maxsd   %xmm1, %xmm0          # max(rho_i, tiny)
    divsd   %xmm0, %xmm6          # (gamma*p)/max(rho,tiny)
    sqrtsd  %xmm6, %xmm6          # c_i

    # c_ip1: rho at 112, p at 144, gamma at 152 in cell i+1 (base r15)
    movsd   152(%r15), %xmm7      # gamma_ip1
    movsd   144(%r15), %xmm5      # p_ip1
    mulsd   %xmm5, %xmm7          # gamma * p
    movsd   112(%r15), %xmm6      # rho_ip1
    maxsd   %xmm1, %xmm6          # max(rho_ip1, tiny)
    divsd   %xmm6, %xmm7          # (gamma*p)/max(rho,tiny)
    sqrtsd  %xmm7, %xmm7          # c_ip1

    # c_min = min(c_im1, c_i, c_ip1)
    minsd   %xmm7, %xmm5          # min(c_im1, c_ip1)
    minsd   %xmm6, %xmm5          # min(that, c_i) => c_min in xmm5

    # Cond1: G_i >= 0.5 * p_min
    movupd  %xmm3, %xmm0          # p_min
    movq    %r12, %xmm6           # 0.5
    mulsd   %xmm6, %xmm0          # 0.5 * p_min
    comisd  %xmm0, %xmm2          # compare G_i (xmm2) with 0.5*p_min (xmm0)
    jl      .Lno_shock            # if G_i < 0.5*p_min, no shock

    # Cond2: D_i <= -0.1 * c_min
    movq    %r13, %xmm0           # 0.1
    mulsd   %xmm5, %xmm0          # 0.1 * c_min
    movq    %r14, %xmm6           # sign mask
    xorps   %xmm6, %xmm0          # -0.1 * c_min
    comisd  %xmm0, %xmm7          # compare D_i (xmm7) with -0.1*c_min (xmm0)
    ja      .Lno_shock            # if D_i > -0.1*c_min, no shock

    # Both conditions met: shock = 1
    movl    $1, %eax
    jmp     .Lstore

.Lno_shock:
    xorl    %eax, %eax

.Lstore:
    movq    %rax, 0(%rdx, %rcx, 8)
    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .Lloop

.Lret:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size spark_shockdetect, .-spark_shockdetect
