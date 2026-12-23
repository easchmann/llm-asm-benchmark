.section .text
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    pushq %rbx

    # Load constants into XMM registers
    movsd eta(%rip), %xmm8
    movsd c0_85(%rip), %xmm9
    movsd c0_75(%rip), %xmm10
    movsd c0_25(%rip), %xmm11
    movsd c1(%rip), %xmm12
    movsd c0(%rip), %xmm13
    movsd c0_10(%rip), %xmm14
    movsd c0_50(%rip), %xmm15
    movsd abs_mask(%rip), %xmm7

    # Loop index i = 0
    xorq %rbx, %rbx

    # Base address for cell 0: q + 14*8 = q + 112
    leaq 112(%rsi), %r9

.Lloop:
    # Delta_p = |p_{i+1} - p_{i-1}|
    movsd -24(%r9), %xmm0     # p_{i-1}
    movsd 88(%r9), %xmm1      # p_{i+1}
    subsd %xmm0, %xmm1
    andpd %xmm7, %xmm1        # |p_{i+1} - p_{i-1}| -> xmm1

    # denom_b = |p_{i+2} - p_{i-2}|
    movsd -80(%r9), %xmm0     # p_{i-2}
    movsd 144(%r9), %xmm2     # p_{i+2}
    subsd %xmm0, %xmm2
    andpd %xmm7, %xmm2        # |p_{i+2} - p_{i-2}| -> xmm2

    # max(eta, denom_b)
    maxsd %xmm8, %xmm2

    # b = Delta_p / max(eta, denom_b)
    movsd %xmm1, %xmm0        # save Delta_p in xmm0
    divsd %xmm2, %xmm1        # xmm1 = b

    # Z = Delta_p / (gamma_i * p_i)
    movsd 32(%r9), %xmm2      # p_i
    movsd 40(%r9), %xmm3      # gamma_i
    mulsd %xmm2, %xmm3        # gamma_i * p_i
    divsd %xmm3, %xmm0        # xmm0 = Z

    # a = max(0, min(1, (0.85 - b) / 0.10))
    movsd %xmm9, %xmm2        # 0.85
    subsd %xmm1, %xmm2        # 0.85 - b
    divsd %xmm14, %xmm2       # / 0.10
    minsd %xmm12, %xmm2       # min(1)
    maxsd %xmm13, %xmm2       # max(0) -> a in xmm2

    # u_{i+1} < u_i ?
    movsd 8(%r9), %xmm3       # u_i
    movsd 64(%r9), %xmm4      # u_{i+1}
    ucomisd %xmm3, %xmm4      # compare u_{i+1} (xmm4) and u_i (xmm3): xmm4 - xmm3
    jb .Lcompute_f            # if u_{i+1} < u_i

    # f = 1
    movsd %xmm12, %xmm5
    jmp .Lstore_f

.Lcompute_f:
    # f = max(a, min(1, (0.75 - Z) / 0.50))
    movsd %xmm10, %xmm3       # 0.75
    subsd %xmm0, %xmm3        # 0.75 - Z
    divsd %xmm15, %xmm3       # / 0.50
    minsd %xmm12, %xmm3       # min(1)
    maxsd %xmm2, %xmm3        # max(a, ...) -> f in xmm3
    movsd %xmm3, %xmm5

.Lstore_f:
    movsd %xmm5, (%rdx,%rbx,8) # flat[i] = f

    # Next iteration
    addq $1, %rbx
    addq $56, %r9
    cmpq %rdi, %rbx
    jne .Lloop

    popq %rbx
    ret

.section .rodata
.align 32
eta: .double 1e-99
c0_85: .double 0.85
c0_75: .double 0.75
c0_25: .double 0.25
c1: .double 1.0
c0: .double 0.0
c0_10: .double 0.10
c0_50: .double 0.50
abs_mask: .quad 0x7FFFFFFFFFFFFFFF
