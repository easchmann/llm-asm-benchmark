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
    subq $16, %rsp

    # Save alpha and beta to stack
    movsd %xmm0, 0(%rsp)      # alpha
    movsd %xmm1, 8(%rsp)      # beta

    # Stack args at: 16(%rsp) = tmp, 24(%rsp) = A, 32(%rsp) = B,
    #                40(%rsp) = C, 48(%rsp) = D
    movq 16(%rsp), %r8    # tmp
    movq 24(%rsp), %r9    # A
    movq 32(%rsp), %rbx   # B
    movq 40(%rsp), %rbp   # C
    movq 48(%rsp), %r10   # D

    movq %rdi, %r12       # ni
    movq %rsi, %r13       # nj
    movq %rdx, %r14       # nk
    movq %rcx, %r15       # nl

    # Step 1: tmp = A*B
    xorl %r11d, %r11d      # i = 0
.L_loop_i_AB:
    cmpq %r12, %r11
    jge .L_done_AB
    xorl %ecx, %ecx        # j = 0
.L_loop_j_AB:
    cmpq %r13, %rcx
    jge .L_next_i_AB

    vxorpd %xmm0, %xmm0, %xmm0
    xorl %edx, %edx        # k = 0
.L_loop_k_AB:
    cmpq %r14, %rdx
    jge .L_store_tmp_AB

    # A[i][k] = A[i*nk + k]
    movq %r11, %rax
    imulq %r14, %rax
    addq %rdx, %rax
    shlq $3, %rax
    movsd (%r9,%rax), %xmm1

    # B[k][j] = B[k*nj + j]
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    shlq $3, %rax
    movsd (%rbx,%rax), %xmm2

    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %rdx
    jmp .L_loop_k_AB

.L_store_tmp_AB:
    # tmp[i][j] = sum
    movq %r11, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    shlq $3, %rax
    movsd %xmm0, (%r8,%rax)

    incq %rcx
    jmp .L_loop_j_AB
.L_next_i_AB:
    incq %r11
    jmp .L_loop_i_AB
.L_done_AB:

    # Step 2: scale tmp by alpha
    movsd 0(%rsp), %xmm0
    vbroadcastsd %xmm0, %ymm1
    movq %r8, %rax
    movq %r12, %rcx
    imulq %r13, %rcx
    shlq $3, %rcx
    xorl %edx, %edx
.L_scale_loop:
    cmpq %rcx, %rdx
    jge .L_scale_done
    vmovupd (%rax,%rdx), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rax,%rdx)
    addq $32, %rdx
    jmp .L_scale_loop
.L_scale_done:

    # Step 3: D = beta*D + tmp*C
    movsd 8(%rsp), %xmm0   # beta
    vbroadcastsd %xmm0, %ymm3  # ymm3 holds beta

    xorl %r11d, %r11d      # i = 0
.L_loop_i_final:
    cmpq %r12, %r11
    jge .L_done_final
    xorl %r14d, %r14d      # l = 0
.L_loop_l_final:
    cmpq %r15, %r14
    jge .L_next_i_final

    vxorpd %xmm0, %xmm0, %xmm0  # sum = 0
    xorl %ecx, %ecx              # j = 0
.L_loop_j_final:
    cmpq %r13, %rcx
    jge .L_store_D_final

    # tmp[i][j]
    movq %r11, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    shlq $3, %rax
    movsd (%r8,%rax), %xmm1

    # C[j][l]
    movq %rcx, %rax
    imulq %r15, %rax
    addq %r14, %rax
    shlq $3, %rax
    movsd (%rbp,%rax), %xmm2

    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %rcx
    jmp .L_loop_j_final

.L_store_D_final:
    # D[i][l] = beta*D[i][l] + sum
    movq %r11, %rax
    imulq %r15, %rax
    addq %r14, %rax
    shlq $3, %rax
    movsd (%r10,%rax), %xmm1   # D_val
    vmulsd 8(%rsp), %xmm1, %xmm1 # beta*D
    vaddsd %xmm0, %xmm1, %xmm1 # + sum
    movsd %xmm1, (%r10,%rax)

    incq %r14
    jmp .L_loop_l_final
.L_next_i_final:
    incq %r11
    jmp .L_loop_i_final
.L_done_final:

    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2
