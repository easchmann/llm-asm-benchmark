.globl mm2
mm2:
    # Arguments (System V x86-64):
    # rdi: ni, rsi: nj, rdx: nk, rcx: nl
    # xmm0: alpha, xmm1: beta
    # r8: tmp, r9: A
    # [rsp+8]: B, [rsp+16]: C, [rsp+24]: D
    
    push %rbp
    mov %rsp, %rbp
    sub $16, %rsp
    
    # Save callee-saved registers
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save alpha and beta on stack
    movsd %xmm0, -8(%rbp)   # alpha at rbp-8
    movsd %xmm1, -16(%rbp)  # beta at rbp-16
    
    # Load B, C, D from stack
    mov 16(%rbp), %r10      # B pointer
    mov 24(%rbp), %r11      # C pointer
    mov 32(%rbp), %r12      # D pointer
    
    # ========== Part 1: tmp = alpha * A @ B ==========
    xor %r13, %r13          # i = 0
.Li1:
    cmp %rdi, %r13
    jge .Lend_i1
    
    xor %r14, %r14          # j = 0
.Lj1:
    cmp %rsi, %r14
    jge .Lend_j1
    
    # Compute tmp[i*nj + j] = alpha * sum_k(A[i*nk + k] * B[k*nj + j])
    xorpd %xmm2, %xmm2      # sum = 0
    xor %r15, %r15          # k = 0
.Lk1:
    cmp %rdx, %r15
    jge .Lend_k1
    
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
    jmp .Lk1
    
.Lend_k1:
    # Multiply sum by alpha
    movsd -8(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    # Store tmp[i*nj + j]
    mov %r13, %rax
    imul %rsi, %rax
    add %r14, %rax
    movsd %xmm2, (%r8, %rax, 8)
    
    inc %r14
    jmp .Lj1
    
.Lend_j1:
    inc %r13
    jmp .Li1
    
.Lend_i1:
    
    # ========== Part 2: D = beta * D + tmp @ C ==========
    xor %r13, %r13          # i = 0
.Li2:
    cmp %rdi, %r13
    jge .Lend_i2
    
    xor %r14, %r14          # j = 0
.Lj2:
    cmp %rcx, %r14
    jge .Lend_j2
    
    # Compute D[i*nl + j] = beta * D[i*nl + j] + sum_k(tmp[i*nj + k] * C[k*nl + j])
    xorpd %xmm2, %xmm2      # sum = 0
    xor %r15, %r15          # k = 0
.Lk2:
    cmp %rsi, %r15
    jge .Lend_k2
    
    # Load tmp[i*nj + k]
    mov %r13, %rax
    imul %rsi, %rax
    add %r15, %rax
    movsd (%r8, %rax, 8), %xmm3
    
    # Load C[k*nl + j]
    mov %r15, %rax
    imul %rcx, %rax
    add %r14, %rax
    movsd (%r11, %rax, 8), %xmm4
    
    # Accumulate: sum += tmp[i][k] * C[k][j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r15
    jmp .Lk2
    
.Lend_k2:
    # Compute D[i*nl + j] = beta * D[i*nl + j] + sum
    mov %r13, %rax
    imul %rcx, %rax
    add %r14, %rax
    
    movsd (%r12, %rax, 8), %xmm3
    movsd -16(%rbp), %xmm4
    mulsd %xmm4, %xmm3      # beta * D[i][j]
    addsd %xmm2, %xmm3      # + sum
    
    movsd %xmm3, (%r12, %rax, 8)
    
    inc %r14
    jmp .Lj2
    
.Lend_j2:
    inc %r13
    jmp .Li2
    
.Lend_i2:
    
    # Restore registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    
    add $16, %rsp
    pop %rbp
    ret
