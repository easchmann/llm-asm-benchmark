    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    # rdi = n (long)
    # rsi = q (const double*)
    # rdx = flat (double*)

    # q layout: 7 doubles per cell, cell i data at q + 7*(i+2)*8
    # We will need indices i-2, i-1, i, i+1, i+2 for some computations.

    # Use ymm registers for AVX/AVX2.
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rcx = loop counter i (0..n-1)
    xorl %ecx, %ecx
    # r8 = n (for easier comparison)
    movq %rdi, %r8
    # r9 = q base
    movq %rsi, %r9
    # r10 = flat base
    movq %rdx, %r10

    # We'll precompute some constants.
    # eta = 1e-99, store in a register or memory.
    movabsq $0x1A7E3F1A7E3F1A7E, %rax   # double ~1e-99 approximation
    pushq %rax
    movsd (%rsp), %xmm15               # xmm15 = 1e-99
    addq $8, %rsp

    # Some constant masks for min/max? We just use SSE instructions.

loop_start:
    cmpq %r8, %rcx
    jge loop_end

    # Compute base addresses for i-2, i-1, i, i+1, i+2 cells
    # We have q base + 7 * 8 * (cell_num+2)
    # For cell k, offset = 56 * (k+2)
    # Let's compute using r11 = offset for i, etc.

    movq %rcx, %r11        # i
    imulq $56, %r11        # 56*i
    # offset i-2 = 56*(i)  (since cell i-2 index is i in q array, st q+56*i)
    leaq (%r9,%r11), %r12  # r12 = q + 56*i for cell i-2
    leaq 112(%r12), %r13   # r13 = q + 56*(i+2) = cell i
    leaq 56(%r12), %r14    # r14 = q + 56*(i+1) = cell i-1 (be careful naming)

    # Actually let's relabel properly:
    # cell i-2 data at q + 56*(i)      (since cell index i-2 → q index (i-2+2)=i)
    # cell i-1 at q + 56*(i+1)
    # cell i   at q + 56*(i+2)
    # cell i+1 at q + 56*(i+3)
    # cell i+2 at q + 56*(i+4)

    # We'll keep pointers:
    # r12 = q + 56*(i)   → cell i-2
    # r13 = r12 + 56     → cell i-1
    # r14 = r13 + 56     → cell i
    # r15 = r14 + 56     → cell i+1
    # then r12+224 = cell i+2

    leaq 56(%r12), %r13    # i-1
    leaq 56(%r13), %r14    # i
    leaq 56(%r14), %r15    # i+1
    leaq 56(%r15), %rbx    # i+2 (rbx)

    # Load needed values:
    # p_{i-1} = q[4] from cell i-1 → offset 32
    # p_i = q[4] from cell i → offset 32
    # p_{i+1} = q[4] from cell i+1 → offset 32
    # p_{i+2}, p_{i-2}
    # Also u_i, u_{i+1} → q[1] offset 8
    # Also gamma_i → q[5] offset 40

    # Load p_{i-1} (at r13+32)
    movsd 32(%r13), %xmm0   # p_{i-1}
    movsd 32(%r15), %xmm1   # p_{i+1}
    subsd %xmm0, %xmm1      # p_{i+1} - p_{i-1}
    andpd .L_abs_mask(%rip), %xmm1   # absolute value
    movapd %xmm1, %xmm2     # xmm2 = deltaP_i (absolute)

    # Load p_{i-2} and p_{i+2}
    movsd 32(%r12), %xmm3   # p_{i-2}
    movsd 32(%rbx), %xmm4   # p_{i+2}
    subsd %xmm3, %xmm4
    andpd .L_abs_mask(%rip), %xmm4

    # max(eta, |p_{i+2} - p_{i-2}|) -> xmm4
    maxsd %xmm15, %xmm4

    # b_i = deltaP / max(eta, ...)
    divsd %xmm4, %xmm2      # xmm2 = b_i

    # Z_i = deltaP / (gamma_i * p_i)
    movsd 32(%r14), %xmm4   # p_i
    movsd 40(%r14), %xmm3   # gamma_i
    mulsd %xmm3, %xmm4      # gamma * p
    movapd %xmm1, %xmm5     # copy deltaP (still in xmm1) to xmm5
    divsd %xmm4, %xmm5      # Z_i

    # a_i = max(0, min(1, (0.85 - b_i) / 0.1))
    # constants: .L_085, .L_075, .L_025, .L_one
    movsd .L_085(%rip), %xmm6
    subsd %xmm2, %xmm6      # 0.85 - b_i
    movsd .L_010(%rip), %xmm7   # 0.1
    divsd %xmm7, %xmm6      # (0.85-b_i)/0.1
    movsd .L_one(%rip), %xmm8
    minsd %xmm8, %xmm6      # min(1, ...)
    xorps %xmm9, %xmm9      # 0
    maxsd %xmm9, %xmm6      # max(0, ...) = a_i

    # f_i = max(a_i, min(1, (0.75 - Z_i)/(0.5)))
    # Also compare u_{i+1} < u_i
    movsd 8(%r14), %xmm10   # u_i
    movsd 8(%r15), %xmm11   # u_{i+1}

    ucomisd %xmm11, %xmm10  # compare u_i vs u_{i+1}  (CF=1 if u_i < u_{i+1})
    jb .L_u_ge              # if u_i < u_{i+1} (jb) then -> not (u_{i+1}<u_i) jump

    # here u_{i+1} < u_i, compute f
    movsd .L_075(%rip), %xmm7
    subsd %xmm5, %xmm7      # 0.75 - Z_i
    movsd .L_050(%rip), %xmm8
    divsd %xmm8, %xmm7      # (0.75-Z_i)/0.5
    movsd .L_one(%rip), %xmm8
    minsd %xmm8, %xmm7      # min(1, ...)
    xorps %xmm9, %xmm9
    maxsd %xmm9, %xmm7      # max(0, ...) second part
    movapd %xmm6, %xmm0
    maxsd %xmm7, %xmm0      # max(a_i, second)
    movsd %xmm0, (%r10,%rcx,8)  # flat[i] = f_i
    jmp .L_next

.L_u_ge:
    movsd .L_one(%rip), %xmm0
    movsd %xmm0, (%r10,%rcx,8)  # flat[i] = 1

.L_next:
    incq %rcx
    jmp loop_start

loop_end:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
.L_abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.L_085:
    .double 0.85
.L_075:
    .double 0.75
.L_050:
    .double 0.5
.L_010:
    .double 0.1
.L_one:
    .double 1.0
.L_size:
    .size ni_flattening, .-ni_flattening
