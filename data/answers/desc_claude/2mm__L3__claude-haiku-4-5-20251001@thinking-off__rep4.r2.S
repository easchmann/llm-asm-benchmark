.globl mm2
.type mm2, @function

mm2:
    # Arguments (System V AMD64 ABI):
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # r8 = alpha (double), r9 = beta (double) - wait, these should be xmm0, xmm1
    # Actually: rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
    # Stack: tmp, A, B, C, D
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub $16, %rsp
    
    # Save xmm values and dimensions
    movsd %xmm0, -8(%rbp)   # alpha
    movsd %xmm1, -16(%rbp)  # beta
    mov %rcx, %r15          # save nl
    
    # Load pointer arguments from stack
    mov 16(%rbp), %r10      # tmp
    mov 24(%rbp), %r11      # A
    mov 32(%rbp), %r12      # B
    mov 40(%rbp), %r13      # C
    mov 48(%rbp), %r14      # D
    
    # First phase: tmp = alpha * (A * B)
    xor %r8d, %r8d          # i = 0
    
outer_i:
    cmp %rdi, %r8           # i < ni
    jge outer_i_done
    
    xor %r9d, %r9d          # j = 0
    
outer_j:
    cmp %rsi, %r9           # j < nj
    jge outer_j_done
    
    xorpd %xmm2, %xmm2      # accumulator = 0
    xor %rcx, %rcx          # k = 0
    
inner_k:
    cmp %rdx, %rcx          # k < nk
    jge inner_k_done
    
    # Compute offset for A[i][k] = i*nk + k
    mov %r8, %rax
    imul %rdx, %rax
    add %rcx, %rax
    shl $3, %rax
    movsd (%r11, %rax), %xmm3
    
    # Compute offset for B[k][j] = k*nj + j
    mov %rcx, %rax
    imul %rsi, %rax
    add %r9, %rax
    shl $3, %rax
    movsd (%r12, %rax), %xmm4
    
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    
    inc %rcx
    jmp inner_k
    
inner_k_done:
    # Scale by alpha and store
    movsd -8(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    mov %r8, %rax
    imul %rsi, %rax
    add %r9, %rax
    shl $3, %rax
    movsd %xmm2, (%r10, %rax)
    
    inc %r9
    jmp outer_j
    
outer_j_done:
    inc %r8
    jmp outer_i
    
outer_i_done:
    # Second phase: D = beta * D + tmp * C
    xor %r8d, %r8d          # i = 0
    
d_outer_i:
    cmp %rdi, %r8           # i < ni
    jge d_outer_i_done
    
    xor %r9d, %r9d          # l = 0
    
d_outer_l:
    cmp %r15, %r9           # l < nl
    jge d_outer_l_done
    
    # Load D[i][l] and scale by beta
    mov %r8, %rax
    imul %r15, %rax
    add %r9, %rax
    shl $3, %rax
    movsd (%r14, %rax), %xmm2
    movsd -16(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    # Sum tmp[i][j] * C[j][l] for all j
    xor %rcx, %rcx          # j = 0
    
d_inner_j:
    cmp %rsi, %rcx          # j < nj
    jge d_inner_j_done
    
    # Load tmp[i][j]
    mov %r8, %rax
    imul %rsi, %rax
    add %rcx, %rax
    shl $3, %rax
    movsd (%r10, %rax), %xmm3
    
    # Load C[j][l]
    mov %rcx, %rax
    imul %r15, %rax
    add %r9, %rax
    shl $3, %rax
    movsd (%r13, %rax), %xmm4
    
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    
    inc %rcx
    jmp d_inner_j
    
d_inner_j_done:
    # Store D[i][l]
    mov %r8, %rax
    imul %r15, %rax
    add %r9, %rax
    shl $3, %rax
    movsd %xmm2, (%r14, %rax)
    
    inc %r9
    jmp d_outer_l
    
d_outer_l_done:
    inc %r8
    jmp d_outer_i
    
d_outer_i_done:
    add $16, %rsp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
