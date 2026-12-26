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
    
    # Save parameters
    mov %rdi, %r12      # r12 = m
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A
    mov %rcx, %r15      # r15 = s
    # r8 = q (in r8)
    # r9 = p (in r9)
    mov 16(%rbp), %rbx  # rbx = r (7th argument)
    
    # Compute s = A^T * r
    # s[j] = sum_i(A[i*m + j] * r[i])
    xor %rcx, %rcx      # rcx = j
.s_j_loop:
    cmp %rcx, %r12
    jge .s_done
    
    xorpd %xmm0, %xmm0  # accumulator = 0
    xor %rax, %rax      # rax = i
.s_i_loop:
    cmp %rax, %r13
    jge .s_i_loop_end
    
    # Load r[i]
    movsd (%rbx, %rax, 8), %xmm1
    
    # Compute offset i*m + j
    mov %rax, %r10
    imul %r12, %r10
    add %rcx, %r10
    
    # Load A[i*m + j]
    movsd (%r14, %r10, 8), %xmm2
    
    # Accumulate: xmm0 += A[i*m + j] * r[i]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    
    inc %rax
    jmp .s_i_loop
    
.s_i_loop_end:
    # Store s[j]
    movsd %xmm0, (%r15, %rcx, 8)
    inc %rcx
    jmp .s_j_loop
    
.s_done:
    # Compute q = A * p
    # q[i] = sum_j(A[i*m + j] * p[j])
    xor %rax, %rax      # rax = i
.q_i_loop:
    cmp %rax, %r13
    jge .q_done
    
    xorpd %xmm0, %xmm0  # accumulator = 0
    xor %rcx, %rcx      # rcx = j
.q_j_loop:
    cmp %rcx, %r12
    jge .q_j_loop_end
    
    # Load p[j]
    movsd (%r9, %rcx, 8), %xmm1
    
    # Compute offset i*m + j
    mov %rax, %r10
    imul %r12, %r10
    add %rcx, %r10
    
    # Load A[i*m + j]
    movsd (%r14, %r10, 8), %xmm2
    
    # Accumulate: xmm0 += A[i*m + j] * p[j]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    
    inc %rcx
    jmp .q_j_loop
    
.q_j_loop_end:
    # Store q[i]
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
