.globl gemm
.type gemm, @function

gemm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    vzeroupper

    # Save alpha and beta on stack (2 * 8 bytes)
    subq $16, %rsp
    vmovsd %xmm0, 0(%rsp)   # alpha
    vmovsd %xmm1, 8(%rsp)   # beta

    movq %rdi, %r12         # r12 = ni
    movq %rsi, %r13         # r13 = nj
    movq %rdx, %r14         # r14 = nk
    movq %r8, %r8           # r8 = A (already in r8)
    movq %r9, %r9           # r9 = B (already in r9)

    # rbx = nj & -4
    movq %rsi, %rbx
    andq $-4, %rbx

    # Broadcast beta to ymm5
    vbroadcastsd 8(%rsp), %ymm5

.L_row_loop:
    testq %r12, %r12
    jz .L_done

    # ---- Scale C row by beta ----
    xorq %r11, %r11         # j = 0
.L_beta_vec:
    cmpq %rbx, %r11
    jge .L_beta_scalar
    vmovupd (%rcx,%r11,8), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r11,8)
    addq $4, %r11
    jmp .L_beta_vec
.L_beta_scalar:
    cmpq %r13, %r11
    jge .L_beta_done
    vmovsd (%rcx,%r11,8), %xmm0
    vmulsd 8(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, (%rcx,%r11,8)
    incq %r11
    jmp .L_beta_scalar
.L_beta_done:

    # ---- k loop ----
    xorq %r11, %r11         # k = 0
    movq %r9, %r10          # r10 = B (row 0)
.L_k_loop:
    cmpq %r14, %r11
    jge .L_next_i

    # s = alpha * A[i][k]
    vmovsd (%r8,%r11,8), %xmm0       # A[i][k]
    vmulsd 0(%rsp), %xmm0, %xmm0     # alpha * A[i][k]
    vbroadcastsd %xmm0, %ymm2        # broadcast s

    # vector part: C[i][j..j+3] += s * B[k][j..j+3]
    xorq %rax, %rax         # j = 0
.L_k_vec:
    cmpq %rbx, %rax
    jge .L_k_scalar
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd (%rcx,%rax,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq $4, %rax
    jmp .L_k_vec
.L_k_scalar:
    cmpq %r13, %rax
    jge .L_k_done
    vmovsd (%r10,%rax,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd (%rcx,%rax,8), %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx,%rax,8)
    incq %rax
    jmp .L_k_scalar
.L_k_done:
    # advance B row by nj
    leaq (%r10,%r13,8), %r10
    incq %r11
    jmp .L_k_loop

.L_next_i:
    # advance C row and A row
    leaq (%rcx,%r13,8), %rcx
    leaq (%r8,%r14,8), %r8
    decq %r12
    jmp .L_row_loop

.L_done:
    vzeroupper
    addq $16, %rsp
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size gemm, .-gemm
