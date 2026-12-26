    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    pushq %rbp
    pushq %r15
    pushq %r14
    pushq %r13
    pushq %r12

    movq %rdi, %r12       # r12 = n
    movq %rsi, %r13       # r13 = q
    movq %rdx, %r14       # r14 = flat

    testq %r12, %r12
    jle .Ldone

    movq $0, %r15
.Lloop:
    # r15 = i
    movq %r15, %r8
    leaq 2(%r8), %r8
    imulq $56, %r8
    addq %r13, %r8        # r8 = base of cell i

    # Load values
    movsd -24(%r8), %xmm8       # p_{i-1}
    movsd 32(%r8), %xmm9        # p_i
    movsd 88(%r8), %xmm10       # p_{i+1}
    movsd -80(%r8), %xmm11      # p_{i-2}
    movsd 144(%r8), %xmm12      # p_{i+2}
    movsd 8(%r8), %xmm13        # u_i
    movsd 64(%r8), %xmm14       # u_{i+1}
    movsd 40(%r8), %xmm15       # gamma_i

    # Delta p_i = |p_{i+1} - p_{i-1}|
    movsd %xmm8, %xmm0
    subsd %xmm0, %xmm10
    andpd .LAbs_mask(%rip), %xmm10  # xmm10 = Delta p_i

    # denom = max(eta, |p_{i+2} - p_{i-2}|)
    movsd %xmm11, %xmm0
    subsd %xmm0, %xmm12
    andpd .LAbs_mask(%rip), %xmm12
    movsd .Leta(%rip), %xmm0
    comisd %xmm0, %xmm12
    jae .Lden_ge_eta
    movsd %xmm0, %xmm12
.Lden_ge_eta:
    # b_i = Delta p_i / denom
    movsd %xmm8, %xmm0
    subsd %xmm0, %xmm10
    andpd .LAbs_mask(%rip), %xmm10
    divsd %xmm12, %xmm10        # xmm10 = b_i

    # a_i = max(0, min(1, (0.85 - b_i) / 0.10))
    movsd .L0_85(%rip), %xmm0
    subsd %xmm10, %xmm0         # 0.85 - b_i
    movsd .L0_10(%rip), %xmm1
    divsd %xmm1, %xmm0          # (0.85 - b_i) / 0.10

    # Clamp to [0, 1]
    movsd .Lzero(%rip), %xmm1
    comisd %xmm1, %xmm0
    jb .La_clamp_zero
    movsd .Lone(%rip), %xmm1
    comisd %xmm1, %xmm0
    jbe .La_clamp_done
    movsd %xmm1, %xmm0
    jmp .La_clamp_done
.La_clamp_zero:
    movsd %xmm1, %xmm0
.La_clamp_done:
    # xmm0 = a_i

    # Check u_{i+1} < u_i
    comisd %xmm13, %xmm14
    jae .Lf_is_one

    # Z_i = Delta p_i / (gamma_i * p_i)
    movsd %xmm8, %xmm0
    subsd %xmm0, %xmm10
    andpd .LAbs_mask(%rip), %xmm10  # Delta p_i
    movsd %xmm9, %xmm0
    mulsd %xmm0, %xmm15         # gamma_i * p_i
    divsd %xmm15, %xmm10        # Z_i

    # (0.75 - Z_i) / 0.50
    movsd .L0_75(%rip), %xmm1
    subsd %xmm10, %xmm1         # 0.75 - Z_i
    movsd .L0_50(%rip), %xmm15
    divsd %xmm15, %xmm1         # (0.75 - Z_i) / 0.50

    # min(1, xmm1)
    movsd .Lone(%rip), %xmm15
    comisd %xmm15, %xmm1
    jbe .Lz_min_ok
    movsd %xmm15, %xmm1
.Lz_min_ok:
    # xmm1 = min(1, (0.75 - Z_i) / 0.50)
    # xmm0 = a_i
    # f_i = max(a_i, xmm1)
    comisd %xmm0, %xmm1
    jae .Lf_use_z
    movsd %xmm0, %xmm1
.Lf_use_z:
    # xmm1 = f_i
    jmp .Lstore

.Lf_is_one:
    movsd .Lone(%rip), %xmm1

.Lstore:
    movq %r15, %rax
    shlq $3, %rax
    addq %r14, %rax
    movsd %xmm1, (%rax)

    incq %r15
    cmpq %r12, %r15
    jb .Lloop

.Ldone:
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    popq %rbp
    ret

    .section .rodata
    .align 8
.Leta:
    .double 1e-99
.Lzero:
    .double 0.0
.Lone:
    .double 1.0
.L0_85:
    .double 0.85
.L0_75:
    .double 0.75
.L0_50:
    .double 0.50
.L0_10:
    .double 0.10
.LAbs_mask:
    .quad 0x7FFFFFFFFFFFFFFF

    .section .note.GNU-stack, "", @progbits
