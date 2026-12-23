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
.Labs_mask:
    .quad 0x7fffffffffffffff

.section .text
.macro COMPUTE_F base dest
    movsd \dest, 32(%rsi, \base)        # p_j
    movsd %%xmm15, 40(%rsi, \base)      # gamma_j
    movsd %%xmm13, -48(%rsi, \base)     # u_{j-1}
    movsd %%xmm14, 64(%rsi, \base)      # u_{j+1}
    movsd %%xmm3, -24(%rsi, \base)      # p_{j-1}
    movsd %%xmm4, 88(%rsi, \base)       # p_{j+1}
    # Delta_p = |p_{j+1} - p_{j-1}|
    subsd %%xmm4, %%xmm3                # xmm4 = p_{j+1} - p_{j-1}
    andpd %%xmm4, .Labs_mask(%rip)      # xmm4 = |Delta_p|
    movsd %%xmm3, %%xmm4                # xmm3 = Delta_p
    # Load p_{j-2} and p_{j+2}
    movsd %%xmm4, -80(%rsi, \base)      # xmm4 = p_{j-2}
    movsd %%xmm5, 144(%rsi, \base)      # xmm5 = p_{j+2}
    # denom = |p_{j+2} - p_{j-2}|
    subsd %%xmm5, %%xmm4                # xmm5 = p_{j+2} - p_{j-2}
    andpd %%xmm5, .Labs_mask(%rip)      # xmm5 = |denom|
    maxsd %%xmm5, %%xmm6                # max(eta, denom)
    # Copy Delta_p for Z
    movsd %%xmm4, %%xmm3                # xmm4 = Delta_p
    # b = Delta_p / denom
    divsd %%xmm3, %%xmm5                # xmm3 = b
    # Z = Delta_p / (gamma_j * p_j)
    mulsd %%xmm15, \dest                # gamma_j * p_j
    divsd %%xmm4, %%xmm15               # xmm4 = Z
    # a = (0.85 - b) / 0.1
    movsd %%xmm5, %%xmm7                # 0.85
    subsd %%xmm5, %%xmm3                # 0.85 - b
    divsd %%xmm5, %%xmm9                # /0.1
    minsd %%xmm5, %%xmm11               # min(1, a)
    maxsd %%xmm5, %%xmm12               # max(0, a) -> xmm5 = a
    # Compare u
    ucomisd %%xmm14, %%xmm13            # u_{j+1} < u_{j-1}?
    jb .Lthen\@
    movsd \dest, %%xmm11                # f = 1
    jmp .Ldone\@
.Lthen\@:
    movsd %%xmm3, %%xmm8                # 0.75
    subsd %%xmm3, %%xmm4                # 0.75 - Z
    divsd %%xmm3, %%xmm10               # /0.5
    minsd %%xmm3, %%xmm11               # min(1, f)
    maxsd %%xmm3, %%xmm5                # max(a, f)
    movsd \dest, %%xmm3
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
    movdqa %xmm6, (%rsp)
    movdqa %xmm7, 16(%rsp)
    movdqa %xmm8, 32(%rsp)
    movdqa %xmm9, 48(%rsp)
    movdqa %xmm10, 64(%rsp)
    movdqa %xmm11, 80(%rsp)
    movdqa %xmm12, 96(%rsp)
    movdqa %xmm13, 112(%rsp)
    movdqa %xmm14, 128(%rsp)
    movdqa %xmm15, 144(%rsp)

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
    movdqa (%rsp), %xmm6
    movdqa 16(%rsp), %xmm7
    movdqa 32(%rsp), %xmm8
    movdqa 48(%rsp), %xmm9
    movdqa 64(%rsp), %xmm10
    movdqa 80(%rsp), %xmm11
    movdqa 96(%rsp), %xmm12
    movdqa 112(%rsp), %xmm13
    movdqa 128(%rsp), %xmm14
    movdqa 144(%rsp), %xmm15
    add $160, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size spark_flattening, .-spark_flattening
