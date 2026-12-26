    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    # rdi = n (long)
    # rsi = q (const double*)
    # rdx = flat (double*)

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rcx = loop counter i (0..n-1)
    xorl %ecx, %ecx
    movq %rdi, %r8     # r8 = n
    movq %rsi, %r9     # r9 = q base
    movq %rdx, %r10    # r10 = flat base

    # Load constants into xmm registers
    movsd .L_eta(%rip), %xmm15    # eta = 1e-99
    movsd .L_085(%rip), %xmm14    # 0.85
    movsd .L_075(%rip), %xmm13    # 0.75
    movsd .L_050(%rip), %xmm12    # 0.5
    movsd .L_010(%rip), %xmm11    # 0.1
    movsd .L_one(%rip), %xmm10    # 1.0
    xorps %xmm9, %xmm9            # 0.0

loop_start:
    cmpq %r8, %rcx
    jge loop_end

    # Compute pointer to cell i-2: q + 56*i (since cell index i-2 → q index (i-2+2)=i)
    movq %rcx, %r11
    imulq $56, %r11
    leaq (%r9,%r11), %r12    # r12 = q + 56*i (cell i-2)

    # Pointers to other cells
    leaq 56(%r12), %r13     # cell i-1
    leaq 112(%r12), %r14    # cell i
    leaq 168(%r12), %r15    # cell i+1
    leaq 224(%r12), %rbx    # cell i+2

    # Load p_{i-1} and p_{i+1} for Delta p_i
    movsd 32(%r13), %xmm0   # p_{i-1}
    movsd 32(%r15), %xmm1   # p_{i+1}
    subsd %xmm0, %xmm1      # p_{i+1} - p_{i-1}
    andpd .L_abs_mask(%rip), %xmm1  # absolute value
    movapd %xmm1, %xmm2     # xmm2 = deltaP_i (absolute)

    # Load p_{i-2} and p_{i+2} for denominator
    movsd 32(%r12), %xmm3   # p_{i-2}
    movsd 32(%rbx), %xmm4   # p_{i+2}
    subsd %xmm3, %xmm4      # p_{i+2} - p_{i-2}
    andpd .L_abs_mask(%rip), %xmm4  # absolute value

    # max(eta, |p_{i+2} - p_{i-2}|)
    maxsd %xmm15, %xmm4

    # b_i = deltaP / max(...)
    divsd %xmm4, %xmm2      # xmm2 = b_i

    # Z_i = deltaP / (gamma_i * p_i)
    movsd 32(%r14), %xmm4   # p_i
    movsd 40(%r14), %xmm3   # gamma_i
    mulsd %xmm3, %xmm4      # gamma_i * p_i
    movapd %xmm1, %xmm5     # copy deltaP
    divsd %xmm4, %xmm5      # xmm5 = Z_i

    # a_i = max(0, min(1, (0.85 - b_i) / 0.1))
    movapd %xmm14, %xmm6    # 0.85
    subsd %xmm2, %xmm6      # 0.85 - b_i
    divsd %xmm11, %xmm6     # (0.85-b_i)/0.1
    minsd %xmm10, %xmm6     # min(1, ...)
    maxsd %xmm9, %xmm6      # max(0, ...) = a_i

    # Check if u_{i+1} < u_i
    movsd 8(%r14), %xmm7    # u_i
    movsd 8(%r15), %xmm8    # u_{i+1}
    ucomisd %xmm8, %xmm7    # compare u_i and u_{i+1}
    jbe .L_u_ge             # if u_i <= u_{i+1}, then not (u_{i+1}<u_i)

    # u_{i+1} < u_i: compute f_i = max(a_i, min(1, (0.75 - Z_i)/0.5))
    movapd %xmm13, %xmm0    # 0.75
    subsd %xmm5, %xmm0      # 0.75 - Z_i
    divsd %xmm12, %xmm0     # (0.75-Z_i)/0.5
    minsd %xmm10, %xmm0     # min(1, ...)
    maxsd %xmm9, %xmm0      # max(0, ...) - second term
    maxsd %xmm6, %xmm0      # max(a_i, second term)
    movsd %xmm0, (%r10,%rcx,8)  # flat[i] = f_i
    jmp .L_next

.L_u_ge:
    movapd %xmm10, %xmm0
    movsd %xmm0, (%r10,%rcx,8)  # flat[i] = 1.0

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

    .size ni_flattening, .-ni_flattening

    .section .rodata
.L_abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.L_eta:
    .double 1e-99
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

    .section .note.GNU-stack,"",@progbits
