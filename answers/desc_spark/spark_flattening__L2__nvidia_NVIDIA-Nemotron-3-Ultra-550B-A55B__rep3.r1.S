.section .rodata
.align 16
.Lconstants:
    .double 1e-99          # eta
    .double 0.85           # 0.85
    .double 0.75           # 0.75
    .double 0.1            # 0.1
    .double 0.5            # 0.5
    .double 1.0            # 1.0
    .double 0.0            # 0.0
.align 16
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.section .text
.macro COMPUTE_F base dest
    movsd 32(%rsi, \base), \dest        # p_j
    movsd 40(%rsi, \base), %xmm15       # gamma_j
    movsd -48(%rsi, \base), %xmm13      # u_{j-1}
    movsd 64(%rsi, \base), %xmm14       # u_{j+1}
    movsd -24(%rsi, \base), %xmm3       # p_{j-1}
    movsd 88(%rsi, \base), %xmm4        # p_{j+1}
    # Delta_p = |p_{j+1} - p_{j-1}|
    subsd %xmm4, %xmm3                  # xmm3 = p_{j-1} - p_{j+1}
    andpd .Labs_mask(%rip), %xmm3       # xmm3 = |Delta_p|
    # Load p_{j-2} and p_{j+2}
    movsd -80(%rsi, \base), %xmm4       # xmm4 = p_{j-2}
    movsd 144(%rsi, \base), %xmm5       # xmm5 = p_{j+2}
    # denom = |p_{j+2} - p_{j-2}|
    subsd %xmm5, %xmm4                  # xmm4 = p_{j-2} - p_{j+2}
    andpd .Labs_mask(%rip), %xmm4       # xmm4 = |denom|
    maxsd %xmm6, %xmm4                  # xmm4 = max(eta, denom)
    # Copy Delta_p for Z
    movsd %xmm3, %xmm5                  # xmm5 = Delta_p
    # b = Delta_p / denom
    divsd %xmm4, %xmm3                  # xmm3 = b
    # Z = Delta_p / (gamma_j * p_j)
    mulsd \dest, %xmm15                 # xmm15 = gamma_j * p_j
    divsd %xmm15, %xmm5                 # xmm5 = Z
    # a = (0.85 - b) / 0.1
    movsd %xmm7, %xmm4                  # xmm4 = 0.85
    subsd %xmm3, %xmm4                  # xmm4 = 0.85 - b
    divsd %xmm9, %xmm4                  # xmm4 = (0.85 - b) / 0.1
    minsd %xmm11, %xmm4                 # min(1, a)
    maxsd %xmm12, %xmm4                 # max(0, a) -> xmm4 = a
    # Compare u: u_{j+1} < u_{j-1} ?
    ucomisd %xmm14, %xmm13              # compare u_{j-1} - u_{j+1}
    ja .Lthen\@                         # if u_{j-1} > u_{j+1}
    movsd %xmm11, \dest                 # f = 1
    jmp .Ldone\@
.Lthen\@:
    # f = max(a, min(1, (0.75 - Z) / 0.5))
    movsd %xmm8, %xmm3                  # xmm3 = 0.75
    subsd %xmm5, %xmm3                  # xmm3 = 0.75 - Z
    divsd %xmm10, %xmm3                 # xmm3 = (0.75 - Z) / 0.5
    minsd %xmm11, %xmm3                 # min(1, ...)
    maxsd %xmm4, %xmm3                  # max(a, ...) -> xmm3 = f
    movsd %xmm3, \dest
.Ldone\@:
.endm

.globl spark_flattening
.type spark_flattening, @function
spark_flattening:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $160, %rsp
    movdqu %xmm6, (%rsp)
    movdqu %xmm7, 16(%rsp)
    movdqu %xmm8, 32(%rsp)
    movdqu %xmm9, 48(%rsp)
    movdqu %xmm10, 64(%rsp)
    movdqu %xmm11, 80(%rsp)
    movdqu %xmm12, 96(%rsp)
    movdqu %xmm13, 112(%rsp)
    movdqu %xmm14, 128(%rsp)
    movdqu %xmm15, 144(%rsp)

    # rdi = n, rsi = q, rdx = flat
    leaq .Lconstants(%rip), %rax
    movsd (%rax), %xmm6       # eta
    movsd 8(%rax), %xmm7      # 0.85
    movsd 16(%rax), %xmm8     # 0.75
    movsd 24(%rax), %xmm9     # 0.1
    movsd 32(%rax), %xmm10    # 0.5
    movsd 40(%rax), %xmm11    # 1.0
    movsd 48(%rax), %xmm12    # 0.0

    # Compute f for j = -1, 0, 1
    mov $112, %r10            # base_offset = 56*(j+3) for j=-1
    COMPUTE_F %r10, %xmm0     # f_{-1}
    add $56, %r10
    COMPUTE_F %r10, %xmm1     # f_0
    add $56, %r10
    COMPUTE_F %r10, %xmm2     # f_1
    add $56, %r10             # base_offset for j=2

    xor %r8, %r8              # i = 0

.Lloop:
    # flat[i] = min(f_{i-1}, f_i, f_{i+1})
    movsd %xmm0, %xmm3
    minsd %xmm1, %xmm3
    minsd %xmm2, %xmm3
    movsd %xmm3, (%rdx, %r8, 8)

    inc %r8
    cmp %r8, %rdi
    je .Ldone_loop

    # shift f's: f_{i-1} = f_i, f_i = f_{i+1}
    movapd %xmm1, %xmm0
    movapd %xmm2, %xmm1
    # compute new f_{i+1} for next j
    COMPUTE_F %r10, %xmm2
    add $56, %r10
    jmp .Lloop

.Ldone_loop:
    movdqu (%rsp), %xmm6
    movdqu 16(%rsp), %xmm7
    movdqu 32(%rsp), %xmm8
    movdqu 48(%rsp), %xmm9
    movdqu 64(%rsp), %xmm10
    movdqu 80(%rsp), %xmm11
    movdqu 96(%rsp), %xmm12
    movdqu 112(%rsp), %xmm13
    movdqu 128(%rsp), %xmm14
    movdqu 144(%rsp), %xmm15
    add $160, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size spark_flattening, .-spark_flattening
