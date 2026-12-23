.globl mm2
mm2:
    push %rbx
    push %r12
    push %r13
    push %r14
    
    # Arguments (per System V AMD64 ABI):
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp (7th arg), r9 = A (8th arg)
    # [rsp+40] = B (9th arg)
    # [rsp+48] = C (10th arg)
    # [rsp+56] = D (11th arg)
    
    mov 40(%rsp), %r10  # r10 = B
    mov 48(%rsp), %r11  # r11 = C
    mov 56(%rsp), %r12  # r12 = D
    
    movsd %xmm0, %xmm8  # xmm8 = alpha
    movsd %xmm1, %xmm9  # xmm9 = beta
    
    # First loop: tmp = alpha * (A * B)
    xor %rax, %rax      # i = 0
    
.L_i1:
    cmp %rax, %rdi
    jge .L_i1_end
    
    xor %rbx, %rbx      # j = 0
    
.L_j1:
    cmp %rbx, %rsi
    jge .L_j1_end
    
    pxor %xmm0, %xmm0   # sum = 0.0
    
    xor %r13, %r13      # k = 0
    
.L_k1:
    cmp %r13, %rdx
    jge .L_k1_end
    
    # Load A[i*nk + k]
    mov %rax, %r14
    imul %rdx, %r14
    add %r13, %r14
    shl $3, %r14
    movsd (%r9, %r14), %xmm1
    
    # Load B[k*nj + j]
    mov %r13, %r14
    imul %rsi, %r14
    add %rbx, %r14
    shl $3, %r14
    movsd (%r10, %r14), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r13
    jmp .L_k1
    
.L_k1_end:
    # Scale by alpha and store in tmp[i*nj + j]
    mulsd %xmm8, %xmm0
    
    mov %rax, %r14
    imul %rsi, %r14
    add %rbx, %r14
    shl $3, %r14
    movsd %xmm0, (%r8, %r14)
    
    inc %rbx
    jmp .L_j1
    
.L_j1_end:
    inc %rax
    jmp .L_i1
    
.L_i1_end:
    
    # Second loop: D = beta * D + tmp * C
    xor %rax, %rax      # i = 0
    
.L_i2:
    cmp %rax, %rdi
    jge .L_i2_end
    
    xor %r13, %r13      # l = 0
    
.L_l2:
    cmp %r13, %rcx
    jge .L_l2_end
    
    # Load D[i*nl + l] and scale by beta
    mov %rax, %r14
    imul %rcx, %r14
    add %r13, %r14
    shl $3, %r14
    movsd (%r12, %r14), %xmm0
    mulsd %xmm9, %xmm0
    
    pxor %xmm1, %xmm1   # sum = 0.0
    
    xor %rbx, %rbx      # j = 0
    
.L_j2:
    cmp %rbx, %rsi
    jge .L_j2_end
    
    # Load tmp[i*nj + j]
    mov %rax, %r14
    imul %rsi, %r14
    add %rbx, %r14
    shl $3, %r14
    movsd (%r8, %r14), %xmm2
    
    # Load C[j*nl + l]
    mov %rbx, %r14
    imul %rcx, %r14
    add %r13, %r14
    shl $3, %r14
    movsd (%r11, %r14), %xmm3
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %rbx
    jmp .L_j2
    
.L_j2_end:
    # D[i*nl + l] = beta * D[i*nl + l] + sum
    addsd %xmm1, %xmm0
    
    mov %rax, %r14
    imul %rcx, %r14
    add %r13, %r14
    shl $3, %r14
    movsd %xmm0, (%r12, %r14)
    
    inc %r13
    jmp .L_l2
    
.L_l2_end:
    inc %rax
    jmp .L_i2
    
.L_i2_end:
    
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
