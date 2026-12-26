.globl mm2
mm2:
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Load stack arguments (after 4 pushes, they are at offset 40, 48, 56)
    mov 40(%rsp), %r10          # B
    mov 48(%rsp), %r11          # C
    mov 56(%rsp), %r12          # D
    
    # Phase 1: Compute tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j])
    xor %r13, %r13              # i = 0
    
loop_i_tmp:
    cmp %rdi, %r13              # if i >= ni, done
    jge done_tmp
    
    xor %r14, %r14              # j = 0
    
loop_j_tmp:
    cmp %rsi, %r14              # if j >= nj, next i
    jge next_i_tmp
    
    pxor %xmm2, %xmm2           # sum = 0.0
    xor %r15, %r15              # k = 0
    
loop_k_tmp:
    cmp %rdx, %r15              # if k >= nk, done with sum
    jge end_sum_tmp
    
    # Load A[i*nk + k]
    mov %r13, %rax
    imul %rdx, %rax
    add %r15, %rax
    movsd (%r9, %rax, 8), %xmm3
    
    # Load B[k*nj + j]
    mov %r15, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd (%r10, %rax, 8), %xmm4
    
    # Accumulate: sum += A[i][k] * B[k][j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp loop_k_tmp
    
end_sum_tmp:
    # Multiply by alpha and store in tmp[i][j]
    mulsd %xmm0, %xmm2
    
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd %xmm2, (%r8, %rax, 8)
    
    inc %r14
    jmp loop_j_tmp
    
next_i_tmp:
    inc %r13
    jmp loop_i_tmp
    
done_tmp:
    # Phase 2: Compute D[i][j] = beta * D[i][j] + sum_k(tmp[i][k] * C[k][j])
    xor %r13, %r13              # i = 0
    
loop_i_d:
    cmp %rdi, %r13              # if i >= ni, done
    jge done
    
    xor %r14, %r14              # j = 0
    
loop_j_d:
    cmp %rcx, %r14              # if j >= nl, next i
    jge next_i_d
    
    # Load D[i*nl + j] and multiply by beta
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r12, %rax, 8), %xmm2
    mulsd %xmm1, %xmm2
    
    # Compute sum_k(tmp[i][k] * C[k][j])
    pxor %xmm3, %xmm3           # sum = 0.0
    xor %r15, %r15              # k = 0
    
loop_k_d:
    cmp %rsi, %r15              # if k >= nj, done with sum
    jge end_sum_d
    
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
    
    # Accumulate: sum += tmp[i][k] * C[k][j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %r15
    jmp loop_k_d
    
end_sum_d:
    # Add to beta * D[i][j]
    addsd %xmm3, %xmm2
    
    # Store D[i][j]
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd %xmm2, (%r12, %rax, 8)
    
    inc %r14
    jmp loop_j_d
    
next_i_d:
    inc %r13
    jmp loop_i_d
    
done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
