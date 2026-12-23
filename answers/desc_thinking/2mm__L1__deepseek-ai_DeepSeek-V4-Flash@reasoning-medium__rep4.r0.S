.text
.globl mm2
mm2:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to temporary registers
    movq %rdi, %r10          # ni
    movq %rsi, %r11          # nj
    movq %rdx, %r12          # nk
    movq %rcx, %r13          # nl
    movq %r8,  %r14          # tmp
    movq %r9,  %r15          # A
    movq 56(%rsp), %rbx      # B  (after 6 pushes, original 8(%rsp) becomes 56(%rsp))
    movq 64(%rsp), %rbp      # C
    movq 72(%rsp), %rsi      # D

    # Broadcast scalars
    vbroadcastsd %xmm0, %ymm7    # alpha
    vbroadcastsd %xmm1, %ymm8    # beta

    # =========================================================================
    # First phase:  tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # =========================================================================
    xorq %r8, %r8               # i = 0
.L1_i_loop:
    cmpq %r10, %r8
    jge .L1_i_done

    # rdi = tmp + i*nj
    movq %r8, %rax
    imulq %r11, %rax
    leaq (%r14, %rax, 8), %rdi

    # Zero tmp row
    xorq %rax, %rax             # j = 0
.L1_zero_j:
    cmpq %r11, %rax
    jge .L1_zero_done
    leaq 4(%rax), %rcx
    cmpq %r11, %rcx
    jg .L1_zero_tail
    vxorpd %ymm2, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi, %rax, 8)
    addq $4, %rax
    jmp .L1_zero_j
.L1_zero_tail:
    vxorpd %xmm3, %xmm3, %xmm3
    vmovsd %xmm3, (%rdi, %rax, 8)
    incq %rax
    cmpq %r11, %rax
    jl .L1_zero_tail
.L1_zero_done:

    # k loop
    xorq %r9, %r9               # k = 0
.L1_k_loop:
    cmpq %r12, %r9
    jge .L1_k_done

    # a = A[i*nk + k]
    movq %r8, %rax
    imulq %r12, %rax
    addq %r9, %rax
    vmovsd (%r15, %rax, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # j vector loop
    xorq %rax, %rax             # j = 0
.L1_j_loop:
    cmpq %r11, %rax
    jge .L1_j_done
    leaq 4(%rax), %rcx
    cmpq %r11, %rcx
    jg .L1_j_tail

    # v = B[k*nj + j]
    movq %r9, %rdx
    imulq %r11, %rdx
    addq %rax, %rdx
    vmovupd (%rbx, %rdx, 8), %ymm5

    # tmp[i][j] += a * v
    vmovupd (%rdi, %rax, 8), %ymm6
    vmulpd %ymm4, %ymm5, %ymm2
    vaddpd %ymm6, %ymm2, %ymm6
    vmovupd %ymm6, (%rdi, %rax, 8)

    addq $4, %rax
    jmp .L1_j_loop
.L1_j_tail:
    # scalar tail
    movq %r9, %rdx
    imulq %r11, %rdx
    addq %rax, %rdx
    vmovsd (%rbx, %rdx, 8), %xmm5
    vmovsd (%rdi, %rax, 8), %xmm6
    vmulsd %xmm4, %xmm5, %xmm2
    vaddsd %xmm6, %xmm2, %xmm6
    vmovsd %xmm6, (%rdi, %rax, 8)
    incq %rax
    cmpq %r11, %rax
    jl .L1_j_tail
.L1_j_done:
    incq %r9
    jmp .L1_k_loop
.L1_k_done:

    # Multiply row by alpha
    xorq %rax, %rax             # j = 0
.L1_alpha_j:
    cmpq %r11, %rax
    jge .L1_alpha_done
    leaq 4(%rax), %rcx
    cmpq %r11, %rcx
    jg .L1_alpha_tail
    vmovupd (%rdi, %rax, 8), %ymm5
    vmulpd %ymm7, %ymm5, %ymm5
    vmovupd %ymm5, (%rdi, %rax, 8)
    addq $4, %rax
    jmp .L1_alpha_j
.L1_alpha_tail:
    vmovsd (%rdi, %rax, 8), %xmm5
    vmulsd %xmm0, %xmm5, %xmm5
    vmovsd %xmm5, (%rdi, %rax, 8)
    incq %rax
    cmpq %r11, %rax
    jl .L1_alpha_tail
.L1_alpha_done:

    incq %r8
    jmp .L1_i_loop
.L1_i_done:

    # =========================================================================
    # Second phase:  D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    # =========================================================================
    xorq %r8, %r8               # i = 0
.L2_i_loop:
    cmpq %r10, %r8
    jge .L2_i_done

    # rdi = D + i*nl
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%rsi, %rax, 8), %rdi

    # D[i][*] *= beta
    xorq %rax, %rax             # j = 0
.L2_beta_j:
    cmpq %r13, %rax
    jge .L2_beta_done
    leaq 4(%rax), %rcx
    cmpq %r13, %rcx
    jg .L2_beta_tail
    vmovupd (%rdi, %rax, 8), %ymm5
    vmulpd %ymm8, %ymm5, %ymm5
    vmovupd %ymm5, (%rdi, %rax, 8)
    addq $4, %rax
    jmp .L2_beta_j
.L2_beta_tail:
    vmovsd (%rdi, %rax, 8), %xmm5
    vmulsd %xmm1, %xmm5, %xmm5
    vmovsd %xmm5, (%rdi, %rax, 8)
    incq %rax
    cmpq %r13, %rax
    jl .L2_beta_tail
.L2_beta_done:

    # k loop
    xorq %r9, %r9               # k = 0
.L2_k_loop:
    cmpq %r11, %r9
    jge .L2_k_done

    # a = tmp[i*nj + k]
    movq %r8, %rax
    imulq %r11, %rax
    addq %r9, %rax
    vmovsd (%r14, %rax, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # j vector loop
    xorq %rax, %rax             # j = 0
.L2_j_loop:
    cmpq %r13, %rax
    jge .L2_j_done
    leaq 4(%rax), %rcx
    cmpq %r13, %rcx
    jg .L2_j_tail

    # v = C[k*nl + j]
    movq %r9, %rdx
    imulq %r13, %rdx
    addq %rax, %rdx
    vmovupd (%rbp, %rdx, 8), %ymm5

    # D[i][j] += a * v
    vmovupd (%rdi, %rax, 8), %ymm6
    vmulpd %ymm4, %ymm5, %ymm2
    vaddpd %ymm6, %ymm2, %ymm6
    vmovupd %ymm6, (%rdi, %rax, 8)

    addq $4, %rax
    jmp .L2_j_loop
.L2_j_tail:
    # scalar tail
    movq %r9, %rdx
    imulq %r13, %rdx
    addq %rax, %rdx
    vmovsd (%rbp, %rdx, 8), %xmm5
    vmovsd (%rdi, %rax, 8), %xmm6
    vmulsd %xmm4, %xmm5, %xmm2
    vaddsd %xmm6, %xmm2, %xmm6
    vmovsd %xmm6, (%rdi, %rax, 8)
    incq %rax
    cmpq %r13, %rax
    jl .L2_j_tail
.L2_j_done:
    incq %r9
    jmp .L2_k_loop
.L2_k_done:

    incq %r8
    jmp .L2_i_loop
.L2_i_done:

    vzeroupper
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
