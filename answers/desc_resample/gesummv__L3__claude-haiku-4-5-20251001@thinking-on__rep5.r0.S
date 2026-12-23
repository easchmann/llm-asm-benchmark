.globl gesummv

gesummv:
    # Calling convention (System V x86-64):
    # rdi = n (long)
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rdx = A (const double *)
    # rcx = B (const double *)
    # r8 = tmp (double *)
    # r9 = x (const double *)
    # [rsp+8] = y (double *) - stack parameter after return address
    
    mov 8(%rsp), %r10       # r10 = y (get it before modifying rsp)
    push %r12               # Save r12 (callee-saved)
    
    # Phase 1: Compute tmp = A * x
    # tmp[i] = sum of A[i*n + j] * x[j] for j in [0, n)
    xor %r11, %r11          # i = 0
    
.L_tmp_i_loop:
    cmp %rdi, %r11          # if (i >= n)
    jge .L_tmp_i_done
    
    pxor %xmm2, %xmm2       # accumulator = 0.0
    xor %rax, %rax          # j = 0
    
.L_tmp_j_loop:
    cmp %rdi, %rax          # if (j >= n)
    jge .L_tmp_j_done
    
    # Compute linear index: i*n + j
    mov %r11, %r12
    imul %rdi, %r12         # r12 = i * n
    add %rax, %r12          # r12 = i * n + j
    
    # accumulator += A[i*n + j] * x[j]
    movsd (%rdx, %r12, 8), %xmm3   # xmm3 = A[i*n + j]
    movsd (%r9, %rax, 8), %xmm4    # xmm4 = x[j]
    mulsd %xmm4, %xmm3             # xmm3 *= xmm4
    addsd %xmm3, %xmm2             # accumulator += xmm3
    
    inc %rax
    jmp .L_tmp_j_loop
    
.L_tmp_j_done:
    # tmp[i] = accumulator
    movsd %xmm2, (%r8, %r11, 8)
    
    inc %r11
    jmp .L_tmp_i_loop
    
.L_tmp_i_done:
    
    # Phase 2: Compute y = alpha * tmp + beta * (B * x)
    # y[i] = alpha * tmp[i] + beta * sum of B[i*n + j] * x[j]
    xor %r11, %r11          # i = 0
    
.L_y_i_loop:
    cmp %rdi, %r11          # if (i >= n)
    jge .L_y_i_done
    
    # y_part = alpha * tmp[i]
    movsd (%r8, %r11, 8), %xmm2    # xmm2 = tmp[i]
    mulsd %xmm0, %xmm2             # xmm2 *= alpha
    
    # Compute beta * (B[i, :] dot x)
    pxor %xmm3, %xmm3       # accumulator = 0.0
    xor %rax, %rax          # j = 0
    
.L_y_j_loop:
    cmp %rdi, %rax          # if (j >= n)
    jge .L_y_j_done
    
    # Compute linear index: i*n + j
    mov %r11, %r12
    imul %rdi, %r12         # r12 = i * n
    add %rax, %r12          # r12 = i * n + j
    
    # accumulator += B[i*n + j] * x[j]
    movsd (%rcx, %r12, 8), %xmm4   # xmm4 = B[i*n + j]
    movsd (%r9, %rax, 8), %xmm5    # xmm5 = x[j]
    mulsd %xmm5, %xmm4             # xmm4 *= xmm5
    addsd %xmm4, %xmm3             # accumulator += xmm4
    
    inc %rax
    jmp .L_y_j_loop
    
.L_y_j_done:
    # y[i] = alpha * tmp[i] + beta * accumulator
    mulsd %xmm1, %xmm3             # xmm3 *= beta
    addsd %xmm3, %xmm2             # xmm2 += xmm3
    movsd %xmm2, (%r10, %r11, 8)   # y[i] = xmm2
    
    inc %r11
    jmp .L_y_i_loop
    
.L_y_i_done:
    pop %r12                # Restore r12
    ret
