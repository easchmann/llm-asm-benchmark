.globl mm2
mm2:
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments already in registers per System V AMD64 ABI:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    
    # Load remaining stack arguments (after 4 pushes, +32 bytes offset)
    mov 40(%rsp), %r10  # B pointer
    mov 48(%rsp), %r11  # C pointer
    mov 56(%rsp), %r12  # D pointer
    
    # Compute tmp = alpha * A * B
    xor %r13, %r13      # i = 0
.loop_i_ab:
    cmp %rdi, %r13
    jge .end_i_ab
    
    xor %r14, %r14      # j = 0
.loop_j_ab:
    cmp %rsi, %r14
    jge .end_j_ab
    
    xorpd %xmm2, %xmm2  # accumulator = 0
    xor %r15, %r15      # k = 0
.loop_k_ab:
    cmp %rdx, %r15
    jge .end_k_ab
    
    # Load A[i*nk + k]
    mov %r13, %rax
    imul %rdx, %rax
    add %r15, %rax
    movsd (%r9,%rax,8), %xmm3
    
    # Load B[k*nj + j]
    mov %r15, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd (%r10,%rax,8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp .loop_k_ab
.end_k_ab:
    
    mulsd %xmm0, %xmm2
    
    # Store to tmp[i*nj + j]
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd %xmm2, (%r8,%rax,8)
    
    inc %r14
    jmp .loop_j_ab
.end_j_ab:
    
    inc %r13
    jmp .loop_i_ab
.end_i_ab:
    
    # Compute D = tmp * C + beta * D
    xor %r13, %r13      # i = 0
.loop_i_cd:
    cmp %rdi, %r13
    jge .end_i_cd
    
    xor %r14, %r14      # l = 0
.loop_l_cd:
    cmp %rcx, %r14
    jge .end_l_cd
    
    xorpd %xmm2, %xmm2  # accumulator = 0
    xor %r15, %r15      # j = 0
.loop_j_cd:
    cmp %rsi, %r15
    jge .end_j_cd
    
    # Load tmp[i*nj + j]
    mov %r13, %rax
    imul %rsi, %rax
    add %r15, %rax
    movsd (%r8,%rax,8), %xmm3
    
    # Load C[j*nl + l]
    mov %r15, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r11,%rax,8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp .loop_j_cd
.end_j_cd:
    
    # Load D[i*nl + l], multiply by beta, and add to accumulator
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r12,%rax,8), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm3, %xmm2
    
    movsd %xmm2, (%r12,%rax,8)
    
    inc %r14
    jmp .loop_l_cd
.end_l_cd:
    
    inc %r13
    jmp .loop_i_cd
.end_i_cd:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
