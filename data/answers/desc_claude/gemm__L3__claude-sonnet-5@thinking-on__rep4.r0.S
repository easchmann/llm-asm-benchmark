    .text
    .globl gemm
    .type gemm, @function
gemm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Parameters:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B

    vbroadcastsd %xmm1, %ymm1     # ymm1 = beta broadcast (low 64 bits still = beta)

    xor %rbx, %rbx                # i = 0

i_loop:
    cmp %rdi, %rbx
    jge i_loop_end

    # Ci = C + i*nj*8
    mov %rbx, %rax
    imul %rsi, %rax
    lea (%rcx,%rax,8), %r12

    # Arow = A + i*nk*8
    mov %rbx, %rax
    imul %rdx, %rax
    lea (%r8,%rax,8), %r13

    # Scale Ci[0..nj-1] by beta
    xor %rbp, %rbp                # j = 0
scale_loop:
    mov %rsi, %rax
    sub %rbp, %rax
    cmp $4, %rax
    jl scale_tail
    vmovupd (%r12,%rbp,8), %ymm4
    vmulpd %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%r12,%rbp,8)
    add $4, %rbp
    jmp scale_loop
scale_tail:
    cmp %rsi, %rbp
    jge scale_done
    vmovsd (%r12,%rbp,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%r12,%rbp,8)
    inc %rbp
    jmp scale_tail
scale_done:

    xor %r14, %r14                # k = 0
k_loop:
    cmp %rdx, %r14
    jge k_loop_end

    vmovsd (%r13,%r14,8), %xmm5   # a = Arow[k]
    vmulsd %xmm0, %xmm5, %xmm5    # alpha_a = alpha * a
    vbroadcastsd %xmm5, %ymm5     # broadcast alpha_a across ymm5

    # Bk = B + k*nj*8
    mov %r14, %rax
    imul %rsi, %rax
    lea (%r9,%rax,8), %r15

    xor %rbp, %rbp                # j = 0
j_loop:
    mov %rsi, %rax
    sub %rbp, %rax
    cmp $4, %rax
    jl j_tail
    vmovupd (%r15,%rbp,8), %ymm6
    vmovupd (%r12,%rbp,8), %ymm7
    vmulpd %ymm5, %ymm6, %ymm6
    vaddpd %ymm7, %ymm6, %ymm7
    vmovupd %ymm7, (%r12,%rbp,8)
    add $4, %rbp
    jmp j_loop
j_tail:
    cmp %rsi, %rbp
    jge j_done
    vmovsd (%r15,%rbp,8), %xmm6
    vmovsd (%r12,%rbp,8), %xmm7
    vmulsd %xmm5, %xmm6, %xmm6
    vaddsd %xmm7, %xmm6, %xmm7
    vmovsd %xmm7, (%r12,%rbp,8)
    inc %rbp
    jmp j_tail
j_done:

    inc %r14
    jmp k_loop
k_loop_end:

    inc %rbx
    jmp i_loop
i_loop_end:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size gemm, .-gemm
