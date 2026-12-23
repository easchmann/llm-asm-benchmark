.file "gemm.s"
.globl gemm
.type gemm, @function

gemm:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12        # r12 = ni
    mov %rsi, %r13        # r13 = nj
    mov %rdx, %r14        # r14 = nk
    mov %rcx, %r15        # r15 = C
    mov %r8,  %rbx        # rbx = A
    mov %r9,  %r11        # r11 = B
                          # xmm0 = alpha, xmm1 = beta

    # Precompute B column stride = nj * 8 bytes
    mov %r13, %r10
    shl $3, %r10

    xor %rax, %rax        # i = 0
.i_loop:
    cmp %rax, %r12
    jge .done

    # a_row_start = A + i * nk * 8
    mov %rax, %r8
    imul %r14, %r8
    shl $3, %r8
    lea (%rbx, %r8), %r8

    # c_ptr = C + i * nj * 8  (points to C[i][0])
    mov %rax, %rcx
    imul %r13, %rcx
    shl $3, %rcx
    lea (%r15, %rcx), %rcx

    xor %rdx, %rdx        # j = 0
.j_loop:
    cmp %rdx, %r13
    jge .next_i

    # b_ptr = B + j * 8  (points to B[0][j])
    mov %rdx, %r9
    shl $3, %r9
    lea (%r11, %r9), %r9

    # Inner k-loop: dot product of A[i,:] and B[:,j]
    xorpd %xmm2, %xmm2
    mov %r8, %rsi         # rsi = pointer into A row
    xor %rdi, %rdi        # k = 0

.k_loop:
    cmp %rdi, %r14
    jge .end_k

    movsd (%rsi), %xmm3
    movsd (%r9),  %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    addq $8, %rsi
    addq %r10, %r9
    incq %rdi
    jmp .k_loop

.end_k:
    # C[i][j] = alpha * sum + beta * C[i][j]
    mulsd %xmm0, %xmm2
    movsd (%rcx), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rcx)

    addq $8, %rcx         # advance C pointer
    incq %rdx             # j++
    jmp .j_loop

.next_i:
    incq %rax             # i++
    jmp .i_loop

.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size gemm, .-gemm
