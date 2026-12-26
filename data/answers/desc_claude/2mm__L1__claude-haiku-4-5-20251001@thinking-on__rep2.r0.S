.globl mm2
mm2:
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # rsp+8 = B, rsp+16 = C, rsp+24 = D
    
    # Save callee-saved registers and align stack
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbx
    sub $8, %rsp
    
    # Load stack arguments (B, C, D pointers)
    # After 5 pushes (40 bytes) + sub 8 = 48 bytes offset
    mov 56(%rsp), %r10      # B pointer
    mov 64(%rsp), %r11      # C pointer
    mov 72(%rsp), %r12      # D pointer
    
    # Compute tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j])
    xor %r13, %r13          # i = 0
.loop_i_tmp:
    cmp %r13, %rdi
    jge .end_loop_i_tmp
    
    xor %r14, %r14          # j = 0
.loop_j_tmp:
    cmp %r14, %rsi
    jge .end_loop_j_tmp
    
    xorpd %xmm2, %xmm2      # accumulator = 0
    xor %r15, %r15          # k = 0
.loop_k_tmp:
    cmp %r15, %rdx
    jge .end_loop_k_tmp
    
    # Load A[i*nk + k]
    mov %r13, %rax
    imul %rdx, %rax         # rax = i * nk
    add %r15, %rax          # rax = i * nk + k
    movsd (%r9, %rax, 8), %xmm3
    
    # Load B[k*nj + j]
    mov %r15, %rax
    imul %rsi, %rax         # rax = k * nj
    add %r14, %rax          # rax = k * nj + j
    movsd (%r10, %rax, 8), %xmm4
    
    # Multiply and accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp .loop_k_tmp
.end_loop_k_tmp:
    
    # tmp[i*nj + j] = alpha * accumulator
    mulsd %xmm0, %xmm2
    
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd %xmm2, (%r8, %rax, 8)
    
    inc %r14
    jmp .loop_j_tmp
.end_loop_j_tmp:
    
    inc %r13
    jmp .loop_i_tmp
.end_loop_i_tmp:
    
    # Compute D[i][j] = beta * D[i][j] + sum_k(tmp[i][k] * C[k][j])
    xor %r13, %r13          # i = 0
.loop_i_d:
    cmp %r13, %rdi
    jge .end_loop_i_d
    
    xor %r14, %r14          # j = 0
.loop_j_d:
    cmp %r14, %rcx
    jge .end_loop_j_d
    
    # Load D[i*nl + j] and multiply by beta
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r12, %rax, 8), %xmm2
    mulsd %xmm1, %xmm2
    
    # Accumulator for tmp * C sum
    xorpd %xmm3, %xmm3
    xor %r15, %r15          # k = 0
.loop_k_d:
    cmp %r15, %rsi
    jge .end_loop_k_d
    
    # Load tmp[i*nj + k]
    mov %r13, %rax
    imul %rsi, %rax
    add %r15, %rax
    movsd (%r8, %rax, 8), %xmm4
    
    # Load C[k*nl + j]
    mov %r15, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r11, %rax, 8), %xmm5
    
    # Multiply and accumulate
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %r15
    jmp .loop_k_d
.end_loop_k_d:
    
    # D[i][j] = beta * D[i][j] + accumulator
    addsd %xmm3, %xmm2
    
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd %xmm2, (%r12, %rax, 8)
    
    inc %r14
    jmp .loop_j_d
.end_loop_j_d:
    
    inc %r13
    jmp .loop_i_d
.end_loop_i_d:
    
    # Restore registers and return
    add $8, %rsp
    pop %rbx
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
