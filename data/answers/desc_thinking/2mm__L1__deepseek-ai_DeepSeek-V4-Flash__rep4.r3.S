.globl mm2
.text

mm2:
    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    subq $24, %rsp

    # Stack layout:
    # 0(%rsp) = tmp pointer
    # 8(%rsp) = A pointer  
    # 16(%rsp) = D pointer
    # 24(%rsp) = saved registers start
    # Original stack args (before pushes and sub):
    #   return addr at 0, tmp at 8, A at 16, B at 24, C at 32, D at 40
    # Offset from original rsp = 24 + 48 = 72
    # So: B = 24+72 = 96(%rsp), C = 32+72 = 104(%rsp), D = 40+72 = 112(%rsp)

    # Save arguments
    movq %rdi, %r12    # ni
    movq %rsi, %r13    # nj
    movq %rdx, %r14    # nk
    movq %rcx, %r15    # nl

    # Load pointers from stack
    movq 96(%rsp), %rbx  # B
    movq 104(%rsp), %rbp # C
    movq 112(%rsp), %rax # D
    movq %rax, 16(%rsp)  # save D
    movq 80(%rsp), %rax  # tmp
    movq %rax, 0(%rsp)   # save tmp
    movq 88(%rsp), %rax  # A
    movq %rax, 8(%rsp)   # save A

    # Phase 1: tmp = alpha * A * B
    xor %r8d, %r8d       # i = 0
    .L1_outer:
    cmp %r12, %r8
    jge .L1_done

    xor %r9d, %r9d       # j = 0
    .L1_inner:
    cmp %r13, %r9
    jge .L1_next_i

    vxorpd %xmm2, %xmm2, %xmm2  # accumulator = 0
    xor %r10d, %r10d     # k = 0
    .L1_k_loop:
    cmp %r14, %r10
    jge .L1_sum_done

    # A[i][k] at index i*nk + k
    mov %r8, %rax
    imul %r14, %rax
    add %r10, %rax
    movq 8(%rsp), %rcx
    movsd (%rcx, %rax, 8), %xmm3

    # B[k][j] at index k*nj + j
    mov %r10, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd (%rbx, %rax, 8), %xmm4

    vmulsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2

    inc %r10
    jmp .L1_k_loop

    .L1_sum_done:
    # Multiply by alpha (xmm0)
    vmulsd %xmm0, %xmm2, %xmm2
    # Store to tmp[i][j] at index i*nj + j
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movq 0(%rsp), %rcx
    movsd %xmm2, (%rcx, %rax, 8)

    inc %r9
    jmp .L1_inner

    .L1_next_i:
    inc %r8
    jmp .L1_outer

    .L1_done:

    # Phase 2: D = beta * D + tmp * C
    xor %r8d, %r8d       # i = 0
    .L2_outer:
    cmp %r12, %r8
    jge .L2_done

    xor %r9d, %r9d       # j = 0
    .L2_inner:
    cmp %r15, %r9
    jge .L2_next_i

    vxorpd %xmm2, %xmm2, %xmm2  # accumulator = 0
    xor %r10d, %r10d     # k = 0
    .L2_k_loop:
    cmp %r13, %r10
    jge .L2_sum_done

    # tmp[i][k] at index i*nj + k
    mov %r8, %rax
    imul %r13, %rax
    add %r10, %rax
    movq 0(%rsp), %rcx
    movsd (%rcx, %rax, 8), %xmm3

    # C[k][j] at index k*nl + j
    mov %r10, %rax
    imul %r15, %rax
    add %r9, %rax
    movsd (%rbp, %rax, 8), %xmm4

    vmulsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2

    inc %r10
    jmp .L2_k_loop

    .L2_sum_done:
    # D[i][j] = beta * D[i][j] + sum
    mov %r8, %rax
    imul %r15, %rax
    add %r9, %rax
    movq 16(%rsp), %rcx
    movsd (%rcx, %rax, 8), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    movsd %xmm2, (%rcx, %rax, 8)

    inc %r9
    jmp .L2_inner

    .L2_next_i:
    inc %r8
    jmp .L2_outer

    .L2_done:

    # Restore stack and return
    addq $24, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
