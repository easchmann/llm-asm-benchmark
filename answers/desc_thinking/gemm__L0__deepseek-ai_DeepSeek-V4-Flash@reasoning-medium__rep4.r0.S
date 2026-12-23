    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # C
    movq %r8, %rbx           # A
    movq %r9, %rbp           # B

    # Save alpha, beta in non‑volatile vector registers
    vmovapd %xmm0, %xmm12    # alpha
    vmovapd %xmm1, %xmm13    # beta

    # Broadcast alpha and beta for vector lanes
    vbroadcastsd %xmm12, %ymm14
    vbroadcastsd %xmm13, %ymm15

    xorq %r10, %r10          # i = 0
.L_i_loop:
    cmpq %r12, %r10
    jge .L_done

    # A_row = A + i * nk * 8
    movq %r10, %r11
    imulq %r14, %r11
    leaq (%rbx,%r11,8), %r11

    # C_row = C + i * nj * 8
    movq %r10, %rcx
    imulq %r13, %rcx
    leaq (%r15,%rcx,8), %rdx

    # Process columns in chunks of 4
    xorq %r8, %r8            # j = 0
    movq %r13, %rax
    subq $4, %rax            # nj - 4
    cmpq %rax, %r8
    jg .L_j_rem_start        # if initial j > nj-4, skip vector loop

.L_j_vec_loop:
    # Load C[i][j..j+3] and scale by beta
    vmovupd (%rdx,%r8,8), %ymm0
    vmulpd %ymm15, %ymm0, %ymm0

    xorq %r9, %r9            # k = 0
.L_k_vec_loop:
    cmpq %r14, %r9
    jge .L_k_vec_done

    # tmp = alpha * A[i][k]
    vmovsd (%r11,%r9,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmulpd %ymm14, %ymm1, %ymm1

    # B index = k * nj + j
    movq %r9, %rcx
    imulq %r13, %rcx
    addq %r8, %rcx

    vmovupd (%rbp,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    incq %r9
    jmp .L_k_vec_loop

.L_k_vec_done:
    vmovupd %ymm0, (%rdx,%r8,8)

    addq $4, %r8
    cmpq %rax, %r8
    jle .L_j_vec_loop

    jmp .L_j_rem_start

.L_j_rem_start:
    # Remainder columns (scalar)
.L_j_rem_loop:
    cmpq %r13, %r8
    jge .L_j_rem_done

    # acc = beta * C[i][j]
    vmovsd (%rdx,%r8,8), %xmm0
    vmulsd %xmm13, %xmm0, %xmm0

    xorq %r9, %r9            # k = 0
.L_k_rem_loop:
    cmpq %r14, %r9
    jge .L_k_rem_done

    # tmp = alpha * A[i][k]
    vmovsd (%r11,%r9,8), %xmm1
    vmulsd %xmm12, %xmm1, %xmm1

    # B index = k * nj + j
    movq %r9, %rcx
    imulq %r13, %rcx
    addq %r8, %rcx

    vmovsd (%rbp,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    incq %r9
    jmp .L_k_rem_loop

.L_k_rem_done:
    vmovsd %xmm0, (%rdx,%r8,8)

    incq %r8
    jmp .L_j_rem_loop

.L_j_rem_done:
    incq %r10
    jmp .L_i_loop

.L_done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size gemm, .-gemm
