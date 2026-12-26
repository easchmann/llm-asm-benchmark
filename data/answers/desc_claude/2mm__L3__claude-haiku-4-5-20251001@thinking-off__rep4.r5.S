.globl mm2
.type mm2, @function

mm2:
    # Arguments (System V AMD64 ABI):
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # r8 = alpha, r9 = beta
    # Stack: tmp, A, B, C, D (at 8, 16, 24, 32, 40 from rsp after call)
    
    push %rbp
    mov %rsp, %rbp
    sub $48, %rsp
    
    # Save callee-saved registers
    mov %rbx, -8(%rbp)
    mov %r12, -16(%rbp)
    mov %r13, -24(%rbp)
    mov %r14, -32(%rbp)
    
    # Save alpha and beta
    movsd %r8, -40(%rbp)    # alpha (passed in r8 as double)
    movsd %r9, -48(%rbp)    # beta (passed in r9 as double)
    
    # Load parameters from stack
    mov 16(%rbp), %r12      # r12 = tmp (first stack arg)
    mov 24(%rbp), %r13      # r13 = A (second stack arg)
    mov 32(%rbp), %r14      # r14 = B (third stack arg)
    mov 40(%rbp), %rbx      # rbx = C (fourth stack arg)
    mov 48(%rbp), %r8       # r8 = D (fifth stack arg)
    
    # First phase: tmp = alpha * (A * B)
    xor %r9, %r9            # i = 0
    
.L_outer_i:
    cmp %rdi, %r9
    jge .L_outer_i_done
    
    xor %r10, %r10          # j = 0
    
.L_outer_j:
    cmp %rsi, %r10
    jge .L_outer_j_done
    
    xorpd %xmm2, %xmm2      # accumulator = 0
    xor %r11, %r11          # k = 0
    
.L_inner_k:
    cmp %rdx, %r11
    jge .L_inner_k_done
    
    # A[i][k] = i*nk + k
    mov %r9, %rax
    imul %rdx, %rax
    add %r11, %rax
    movsd (%r13, %rax, 8), %xmm3
    
    # B[k][j] = k*nj + j
    mov %r11, %rax
    imul %rsi, %rax
    add %r10, %rax
    movsd (%r14, %rax, 8), %xmm4
    
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    
    inc %r11
    jmp .L_inner_k
    
.L_inner_k_done:
    # Scale by alpha and store in tmp[i][j]
    movsd -40(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    mov %r9, %rax
    imul %rsi, %rax
    add %r10, %rax
    movsd %xmm2, (%r12, %rax, 8)
    
    inc %r10
    jmp .L_outer_j
    
.L_outer_j_done:
    inc %r9
    jmp .L_outer_i
    
.L_outer_i_done:
    # Second phase: D = beta * D + tmp * C
    xor %r9, %r9            # i = 0
    
.L_d_outer_i:
    cmp %rdi, %r9
    jge .L_d_outer_i_done
    
    xor %r10, %r10          # l = 0
    
.L_d_outer_l:
    cmp %rcx, %r10
    jge .L_d_outer_l_done
    
    # Load D[i][l] and scale by beta
    mov %r9, %rax
    imul %rcx, %rax
    add %r10, %rax
    movsd (%r8, %rax, 8), %xmm2
    movsd -48(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    # Sum tmp[i][j] * C[j][l] for all j
    xor %r11, %r11          # j = 0
    
.L_d_inner_j:
    cmp %rsi, %r11
    jge .L_d_inner_j_done
    
    # Load tmp[i][j]
    mov %r9, %rax
    imul %rsi, %rax
    add %r11, %rax
    movsd (%r12, %rax, 8), %xmm3
    
    # Load C[j][l]
    mov %r11, %rax
    imul %rcx, %rax
    add %r10, %rax
    movsd (%rbx, %rax, 8), %xmm4
    
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    
    inc %r11
    jmp .L_d_inner_j
    
.L_d_inner_j_done:
    # Store D[i][l]
    mov %r9, %rax
    imul %rcx, %rax
    add %r10, %rax
    movsd %xmm2, (%r8, %rax, 8)
    
    inc %r10
    jmp .L_d_outer_l
    
.L_d_outer_l_done:
    inc %r9
    jmp .L_d_outer_i
    
.L_d_outer_i_done:
    # Restore callee-saved registers
    mov -8(%rbp), %rbx
    mov -16(%rbp), %r12
    mov -24(%rbp), %r13
    mov -32(%rbp), %r14
    
    leave
    ret
