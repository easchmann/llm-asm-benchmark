    .text
    .globl spark_flattening
    .type spark_flattening, @function

    # Constants
    .LC0: .double 1e-99
    .LC1: .double 0.85
    .LC2: .double 0.75
    .LC3: .double 0.25
    .LC4: .double 0.1     # 0.85 - 0.75
    .LC5: .double 0.5     # 0.75 - 0.25
    .LC6: .double 0x7fffffffffffffff, 0x7fffffffffffffff  # fabs mask
    .LC7: .double 0.0
    .LC8: .double 1.0

spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11
    pushq %r10
    pushq %r9
    pushq %r8

    # Load constants into xmm registers
    movsd .LC0, %xmm15    # eta = 1e-99
    movsd .LC1, %xmm14    # 0.85
    movsd .LC2, %xmm13    # 0.75
    movsd .LC3, %xmm12    # 0.25
    movsd .LC4, %xmm11    # 0.1
    movsd .LC5, %xmm10    # 0.5
    movapd .LC6, %xmm9    # fabs mask
    movsd .LC7, %xmm8     # 0.0
    movsd .LC8, %xmm7     # 1.0

    movq %rdi, %r13       # r13 = n
    xorl %ecx, %ecx       # c = i = 0

.Lmain_loop:
    # Compute flat[i] = min(f_{i-1}, f_i, f_{i+1})
    # Compute f_{i-1}
    movl %ecx, %r8d
    subq $1, %r8          # r8 = j = i-1
    call .Lcompute_fj
    movapd %xmm0, %xmm0   # f_{i-1} in xmm0

    # Compute f_i
    movl %ecx, %r8d
    call .Lcompute_fj
    movapd %xmm0, %xmm1   # f_i in xmm1

    # Compute f_{i+1}
    movl %ecx, %r8d
    addq $1, %r8          # r8 = j = i+1
    call .Lcompute_fj
    movapd %xmm0, %xmm2   # f_{i+1} in xmm2

    # flat[i] = min(xmm0, xmm1, xmm2)
    minsd %xmm1, %xmm0
    minsd %xmm2, %xmm0
    movl %ecx, %r15d
    leaq 8*(%rdx,%r15,8), %r14
    movsd %xmm0, 0*(%r14)

    # Next i
    addl $1, %ecx
    cmpl %ecx, %r13d
    jl .Lmain_loop

    # Restore registers
    popq %r8
    popq %r9
    popq %r10
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    # Helper: compute f_j
    # Input: r8 = j
    # Output: xmm0 = f_j
    # Clobbers: r9, r10, r11, xmm0-xmm8
    .Lcompute_fj:
        leaq 7*(%r8,3), %r9    # r9 = 7*(j+3), base index for cell j

        # dp1 = |p_{j+1} - p_{j-1}| = |q[r9+11] - q[r9-3]|
        movsd 88*(%rsi,%r9), %xmm0    # p_{j+1} = q[r9+11]
        movsd -24*(%rsi,%r9), %xmm1   # p_{j-1} = q[r9-3]
        subsd %xmm1, %xmm0
        movapd %xmm0, %xmm2
        andpd %xmm9, %xmm2
        movapd %xmm2, %xmm3            # dp1 in xmm3

        # dp2 = |p_{j+2} - p_{j-2}| = |q[r9+18] - q[r9-10]|
        movsd 144*(%rsi,%r9), %xmm0    # p_{j+2} = q[r9+18]
        movsd -80*(%rsi,%r9), %xmm1    # p_{j-2} = q[r9-10]
        subsd %xmm1, %xmm0
        movapd %xmm0, %xmm4
        andpd %xmm9, %xmm4
        maxsd %xmm15, %xmm4            # max(eta, dp2)

        # b = dp1 / max(eta, dp2)
        movapd %xmm3, %xmm5
        divsd %xmm4, %xmm5             # b in xmm5

        # Z = dp1 / (gamma_j * p_j)
        movsd 32*(%rsi,%r9), %xmm0     # p_j = q[r9+4]
        movsd 40*(%rsi,%r9), %xmm1     # gamma_j = q[r9+5]
        mulsd %xmm0, %xmm1              # gamma_j * p_j
        movapd %xmm3, %xmm6
        divsd %xmm1, %xmm6              # Z in xmm6

        # a = max(0, min(1, (0.85-b)/0.1))
        movapd %xmm14, %xmm0            # 0.85
        subsd %xmm5, %xmm0              # 0.85 - b
        divsd %xmm11, %xmm0             # / 0.1
        maxsd %xmm8, %xmm0              # max(0, ...)
        minsd %xmm7, %xmm0              # min(1, ...)
        movapd %xmm0, %xmm8             # save a in xmm8

        # Check if u_{j+1} < u_{j-1}
        # u_{j+1} = q[r9+8] (x-velocity of cell j+1)
        # u_{j-1} = q[r9-6] (x-velocity of cell j-1)
        movsd 64*(%rsi,%r9), %xmm0      # u_{j+1}
        movsd -48*(%rsi,%r9), %xmm1     # u_{j-1}
        comisd %xmm1, %xmm0
        sbb %eax, %eax
        jae .Lno_z_branch                # if u_{j+1} >= u_{j-1}, f_j = 1

        # f_j = max(a, min(1, (0.75-Z)/0.5))
        movapd %xmm13, %xmm0            # 0.75
        subsd %xmm6, %xmm0              # 0.75 - Z
        divsd %xmm10, %xmm0             # / 0.5
        maxsd .LC7, %xmm0               # max(0, ...)
        minsd .LC8, %xmm0               # min(1, ...)
        maxsd %xmm8, %xmm0              # max(a, ...)
        ret

    .Lno_z_branch:
        movsd .LC8, %xmm0                # f_j = 1
        ret

    .size spark_flattening, .-spark_flattening
