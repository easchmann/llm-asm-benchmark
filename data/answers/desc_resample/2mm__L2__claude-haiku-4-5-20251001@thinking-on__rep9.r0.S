.globl mm2
mm2:
    # Arguments:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # r8 = tmp (double*)
    # r9 = A (double*)
    # [rsp + 8] = B (double*)
    # [rsp + 16] = C (double*)
    # [rsp + 24] = D (double*)
    
    push %rbp
    mov %rsp, %rbp
    
    # Save callee-saved registers we'll use
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp  # Space for alpha and beta
    
    # Save floating-point arguments
    movsd %xmm0, 0(%rsp)   # alpha
    movsd %xmm1, 8(%rsp)   # beta
    
    # Save/convert pointer arguments
    mov %r8, %r10   # tmp
    mov %r9, %r11   # A
    mov 16(%rbp), %r12  # B
    mov 24(%rbp), %r13  # C
    mov 32(%rbp), %r14  # D
    
    # Phase 1: Compute tmp = alpha * A * B
    # For each i from 0 to ni-1
    xor %r8, %r8
.L1_i:
    cmp %rdi, %r8
    jge .L1_i_end
    
    # For each j from 0 to nj-1
    xor %r9, %r9
.L1_j:
    cmp %rsi, %r9
    jge .L1_j_end
    
    # Accumulator for sum of A[i][k] * B[k][j]
    pxor %xmm2, %xmm2
    
    # For each k from 0 to nk-1
    xor %r15, %r15
.L1_k:
    cmp %rdx, %r15
    jge .L1_k_end
    
    # Load A[i][k] where index = i*nk + k
    mov %r8, %rax
    imul %rdx, %rax
    add %r15, %rax
    movsd (%r11, %rax, 8), %xmm3
    
    # Load B[k][j] where index = k*nj + j
    mov %r15, %rax
    imul %rsi, %rax
    add %r9, %rax
    movsd (%r12, %rax, 8), %xmm4
    
    # Accumulate A[i][k] * B[k][j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp .L1_k
.L1_k_end:
    
    # Multiply by alpha
    movsd 0(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    
    # Store tmp[i][j] where index = i*nj + j
    mov %r8, %rax
    imul %rsi, %rax
    add %r9, %rax
    movsd %xmm2, (%r10, %rax, 8)
    
    inc %r9
    jmp .L1_j
.L1_j_end:
    
    inc %r8
    jmp .L1_i
.L1_i_end:
    
    # Phase 2: Compute D = tmp * C + beta * D
    # For each i from 0 to ni-1
    xor %r8, %r8
.L2_i:
    cmp %rdi, %r8
    jge .L2_i_end
    
    # For each l from 0 to nl-1
    xor %r15, %r15
.L2_l:
    cmp %rcx, %r15
    jge .L2_l_end
    
    # Load D[i][l] where index = i*nl + l, multiply by beta
    mov %r8, %rax
    imul %rcx, %rax
    add %r15, %rax
    movsd (%r14, %rax, 8), %xmm2
    movsd 8(%rsp), %xmm3   # beta
    mulsd %xmm3, %xmm2     # beta * D[i][l]
    
    # Accumulator for sum of tmp[i][j] * C[j][l]
    pxor %xmm4, %xmm4
    
    # For each j from 0 to nj-1
    xor %r9, %r9
.L2_j:
    cmp %rsi, %r9
    jge .L2_j_end
    
    # Load tmp[i][j] where index = i*nj + j
    mov %r8, %rax
    imul %rsi, %rax
    add %r9, %rax
    movsd (%r10, %rax, 8), %xmm5
    
    # Load C[j][l] where index = j*nl + l
    mov %r9, %rax
    imul %rcx, %rax
    add %r15, %rax
    movsd (%r13, %rax, 8), %xmm6
    
    # Accumulate tmp[i][j] * C[j][l]
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    inc %r9
    jmp .L2_j
.L2_j_end:
    
    # Add accumulator to beta*D[i][l] and store in D[i][l]
    addsd %xmm4, %xmm2
    mov %r8, %rax
    imul %rcx, %rax
    add %r15, %rax
    movsd %xmm2, (%r14, %rax, 8)
    
    inc %r15
    jmp .L2_l
.L2_l_end:
    
    inc %r8
    jmp .L2_i
.L2_i_end:
    
    # Restore and return
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret
