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

    # Constants
    movabs  $0x3FE0000000000000, %r12   # 0.5
    movabs  $0x3FB999999999999A, %r13   # 0.1
    movabs  $0x8000000000000000, %r14   # sign mask

    cmpq    $0, %rbx
    jle     .Lret

    xorl    %eax, %eax        # i = 0

.Lloop:
    movslq  %eax, %rcx        # rcx = i (64-bit)
    leaq    56(%rsi, %rcx, 8), %r15   # base_im1: q[7*(i-1+1)] = q[7*i], offset = 56*i bytes
    leaq    56(%r15), %rbp            # base_i: offset = 56*(i+1) bytes
    # base_ip1 = r15 + 112 bytes, use directly with offsets

    # p_min: p at offset 32 in each cell
    movsd   32(%r15), %xmm0       # p_im1
    movsd   32(%rbp), %xmm2       # p_i
    movsd   144(%r15), %xmm3      # p_ip1
    minsd   %xmm3, %xmm0
    minsd   %xmm2, %xmm0          # p_min

    # D_i = 0.5*(u_ip1 - u_im1), u at offset 8
    movsd   8(%r15), %xmm5        # u_im1
    movsd   120(%r15), %xmm6      # u_ip1
    subsd   %xmm5, %xmm6
    movq    %r12, %xmm7           # 0.5
    mulsd   %xmm7, %xmm6          # D_i

    # G_i = |0.5*(p_ip1 - p_im1)|
    movsd   32(%r15), %xmm5       # p_im1
    movsd   144(%r15), %xmm2      # p_ip1
    subsd   %xmm5, %xmm2
    mulsd   %xmm7, %xmm2
    movq    %r14, %xmm3
    xorps   %xmm3, %xmm2          # G_i

    # Save p_min
    movupd  %xmm0, %xmm3          # xmm3 = p_min

    # c_im1: gamma at offset 40, p at offset 32, rho at offset 0
    movsd   40(%r15), %xmm5
    movsd   32(%r15), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   (%r15), %xmm7
    maxsd   %xmm1, %xmm7
    divsd   %xmm7, %xmm5
    sqrtsd  %xmm5, %xmm5          # c_im1

    # c_i
    movsd   40(%rbp), %xmm6
    movsd   32(%rbp), %xmm7
    mulsd   %xmm7, %xmm6
    movsd   (%rbp), %xmm0
    maxsd   %xmm1, %xmm0
    divsd   %xmm0, %xmm6
    sqrtsd  %xmm6, %xmm6          # c_i

    # c_ip1
    movsd   176(%r15), %xmm7
    movsd   144(%r15), %xmm0
    mulsd   %xmm0, %xmm7
    movsd   112(%r15), %xmm5
    maxsd   %xmm1, %xmm5
    divsd   %xmm5, %xmm7
    sqrtsd  %xmm7, %xmm7          # c_ip1

    # c_min
    minsd   %xmm7, %xmm5
    minsd   %xmm6, %xmm5          # c_min in xmm5

    # Cond1: G_i >= 0.5*p_min
    movupd  %xmm3, %xmm0          # p_min
    mulsd   %xmm7, %xmm0          # 0.5 * p_min
    comisd  %xmm0, %xmm2
    jl      .Lno_shock

    # Cond2: D_i <= -0.1*c_min
    movq    %r13, %xmm0           # 0.1
    mulsd   %xmm5, %xmm0
    movq    %r14, %xmm7
    xorps   %xmm7, %xmm0          # -0.1*c_min
    comisd  %xmm0, %xmm6
    ja      .Lno_shock

    movl    $1, %eax
    jmp     .Lstore

.Lno_shock:
    xorl    %eax, %eax

.Lstore:
    movq    %rax, 0(%rdx, %rcx, 8)
    incq    %rax
    cmpq    %rbx, %rax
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
