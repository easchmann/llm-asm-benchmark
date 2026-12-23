.text
.globl mm2
.type mm2, @function

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp     # maintain 16-byte stack alignment (6*8 push + 8 sub = 56 → aligned)

    # Stack layout after pushes + sub:
    # Original stack args at: B 16(%rsp_before), C 24, D 32
    # rsp now = rsp_before - 56
    # So B at rsp+64, C at rsp+72, D at rsp+80
    movq 64(%rsp), %r10    # B
    movq 72(%rsp), %r11    # C
    movq 80(%rsp), %r12    # D

    # Save sizes in callee-saved registers
    movq %rdi, %rbx        # ni
    movq %rsi, %rbp        # nj
    movq %rdx, %r13        # nk
    movq %rcx, %r14        # nl

    # ---- Phase 1: tmp = alpha * A * B ----
    xorl %r15d, %r15d      # i = 0
.L1_outer:
    cmpq %rbx, %r15
    jge .L1_done

    # tmp row pointer: r8 + i * 8*nj
    movq %r15, %rax
    imulq %rbp, %rax
    leaq (%r8,%rax,8), %rdi    # tmp row i

    # A row pointer: r9 + i * 8*nk
    movq %r15, %rax
    imulq %r13, %rax
    leaq (%r9,%rax,8), %rsi    # A row i

    # Zero tmp row (length nj)
    xorl %edx, %edx           # j = 0
    movq %rbp, %rcx
    shrq $2, %rcx
    testq %rcx, %rcx
    jz .L1_zero_tail
    vxorpd %ymm4, %ymm4, %ymm4
.L1_zero_vec:
    vmovupd %ymm4, (%rdi,%rdx,8)
    addq $4, %rdx
    decq %rcx
    jnz .L1_zero_vec
.L1_zero_tail:
    movq %rbp, %rcx
    andq $3, %rcx
    jz .L1_zero_done
.L1_zero_scalar:
    movq $0, (%rdi,%rdx,8)
    incq %rdx
    decq %rcx
    jnz .L1_zero_scalar
.L1_zero_done:

    # k loop: use r11 as k
    xorl %r11d, %r11d       # k = 0
.L1_k_loop:
    cmpq %r13, %r11
    jge .L1_k_done

    # s = alpha * A[i][k]
    movsd (%rsi,%r11,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd %ymm0, %ymm2, %ymm2

    # B row pointer: r10 + k * 8*nj
    movq %r11, %rax
    imulq %rbp, %rax
    leaq (%r10,%rax,8), %rcx

    # j loop vector part (j < nj & -4)
    movq %rbp, %r9
    andq $-4, %r9
    xorl %edx, %edx          # j = 0
.L1_j_vec:
    cmpq %r9, %rdx
    jge .L1_j_tail
    vmovupd (%rcx,%rdx,8), %ymm4
    vmovupd (%rdi,%rdx,8), %ymm5
    vfmadd231pd %ymm2, %ymm4, %ymm5
    vmovupd %ymm5, (%rdi,%rdx,8)
    addq $4, %rdx
    jmp .L1_j_vec

.L1_j_tail:
    jmp .L1_j_scalar_check
.L1_j_scalar:
    movsd (%rcx,%rdx,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%rdi,%rdx,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rdi,%rdx,8)
    incq %rdx
.L1_j_scalar_check:
    cmpq %rbp, %rdx
    jl .L1_j_scalar
.L1_j_done:

    incq %r11
    jmp .L1_k_loop
.L1_k_done:

    incq %r15
    jmp .L1_outer
.L1_done:

    # ---- Phase 2: D = beta * D + tmp * C ----
    # C is still in r11, but we used it for k; reload it
    movq 72(%rsp), %r10     # C

    xorl %r15d, %r15d       # i = 0
.L2_outer:
    cmpq %rbx, %r15
    jge .L2_done

    # tmp row pointer: r8 + i * 8*nj
    movq %r15, %rax
    imulq %rbp, %rax
    leaq (%r8,%rax,8), %rdi  # tmp row i

    # D row pointer: r12 + i * 8*nl
    movq %r15, %rax
    imulq %r14, %rax
    leaq (%r12,%rax,8), %rsi # D row i

    # Scale D row by beta (length nl)
    vbroadcastsd %xmm1, %ymm3
    xorl %edx, %edx          # l = 0
    movq %r14, %rcx
    shrq $2, %rcx
    testq %rcx, %rcx
    jz .L2_scale_tail
.L2_scale_vec:
    vmovupd (%rsi,%rdx,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi,%rdx,8)
    addq $4, %rdx
    decq %rcx
    jnz .L2_scale_vec
.L2_scale_tail:
    movq %r14, %rcx
    andq $3, %rcx
    jz .L2_scale_done
.L2_scale_scalar:
    movsd (%rsi,%rdx,8), %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, (%rsi,%rdx,8)
    incq %rdx
    decq %rcx
    jnz .L2_scale_scalar
.L2_scale_done:

    # j loop: use r11 as j
    xorl %r11d, %r11d       # j = 0
.L2_j_loop:
    cmpq %rbp, %r11
    jge .L2_j_done

    # broadcast tmp[i][j]
    movsd (%rdi,%r11,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C row pointer: r10 + j * 8*nl
    movq %r11, %rax
    imulq %r14, %rax
    leaq (%r10,%rax,8), %rcx

    # l loop vector part (l < nl & -4)
    movq %r14, %r9
    andq $-4, %r9
    xorl %edx, %edx          # l = 0
.L2_l_vec:
    cmpq %r9, %rdx
    jge .L2_l_tail
    vmovupd (%rcx,%rdx,8), %ymm4
    vmovupd (%rsi,%rdx,8), %ymm5
    vfmadd231pd %ymm2, %ymm4, %ymm5
    vmovupd %ymm5, (%rsi,%rdx,8)
    addq $4, %rdx
    jmp .L2_l_vec

.L2_l_tail:
    jmp .L2_l_scalar_check
.L2_l_scalar:
    movsd (%rcx,%rdx,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%rsi,%rdx,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rsi,%rdx,8)
    incq %rdx
.L2_l_scalar_check:
    cmpq %r14, %rdx
    jl .L2_l_scalar
.L2_l_done:

    incq %r11
    jmp .L2_j_loop
.L2_j_done:

    incq %r15
    jmp .L2_outer
.L2_done:

    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size mm2, .-mm2
