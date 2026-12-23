.globl mm2
mm2:
    # Arguments (System V x86-64 calling convention):
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # xmm0 = alpha
    # xmm1 = beta
    # r8 = tmp
    # r9 = A
    # rsp+8 = B
    # rsp+16 = C
    # rsp+24 = D
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    # Load stack arguments
    # After 5 pushes + sub 8 = 48 byte offset from original rsp
    mov 56(%rsp), %r10      # B pointer
    mov 64(%rsp), %r11      # C pointer
    mov 72(%rsp), %r12      # D pointer
    
    # First computation: tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j])
    xor %r13, %r13          # i = 0
.loop_i_tmp:
    cmp %r13, %rdi
    jge .done_tmp
    
    xor %r14, %r14          # j = 0
.loop_j_tmp:
    cmp %r14, %rsi
    jge .next_i_tmp
    
    xorpd %xmm2, %xmm2      # sum accumulator
    xor %r15, %r15          # k = 0
.loop_k_tmp:
    cmp %r15, %rdx
    jge .end_k_tmp
    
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
    
    # Accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp .loop_k_tmp
.end_k_tmp:
    
    # tmp[i*nj + j] = alpha * accumulator
    mulsd %xmm0, %xmm2
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd %xmm2, (%r8, %rax, 8)
    
    inc %r14
    jmp .loop_j_tmp
.next_i_tmp:
    inc %r13
    jmp .loop_i_tmp
.done_tmp:
    
    # Second computation: D[i][j] = beta * D[i][j] + sum_k(tmp[i][k] * C[k][j])
    xor %r13, %r13          # i = 0
.loop_i_d:
    cmp %r13, %rdi
    jge .done_d
    
    xor %r14, %r14          # j = 0
.loop_j_d:
    cmp %r14, %rcx
    jge .next_i_d
    
    # Load D[i*nl + j] and scale by beta
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r12, %rax, 8), %xmm2
    mulsd %xmm1, %xmm2
    
    # Compute sum_k(tmp[i][k] * C[k][j])
    xorpd %xmm3, %xmm3      # sum accumulator
    xor %r15, %r15          # k = 0
.loop_k_d:
    cmp %r15, %rsi
    jge .end_k_d
    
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
    
    # Accumulate
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %r15
    jmp .loop_k_d
.end_k_d:
    
    # D[i][j] = beta*D[i][j] + sum
    addsd %xmm3, %xmm2
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd %xmm2, (%r12, %rax, 8)
    
    inc %r14
    jmp .loop_j_d
.next_i_d:
    inc %r13
    jmp .loop_i_d
.done_d:
    
    # Restore callee-saved registers
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
