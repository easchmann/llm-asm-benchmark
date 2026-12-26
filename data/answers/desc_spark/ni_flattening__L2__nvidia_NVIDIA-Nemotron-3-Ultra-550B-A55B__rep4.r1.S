.section .text
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    # Arguments: rdi = n, rsi = q, rdx = flat
    mov %rdi, %rcx            # loop counter = n
    test %rcx, %rcx
    jz .Lend
    mov %rsi, %r9             # base pointer = q (will advance by 56 each iteration)
    mov %rdx, %r8             # flat pointer

    # Load constants into XMM registers
    movapd .Lconst_mask(%rip), %xmm15   # absolute value mask
    movsd .Lconst_eta(%rip), %xmm8      # eta = 1e-99
    movsd .Lconst_0p85(%rip), %xmm9     # 0.85
    movsd .Lconst_0p75(%rip), %xmm10    # 0.75
    movsd .Lconst_0p1(%rip), %xmm11     # 0.1
    movsd .Lconst_0p5(%rip), %xmm12     # 0.5
    movsd .Lconst_1(%rip), %xmm13       # 1.0
    movsd .Lconst_0(%rip), %xmm14       # 0.0

.Lloop:
    # Delta_p = |p_{i+1} - p_{i-1}|
    movsd 200(%r9), %xmm0     # p_{i+1}
    movsd 88(%r9), %xmm1      # p_{i-1}
    subsd %xmm1, %xmm0        # p_{i+1} - p_{i-1}
    andpd %xmm15, %xmm0       # |Delta_p|
    movapd %xmm0, %xmm5       # save Delta_p in xmm5

    # denom = |p_{i+2} - p_{i-2}|
    movsd 256(%r9), %xmm1     # p_{i+2}
    movsd 32(%r9), %xmm2      # p_{i-2}
    subsd %xmm2, %xmm1        # p_{i+2} - p_{i-2}
    andpd %xmm15, %xmm1       # |p_{i+2} - p_{i-2}|
    maxsd %xmm8, %xmm1        # max(eta, denom)

    # b = Delta_p / max(eta, denom)
    divsd %xmm1, %xmm0        # xmm0 = b

    # Z = Delta_p / (gamma_i * p_i)
    movsd 152(%r9), %xmm2     # gamma_i
    movsd 144(%r9), %xmm3     # p_i
    mulsd %xmm3, %xmm2        # gamma_i * p_i
    divsd %xmm2, %xmm5        # xmm5 = Z

    # a = max(0, min(1, (0.85 - b) / 0.1))
    movapd %xmm9, %xmm6       # 0.85
    subsd %xmm0, %xmm6        # 0.85 - b
    divsd %xmm11, %xmm6       # (0.85 - b) / 0.1
    minsd %xmm13, %xmm6       # min(1, ...)
    maxsd %xmm14, %xmm6       # max(0, ...) -> a in xmm6

    # f = (u_{i+1} < u_i) ? max(a, min(1, (0.75 - Z) / 0.5)) : 1
    movsd 176(%r9), %xmm3     # u_{i+1}
    movsd 120(%r9), %xmm4     # u_i
    ucomisd %xmm4, %xmm3      # compare u_{i+1} - u_i
    jnb .Lelse                # jump if u_{i+1} >= u_i

    # then branch: u_{i+1} < u_i
    movapd %xmm10, %xmm7      # 0.75
    subsd %xmm5, %xmm7        # 0.75 - Z
    divsd %xmm12, %xmm7       # (0.75 - Z) / 0.5
    minsd %xmm13, %xmm7       # min(1, ...)
    maxsd %xmm6, %xmm7        # max(a, ...) -> f in xmm7
    jmp .Lstore

.Lelse:
    movapd %xmm13, %xmm7      # f = 1.0

.Lstore:
    movsd %xmm7, (%r8)        # store flat[i]

    # advance to next cell
    add $56, %r9              # base += 56 (7*sizeof(double))
    add $8, %r8               # flat += sizeof(double)
    dec %rcx
    jnz .Lloop

.Lend:
    ret

.size ni_flattening, .-ni_flattening

.section .rodata
.align 16
.Lconst_mask:
    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.Lconst_eta:
    .double 1e-99
.Lconst_0p85:
    .double 0.85
.Lconst_0p75:
    .double 0.75
.Lconst_0p1:
    .double 0.1
.Lconst_0p5:
    .double 0.5
.Lconst_1:
    .double 1.0
.Lconst_0:
    .double 0.0
