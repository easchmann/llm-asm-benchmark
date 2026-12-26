.text
.globl mm2
.type mm2, @function
mm2:
    # Save callee-saved registers we use as scratch/persistent
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Stack layout now:
    # [rsp+48] = return address
    # [rsp+56] = B
    # [rsp+64] = C
    # [rsp+72] = D
    mov 56(%rsp), %rbx      # B
    mov 64(%rsp), %r12      # C
    mov 72(%rsp), %r13      # D

    # Register assignment (constants throughout):
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # r8 = tmp, r9 = A, rbx = B, r12 = C, r13 = D
    # xmm0 = alpha, xmm1 = beta

    # -----------------------------------------------------
    # First loop: tmp[i*nj+j] = sum_k alpha * A[i*nk+k] * B[k*nj+j]
    # -----------------------------------------------------
    xor %rax, %rax          # i = 0
L1_i:
    cmp %rdi, %rax
    jge L1_i_end

    xor %r10, %r10           # j = 0
L1_j:
    cmp %rsi, %r10
    jge L1_j_end

    xorps %xmm2, %xmm2       # acc = 0.0
    xor %r11, %r11           # k = 0
L1_k:
    cmp %rdx, %r11
    jge L1_k_end

    # addr A = i*nk + k
    mov %rax, %r14
    imul %rdx, %r14
    add %r11, %r14
    movsd (%r9,%r14,8), %xmm3
    mulsd %xmm0, %xmm3       # * alpha

    # addr B = k*nj + j
    mov %r11, %r15
    imul %rsi, %r15
    add %r10, %r15
    movsd (%rbx,%r15,8), %xmm4
    mulsd %xmm4, %xmm3

    addsd %xmm3, %xmm2

    inc %r11
    jmp L1_k
L1_k_end:
    # store tmp[i*nj+j]
    mov %rax, %r14
    imul %rsi, %r14
    add %r10, %r14
    movsd %xmm2, (%r8,%r14,8)

    inc %r10
    jmp L1_j
L1_j_end:
    inc %rax
    jmp L1_i
L1_i_end:

    # -----------------------------------------------------
    # Second loop: D[i*nl+j] = D[i*nl+j]*beta + sum_k tmp[i*nj+k]*C[k*nl+j]
    # -----------------------------------------------------
    xor %rax, %rax          # i = 0
L2_i:
    cmp %rdi, %rax
    jge L2_i_end

    xor %r10, %r10           # j = 0
L2_j:
    cmp %rcx, %r10
    jge L2_j_end

    # D index = i*nl + j
    mov %rax, %r14
    imul %rcx, %r14
    add %r10, %r14
    movsd (%r13,%r14,8), %xmm2
    mulsd %xmm1, %xmm2        # * beta

    xor %r11, %r11            # k = 0
L2_k:
    cmp %rsi, %r11            # nj
    jge L2_k_end

    # tmp[i*nj+k]
    mov %rax, %r15
    imul %rsi, %r15
    add %r11, %r15
    movsd (%r8,%r15,8), %xmm3

    # C[k*nl+j]
    mov %r11, %rbp
    imul %rcx, %rbp
    add %r10, %rbp
    movsd (%r12,%rbp,8), %xmm4

    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    inc %r11
    jmp L2_k
L2_k_end:
    movsd %xmm2, (%r13,%r14,8)

    inc %r10
    jmp L2_j
L2_j_end:
    inc %rax
    jmp L2_i
L2_i_end:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size mm2, .-mm2
