.text
.globl mm2
.type mm2, @function
mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp

    # Save stack arguments (B, C, D) and A (in r9)
    movq 16(%rbp), %rax
    movq %rax, -8(%rbp)      # B
    movq 24(%rbp), %rax
    movq %rax, -16(%rbp)     # C
    movq 32(%rbp), %rax
    movq %rax, -24(%rbp)     # D
    movq %r9, -32(%rbp)      # A

    # Move dimensions to callee-saved registers
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # nl
    movq %r8, %rbx           # tmp

    # Save alpha and beta
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # ------------------------------------------------------------------
    # First stage: tmp = alpha * (A * B)
    # Loop over i (ni)
    xorl %r8d, %r8d          # i = 0
.L_i_loop:
    cmpq %r12, %r8
    jge .L_i_loop_end

    # tmp_row = tmp + i*nj
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%rbx,%rax,8), %r10

    # A_row = A + i*nk
    movq %r8, %rax
    imulq %r14, %rax
    movq -32(%rbp), %r11
    leaq (%r11,%rax,8), %r11

    # Zero tmp_row (r10) of length nj
    movq %r13, %rcx
    vxorpd %ymm0, %ymm0, %ymm0
    cmpq $4, %rcx
    jl .L_zero_scalar
.L_zero_vec:
    vmovupd %ymm0, (%r10)
    addq $32, %r10
    subq $4, %rcx
    cmpq $4, %rcx
    jge .L_zero_vec
.L_zero_scalar:
    testq %rcx, %rcx
    jz .L_zero_done
.L_zero_scalar_loop:
    vmovsd %xmm0, (%r10)
    addq $8, %r10
    decq %rcx
    jnz .L_zero_scalar_loop
.L_zero_done:

    # Reset tmp_row pointer for accumulation
    movq %rbx, %r10
    movq %r8, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq %rax, %r10

    # k loop (nk)
    xorl %esi, %esi          # k = 0
.L_k_loop:
    cmpq %r14, %rsi
    jge .L_k_loop_end

    # a = alpha * A[i][k]
    vmovsd (%r11,%rsi,8), %xmm0
    vmulsd %xmm8, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm1

    # B_row = B + k*nj
    movq %rsi, %rax
    imulq %r13, %rax
    movq -8(%rbp), %rdi
    leaq (%rdi,%rax,8), %rdi

    # Inner j loop (nj)
    movq %r13, %rcx
    xorl %edx, %edx          # j = 0
    cmpq $4, %rcx
    jl .L_j_scalar

.L_j_vec:
    vmovupd (%rdi,%rdx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%r10,%rdx,8), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r10,%rdx,8)
    addq $4, %rdx
    subq $4, %rcx
    cmpq $4, %rcx
    jge .L_j_vec

.L_j_scalar:
    testq %rcx, %rcx
    jz .L_j_done
.L_j_scalar_loop:
    vmovsd (%rdi,%rdx,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd (%r10,%rdx,8), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r10,%rdx,8)
    incq %rdx
    decq %rcx
    jnz .L_j_scalar_loop
.L_j_done:

    incq %rsi
    jmp .L_k_loop
.L_k_loop_end:

    incq %r8
    jmp .L_i_loop
.L_i_loop_end:

    # ------------------------------------------------------------------
    # Second stage: D = beta*D + tmp*C
    xorl %r8d, %r8d          # i = 0
.L_i2_loop:
    cmpq %r12, %r8
    jge .L_i2_loop_end

    # D_row = D + i*nl
    movq %r8, %rax
    imulq %r15, %rax
    movq -24(%rbp), %r9
    leaq (%r9,%rax,8), %r9

    # tmp_row = tmp + i*nj
    movq %r8, %rax
    imulq %r13, %rax
    movq %rbx, %r10
    leaq (%r10,%rax,8), %r10

    # Multiply D_row by beta (vectorized)
    vbroadcastsd %xmm9, %ymm0
    movq %r15, %rcx
    xorl %edx, %edx          # l = 0
    cmpq $4, %rcx
    jl .L_beta_scalar

.L_beta_vec:
    vmovupd (%r9,%rdx,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r9,%rdx,8)
    addq $4, %rdx
    subq $4, %rcx
    cmpq $4, %rcx
    jge .L_beta_vec

.L_beta_scalar:
    testq %rcx, %rcx
    jz .L_beta_done
.L_beta_scalar_loop:
    vmovsd (%r9,%rdx,8), %xmm1
    vmulsd %xmm9, %xmm1, %xmm1
    vmovsd %xmm1, (%r9,%rdx,8)
    incq %rdx
    decq %rcx
    jnz .L_beta_scalar_loop
.L_beta_done:

    # j loop (nj)
    xorl %esi, %esi          # j = 0
.L_j2_loop:
    cmpq %r13, %rsi
    jge .L_j2_loop_end

    # t = tmp_row[j]
    vmovsd (%r10,%rsi,8), %xmm1
    vbroadcastsd %xmm1, %ymm2

    # C_row = C + j*nl
    movq %rsi, %rax
    imulq %r15, %rax
    movq -16(%rbp), %r11
    leaq (%r11,%rax,8), %r11

    # Inner l loop (nl)
    movq %r15, %rcx
    xorl %edx, %edx          # l = 0
    cmpq $4, %rcx
    jl .L_l2_scalar

.L_l2_vec:
    vmovupd (%r11,%rdx,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd (%r9,%rdx,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r9,%rdx,8)
    addq $4, %rdx
    subq $4, %rcx
    cmpq $4, %rcx
    jge .L_l2_vec

.L_l2_scalar:
    testq %rcx, %rcx
    jz .L_l2_done
.L_l2_scalar_loop:
    vmovsd (%r11,%rdx,8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vmovsd (%r9,%rdx,8), %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%r9,%rdx,8)
    incq %rdx
    decq %rcx
    jnz .L_l2_scalar_loop
.L_l2_done:

    incq %rsi
    jmp .L_j2_loop
.L_j2_loop_end:

    incq %r8
    jmp .L_i2_loop
.L_i2_loop_end:

    # ------------------------------------------------------------------
    # Epilogue
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm2, .-mm2
