.globl bicg

bicg:
    # Arguments (System V x86-64):
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # [rsp + 8] = r (after call, before any push)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    
    # Retrieve 7th argument (r) from stack
    mov 16(%rbp), %r10
    
    # Initialize s to zero (m elements)
    xor %rbx, %rbx
init_s_loop:
    cmp %rbx, %rdi
    jge init_q
    movq $0, (%rcx, %rbx, 8)
    inc %rbx
    jmp init_s_loop
    
init_q:
    # Initialize q to zero (n elements)
    xor %rbx, %rbx
init_q_loop:
    cmp %rbx, %rsi
    jge compute
    movq $0, (%r8, %rbx, 8)
    inc %rbx
    jmp init_q_loop
    
compute:
    xor %r12, %r12          # i = 0
    
loop_i:
    cmp %r12, %rsi          # if (i >= n) break
    jge end_compute
    
    pxor %xmm0, %xmm0       # q[i] accumulator = 0
    
    movsd (%r10, %r12, 8), %xmm3  # xmm3 = r[i]
    
    xor %rbx, %rbx          # j = 0
    
loop_j:
    cmp %rbx, %rdi          # if (j >= m) break
    jge end_j
    
    # Compute index = i * m + j
    mov %r12, %rax
    imul %rdi, %rax
    add %rbx, %rax
    
    # Load A[i*m + j]
    movsd (%rdx, %rax, 8), %xmm1
    
    # Load p[j]
    movsd (%r9, %rbx, 8), %xmm2
    
    # q[i] += A[i*m + j] * p[j]
    movsd %xmm1, %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm0
    
    # s[j] += A[i*m + j] * r[i]
    mulsd %xmm3, %xmm1
    movsd (%rcx, %rbx, 8), %xmm5
    addsd %xmm1, %xmm5
    movsd %xmm5, (%rcx, %rbx, 8)
    
    inc %rbx
    jmp loop_j
    
end_j:
    # Store q[i]
    movsd %xmm0, (%r8, %r12, 8)
    
    inc %r12
    jmp loop_i
    
end_compute:
    pop %r12
    pop %rbx
    pop %rbp
    ret
