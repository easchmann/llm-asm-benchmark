.section .text
.globl bicg
.type bicg, @function

bicg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12      # r12 = m
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A
    mov %rcx, %r15      # r15 = s
    mov 16(%rbp), %rbx  # rbx = r (7th parameter from stack)
    
    # Initialize s to 0
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
.init_s:
    cmp %rcx, %r12
    jge .s_compute
    movsd %xmm0, (%r15, %rcx, 8)
    inc %rcx
    jmp .init_s
    
.s_compute:
    # Compute s = A^T * r
    # s[j] = sum_i(A[i*m + j] * r[i])
    xor %rcx, %rcx      # j counter
.s_j_loop:
    cmp %rcx, %r12
    jge .s_done
    
    # Check if we can process 4 columns at once
    mov %r12, %r10
    sub %rcx, %r10
    cmp $4, %r10
    jl .s_j_scalar
    
    # Vector case: process 4 columns
    vxorpd %ymm0, %ymm0, %ymm0
    
    xor %rax, %rax      # i counter
.s_i_loop_vec:
    cmp %rax, %r13
    jge .s_j_next_vec
    
    # Load r[i] and broadcast to all 4 lanes
    movsd (%rbx, %rax, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    
    # Compute A[i*m + j] address
    mov %rax, %r10
    imul %r12, %r10
    add %rcx, %r10
    
    # Load A[i*m + j..j+3]
    vmovupd (%r14, %r10, 8), %ymm2
    
    # Multiply and accumulate
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    
    inc %rax
    jmp .s_i_loop_vec
    
.s_j_next_vec:
    vmovupd %ymm0, (%r15, %rcx, 8)
    add $4, %rcx
    jmp .s_j_loop
    
.s_j_scalar:
    # Scalar case: process 1 column
    xorpd %xmm0, %xmm0
    
    xor %rax, %rax      # i counter
.s_i_loop_scalar:
    cmp %rax, %r13
    jge .s_j_next_scalar
    
    movsd (%rbx, %rax, 8), %xmm1
    
    mov %rax, %r10
    imul %r12, %r10
    add %rcx, %r10
    
    movsd (%r14, %r10, 8), %xmm2
    
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    
    inc %rax
    jmp .s_i_loop_scalar
    
.s_j_next_scalar:
    movsd %xmm0, (%r15, %rcx, 8)
    inc %rcx
    jmp .s_j_loop
    
.s_done:
    # Compute q = A * p
    # q[i] = sum_j(A[i*m + j] * p[j])
    xor %rax, %rax      # i counter
.q_i_loop:
    cmp %rax, %r13
    jge .q_done
    
    xorpd %xmm0, %xmm0
    
    xor %rcx, %rcx      # j counter
.q_j_loop:
    cmp %rcx, %r12
    jge .q_i_next
    
    movsd (%r9, %rcx, 8), %xmm1
    
    mov %rax, %r10
    imul %r12, %r10
    add %rcx, %r10
    
    movsd (%r14, %r10, 8), %xmm2
    
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    
    inc %rcx
    jmp .q_j_loop
    
.q_i_next:
    movsd %xmm0, (%r8, %rax, 8)
    inc %rax
    jmp .q_i_loop
    
.q_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
