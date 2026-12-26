.globl mm2
mm2:
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # rsp+8 = B, rsp+16 = C, rsp+24 = D
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save parameters to preserved registers
    mov %rdi, %r12  # ni
    mov %rsi, %r13  # nj
    mov %rdx, %r14  # nk
    mov %rcx, %r15  # nl
    
    # Save pointers to available registers
    mov %r8, %rbx   # tmp
    mov %r9, %r10   # A
    mov 48(%rsp), %r8    # B
    mov 56(%rsp), %r9    # C
    mov 64(%rsp), %r11   # D
    
    # Phase 1: Compute tmp = alpha * A * B
    xor %rdi, %rdi  # i = 0
loop_i_phase1:
    cmp %r12, %rdi
    jge end_phase1
    
    xor %rsi, %rsi  # j = 0
loop_j_phase1:
    cmp %r13, %rsi
    jge end_j_phase1
    
    # Compute sum of A[i][k] * B[k][j]
    pxor %xmm2, %xmm2  # sum = 0.0
    xor %rcx, %rcx  # k = 0
loop_k_phase1:
    cmp %r14, %rcx
    jge end_k_phase1
    
    # Load A[i][k]
    mov %rdi, %rax
    imul %r14, %rax
    add %rcx, %rax
    movsd (%r10, %rax, 8), %xmm3
    
    # Load B[k][j]
    mov %rcx, %rax
    imul %r13, %rax
    add %rsi, %rax
    movsd (%r8, %rax, 8), %xmm4
    
    # Accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rcx
    jmp loop_k_phase1
    
end_k_phase1:
    # Store tmp[i][j] = alpha * sum
    mulsd %xmm0, %xmm2
    
    mov %rdi, %rax
    imul %r13, %rax
    add %rsi, %rax
    movsd %xmm2, (%rbx, %rax, 8)
    
    inc %rsi
    jmp loop_j_phase1
    
end_j_phase1:
    inc %rdi
    jmp loop_i_phase1
    
end_phase1:
    
    # Phase 2: Compute D = tmp * C + beta * D
    xor %rdi, %rdi  # i = 0
loop_i_phase2:
    cmp %r12, %rdi
    jge end_phase2
    
    xor %rsi, %rsi  # l = 0
loop_l_phase2:
    cmp %r15, %rsi
    jge end_l_phase2
    
    # Compute sum of tmp[i][j] * C[j][l]
    pxor %xmm2, %xmm2  # sum = 0.0
    xor %rcx, %rcx  # j = 0
loop_j_phase2:
    cmp %r13, %rcx
    jge end_j_phase2
    
    # Load tmp[i][j]
    mov %rdi, %rax
    imul %r13, %rax
    add %rcx, %rax
    movsd (%rbx, %rax, 8), %xmm3
    
    # Load C[j][l]
    mov %rcx, %rax
    imul %r15, %rax
    add %rsi, %rax
    movsd (%r9, %rax, 8), %xmm4
    
    # Accumulate
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rcx
    jmp loop_j_phase2
    
end_j_phase2:
    
    # Update D[i][l] = sum + beta * D[i][l]
    mov %rdi, %rax
    imul %r15, %rax
    add %rsi, %rax
    
    movsd (%r11, %rax, 8), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r11, %rax, 8)
    
    inc %rsi
    jmp loop_l_phase2
    
end_l_phase2:
    inc %rdi
    jmp loop_i_phase2
    
end_phase2:
    
    # Restore saved registers and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
