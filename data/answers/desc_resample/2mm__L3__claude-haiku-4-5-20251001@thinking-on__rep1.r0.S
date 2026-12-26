.text
.globl mm2

mm2:
    push %rbp
    mov %rsp, %rbp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save dimensions in callee-saved registers
    mov %rdi, %r12  # ni
    mov %rsi, %r13  # nj
    mov %rdx, %r14  # nk
    mov %rcx, %r15  # nl
    
    # Load pointers from stack
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A, [rbp+16]=B, [rbp+24]=C, [rbp+32]=D
    mov 16(%rbp), %rbx  # B
    mov 24(%rbp), %r10  # C
    mov 32(%rbp), %r11  # D
    
    # Step 1: Compute tmp = A * B * alpha
    xor %rcx, %rcx      # i = 0
    
L1_i:
    cmp %r12, %rcx
    jge L1_end
    
    xor %rsi, %rsi      # j = 0
    
L1_j:
    cmp %r13, %rsi
    jge L1_j_end
    
    xorpd %xmm2, %xmm2  # sum = 0
    xor %rdx, %rdx      # k = 0
    
L1_k:
    cmp %r14, %rdx
    jge L1_k_end
    
    # Load A[i,k] where A is ni x nk matrix
    mov %rcx, %rax
    imul %r14, %rax     # i*nk
    add %rdx, %rax      # i*nk + k
    shl $3, %rax        # multiply by 8 for double
    movsd (%r9,%rax), %xmm3
    
    # Load B[k,j] where B is nk x nj matrix
    mov %rdx, %rax
    imul %r13, %rax     # k*nj
    add %rsi, %rax      # k*nj + j
    shl $3, %rax
    movsd (%rbx,%rax), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rdx
    jmp L1_k
    
L1_k_end:
    # Multiply sum by alpha
    mulsd %xmm0, %xmm2
    
    # Store tmp[i,j]
    mov %rcx, %rax
    imul %r13, %rax     # i*nj
    add %rsi, %rax      # i*nj + j
    shl $3, %rax
    movsd %xmm2, (%r8,%rax)
    
    inc %rsi
    jmp L1_j
    
L1_j_end:
    inc %rcx
    jmp L1_i
    
L1_end:
    
    # Step 2: Compute D = D*beta + tmp * C
    xor %rcx, %rcx      # i = 0
    
L2_i:
    cmp %r12, %rcx
    jge L2_end
    
    xor %rsi, %rsi      # l = 0
    
L2_l:
    cmp %r15, %rsi
    jge L2_l_end
    
    # Load D[i,l] and multiply by beta
    mov %rcx, %rax
    imul %r15, %rax     # i*nl
    add %rsi, %rax      # i*nl + l
    shl $3, %rax
    movsd (%r11,%rax), %xmm2
    mulsd %xmm1, %xmm2  # D[i,l] * beta
    
    # Compute sum_j(tmp[i,j] * C[j,l])
    xorpd %xmm3, %xmm3  # sum = 0
    xor %rdx, %rdx      # j = 0
    
L2_j:
    cmp %r13, %rdx
    jge L2_j_end
    
    # Load tmp[i,j]
    mov %rcx, %rax
    imul %r13, %rax     # i*nj
    add %rdx, %rax      # i*nj + j
    shl $3, %rax
    movsd (%r8,%rax), %xmm4
    
    # Load C[j,l] where C is nj x nl matrix
    mov %rdx, %rax
    imul %r15, %rax     # j*nl
    add %rsi, %rax      # j*nl + l
    shl $3, %rax
    movsd (%r10,%rax), %xmm5
    
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %rdx
    jmp L2_j
    
L2_j_end:
    # D[i,l] = D[i,l]*beta + sum
    addsd %xmm3, %xmm2
    
    # Store back to D[i,l]
    mov %rcx, %rax
    imul %r15, %rax     # i*nl
    add %rsi, %rax      # i*nl + l
    shl $3, %rax
    movsd %xmm2, (%r11,%rax)
    
    inc %rsi
    jmp L2_l
    
L2_l_end:
    inc %rcx
    jmp L2_i
    
L2_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    leave
    ret
