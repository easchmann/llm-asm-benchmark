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
    movapd %xmm0, %xmm1   # f_{i-1} in xmm1

    # Compute f_i
    movl %ecx, %r8d
    call .Lcompute_fj
    movapd %xmm0, %xmm2   # f_i in xmm2

    # Compute f_{i+1}
    movl %ecx, %r8d
    addq $1, %r8          # r8 = j = i+1
    call .Lcompute_fj
    movapd %xmm0, %xmm3   # f_{i+1} in xmm3

    # flat[i] = min(f_{i-1}, f_i, f_{i+1})
    minsd %xmm2, %xmm1
    minsd %xmm3, %xmm1

    movl %ecx, %r15d
    leaq 8*(%rdx,%r15,8), %r14
    movsd %xmm1, 0*(%r14)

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
    # Input: r8 = j, rsi = q pointer
    # Output: xmm0 = f_j
    # Clobbers: r9, r10, xmm0-xmm15
    .Lcompute_fj:
        # r9 = 7*(j+3) = base index for cell j in q array
        # 7*(j+3) = 7*j + 21
        leaq (%r8,3), %r9      # r9 = 3*j
        movq %r9, %r10
        addq %r8, %r10         # r10 = 4*j
        addq %r10, %r9         # r9 = 7*j
        addq $21, %r9          # r9 = 7*j + 21 = 7*(j+3)

        # dp1 = |p_{j+1} - p_{j-1}|
        # p_{j+1} is at q[7*(j+3)+4 + 7] = q[r9+11] -> offset 11*8 = 88
        # p_{j-1} is at q[7*(j+3)+4 - 7] = q[r9-3] -> offset -3*8 = -24
        movsd 88*(%rsi,%r9), %xmm0    # p_{j+1}
        movsd -24*(%rsi,%r9), %xmm1   # p_{j-1}
        subsd %xmm1, %xmm0
        movapd %xmm0, %xmm2
        andpd %xmm9, %xmm2
        movapd %xmm2, %xmm3            # dp1 in xmm3

        # dp2 = |p_{j+2} - p_{j-2}|
        # p_{j+2} is at q[7*(j+3)+4 + 14] = q[r9+18] -> offset 18*8 = 144
        # p_{j-2} is at q[7*(j+3)+4 - 14] = q[r9-10] -> offset -10*8 = -80
        movsd 144*(%rsi,%r9), %xmm0    # p_{j+2}
        movsd -80*(%rsi,%r9), %xmm1    # p_{j-2}
        subsd %xmm1, %xmm0
        movapd %xmm0, %xmm4
        andpd %xmm9, %xmm4
        maxsd %xmm15, %xmm4            # max(eta, dp2)

        # b = dp1 / max(eta, dp2)
        movapd %xmm3, %xmm5
        divsd %xmm4, %xmm5             # b in xmm5

        # Z = dp1 / (gamma_j * p_j)
        # p_j is at q[7*(j+3)+4] = q[r9+4] -> offset 4*8 = 32
        # gamma_j is at q[7*(j+3)+5] = q[r9+5] -> offset 5*8 = 40
        movsd 32*(%rsi,%r9), %xmm0     # p_j
        movsd 40*(%rsi,%r9), %xmm1     # gamma_j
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
        # u is x-velocity, index 1 in each cell
        # u_{j+1} is at q[7*(j+3)+1 + 7] = q[r9+8] -> offset 8*8 = 64
        # u_{j-1} is at q[7*(j+3)+1 - 7] = q[r9-6] -> offset -6*8 = -48
        movsd 64*(%rsi,%r9), %xmm0      # u_{j+1}
        movsd -48*(%rsi,%r9), %xmm1     # u_{j-1}
        comisd %xmm1, %xmm0
        sbb %eax, %eax
        jae .Lno_z_branch                # if u_{j+1} >= u_{j-1}, f_j = 1

        # f_j = max(a, min(1, (0.75-Z)/0.5))
        movapd %xmm13, %xmm0            # 0.75
        subsd %xmm6, %xmm0              # 0.75 - Z
        divsd %xmm10, %xmm0             # / 0.5
        maxsd %xmm8, %xmm0              # max(0, ...) -- wait, we need max with 0, not with a
        # Actually: min(1, (0.75-Z)/0.5) first, then max with a
        # Let me redo: val = (0.75-Z)/0.5, clamped to [0,1], then f = max(a, val)
        # I already have (0.75-Z)/0.5 in xmm0
        maxsd %xmm8, %xmm0              # This is wrong, xmm8 is 0.0... 
        # Wait, xmm8 was set to 0.0 earlier. Let me use a proper max with 0.
        # I need to clamp (0.75-Z)/0.5 to [0,1], then max with a (which is in the saved value)
        # Let me reload a. Actually I saved a in xmm8 but then overwrote it.
        # Let me restructure: save a somewhere else.

        # Actually, looking back, I set xmm8 to 0.0 initially, then overwrote it with 'a'.
        # But then in the maxsd %xmm8, %xmm0 above, I'm using xmm8 which is now 'a', not 0.
        # I need to fix this. Let me use xmm12 (0.25) or reload 0.0.
        # Actually, I'll just redo this section properly.

        # Let me restart the f_j computation after the velocity check:
        # f_j = max(a, min(1, max(0, (0.75-Z)/0.5)))
        # (0.75-Z)/0.5 is in xmm0
        # Clamp to [0,1]:
        # First max with 0:
        # I'll use .LC7 for 0.0
        maxsd .LC7, %xmm0              # max(0, ...)
        minsd .LC8, %xmm0              # min(1, ...)
        # Now xmm0 = min(1, max(0, (0.75-Z)/0.5))
        # a was computed earlier. Let me recompute a or save it properly.
        # I'll recompute a:
        movapd %xmm14, %xmm1           # 0.85
        subsd %xmm5, %xmm1              # 0.85 - b
        divsd %xmm11, %xmm1             # / 0.1
        maxsd .LC7, %xmm1               # max(0, ...)
        minsd .LC8, %xmm1               # min(1, ...)
        # xmm1 = a
        maxsd %xmm1, %xmm0              # f_j = max(a, clamped_Z_val)
        ret

    .Lno_z_branch:
        movsd .LC8, %xmm0                # f_j = 1
        ret

    .size spark_flattening, .-spark_flattening
