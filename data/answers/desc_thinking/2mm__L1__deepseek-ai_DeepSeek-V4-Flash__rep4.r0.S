.globl mm2
.text

mm2:
    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    subq $8, %rsp
    
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # Stack args: 8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D
    
    movq %rdi, %r12    # ni
    movq %rsi, %r13    # nj
    movq %rdx, %r14    # nk
    movq %rcx, %r15    # nl
    
    movq 8(%rsp), %rbx # B
    movq 16(%rsp), %rbp # C
    movq 24(%rsp), %r10 # D
    
    # Broadcast alpha and beta to ymm registers
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1
    
    # First phase: compute tmp = alpha * A * B
    xor %r11, %r11     # i = 0
.L1_outer:
    cmp %r12, %r11
    jge .L1_done
    
    xor %r8d, %r8d     # j = 0 (use r8d as temporary)
    mov %r11, %rax
    imul %r13, %rax    # i * nj
    
.L1_inner:
    cmp %r13, %r8
    jge .L1_next_i
    
    # Compute tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    vxorpd %ymm2, %ymm2, %ymm2  # accumulator
    xor %r9d, %r9d     # k = 0
    
.L1_k_loop:
    cmp %r14, %r9
    jge .L1_sum_done
    
    # Load A[i][k] (scalar)
    mov %r11, %rcx
    imul %r14, %rcx
    add %r9, %rcx
    movsd (%r9, %rcx, 8), %xmm3  # A[i][k]
    
    # Load B[k][j] (scalar)
    mov %r9, %rcx
    imul %r13, %rcx
    add %r8, %rcx
    movsd (%rbx, %rcx, 8), %xmm4  # B[k][j]
    
    vmulsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    
    inc %r9
    jmp .L1_k_loop
    
.L1_sum_done:
    # Multiply by alpha and store to tmp[i][j]
    vcvtsd2ss %xmm2, %xmm2, %xmm2  # convert to scalar (not needed, but keep precision)
    vmulsd %xmm0, %xmm2, %xmm2
    mov %r11, %rcx
    imul %r13, %rcx
    add %r8, %rcx
    movsd %xmm2, (%r8, %rcx, 8)
    
    inc %r8
    jmp .L1_inner
    
.L1_next_i:
    inc %r11
    jmp .L1_outer
    
.L1_done:
    
    # Second phase: D = beta * D + tmp * C
    xor %r11, %r11     # i = 0
.L2_outer:
    cmp %r12, %r11
    jge .L2_done
    
    xor %r8d, %r8d     # j = 0
    
.L2_inner:
    cmp %r15, %r8
    jge .L2_next_i
    
    # Compute sum_k tmp[i][k] * C[k][j]
    vxorpd %ymm2, %ymm2, %ymm2  # accumulator
    xor %r9d, %r9d     # k = 0
    
.L2_k_loop:
    cmp %r13, %r9
    jge .L2_sum_done
    
    # Load tmp[i][k]
    mov %r11, %rcx
    imul %r13, %rcx
    add %r9, %rcx
    movsd (%r8, %rcx, 8), %xmm3  # tmp[i][k]
    
    # Load C[k][j]
    mov %r9, %rcx
    imul %r15, %rcx
    add %r8, %rcx
    movsd (%rbp, %rcx, 8), %xmm4  # C[k][j]
    
    vmulsd %xmm3, %xmm4, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    
    inc %r9
    jmp .L2_k_loop
    
.L2_sum_done:
    # D[i][j] = beta * D[i][j] + sum
    mov %r11, %rcx
    imul %r15, %rcx
    add %r8, %rcx
    movsd (%r10, %rcx, 8), %xmm3  # D[i][j]
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    movsd %xmm2, (%r10, %rcx, 8)
    
    inc %r8
    jmp .L2_inner
    
.L2_next_i:
    inc %r11
    jmp .L2_outer
    
.L2_done:
    
    addq $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
