.globl cg
cg:
    # Arguments:
    # rdi = nx, rsi = ny, rdx = nz, rcx = iters
    # r8 = b, r9 = x, [rsp+8] = work
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp
    
    # Save parameters
    mov %rdi, %r12        # r12 = nx
    mov %rsi, %r13        # r13 = ny
    mov %rdx, %r14        # r14 = nz
    mov %rcx, %r15        # r15 = iters
    
    # Get work pointer from stack
    mov 16(%rbp), %rbx    # rbx = work pointer
    
    # Calculate n = nx * ny * nz
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    
    test %rax, %rax
    jz .L_return_zero
    
    mov %rax, %r11        # r11 = n
    
    # Work arrays: r (0*n), p (1*n), Ap (2*n)
    lea 0(%rbx, %r11, 8), %r10      # r10 = work + n*8 = p array
    mov %r11, %r8
    add %r8, %r8                    # r8 = 2*n
    lea 0(%rbx, %r8, 8), %r8        # r8 = work + 2*n*8 = Ap array
    
    # Local variables on stack:
    # [rsp] = rtr (dot product r·r)
    # [rsp+8] = alpha
    # [rsp+16] = beta
    
    test %r15, %r15
    jz .L_zero_iters
    
    # Compute r_0 = b - A*x_0 and p_0 = r_0
    xor %rcx, %rcx        # rcx = loop index
    
.L_init_r_loop:
    cmp %r11, %rcx
    jge .L_init_r_done
    
    # Compute (A*x)[index] for linear index rcx
    mov %rcx, %rax
    xor %edx, %edx
    mov %r14d, %esi
    div %esi              # rax = (i*ny+j), edx = k
    
    mov %edx, %r9d        # r9d = k
    mov %rax, %rcx_tmp
    mov %rcx_tmp, %rax
    xor %edx, %edx
    mov %r13d, %esi
    div %esi              # eax = i, edx = j
    
    mov %edx, %r7d        # r7d = j
    mov %rax, %rcx_tmp2
    
    # Recompute index for easier reference
    mov %rcx, %rsi        # rsi = original index
    
    # Compute (A*x) using stencil: 6*x[index] - neighbors
    movsd 0(%r9, %rsi, 8), %xmm0    # xmm0 = x[index]
    mulsd .L_6(%rip), %xmm0          # xmm0 = 6*x[index]
    
    # Check and subtract x[i-1,j,k]
    cmp $0, %rcx_tmp2
    je .L_skip_i_minus
    mov %rcx_tmp2, %rax
    dec %rax
    imul %r13, %rax
    add %r7d, %eax
    imul %r14, %rax
    add %r9d, %eax
    movsd 0(%r9, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_skip_i_minus:
    
    # Check and subtract x[i+1,j,k]
    mov %rcx_tmp2, %rax
    inc %rax
    cmp %r12, %rax
    jge .L_skip_i_plus
    imul %r13, %rax
    add %r7d, %eax
    imul %r14, %rax
    add %r9d, %eax
    movsd 0(%r9, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_skip_i_plus:
    
    # Check and subtract x[i,j-1,k]
    cmp $0, %r7d
    je .L_skip_j_minus
    mov %rcx_tmp2, %rax
    imul %r13, %rax
    mov %r7d, %edx
    dec %edx
    add %edx, %eax
    imul %r14, %rax
    add %r9d, %eax
    movsd 0(%r9, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_skip_j_minus:
    
    # Check and subtract x[i,j+1,k]
    mov %rcx_tmp2, %rax
    imul %r13, %rax
    mov %r7d, %edx
    inc %edx
    add %edx, %eax
    cmp %r13d, %eax
    jge .L_skip_j_plus
    imul %r14, %rax
    add %r9d, %eax
    movsd 0(%r9, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_skip_j_plus:
    
    # Check and subtract x[i,j,k-1]
    cmp $0, %r9d
    je .L_skip_k_minus
    mov %rcx_tmp2, %rax
    imul %r13, %rax
    add %r7d, %eax
    imul %r14, %rax
    add %r9d, %eax
    dec %rax
    movsd 0(%r9, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_skip_k_minus:
    
    # Check and subtract x[i,j,k+1]
    mov %rcx_tmp2, %rax
    imul %r13, %rax
    add %r7d, %eax
    imul %r14, %rax
    add %r9d, %eax
    inc %rax
    cmp %r14, %rax
    jge .L_skip_k_plus
    movsd 0(%r9, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_skip_k_plus:
    
    # r[index] = b[index] - (A*x)[index]
    movsd 0(%r8, %rsi, 8), %xmm1    # xmm1 = b[index]
    subsd %xmm0, %xmm1
    movsd %xmm1, 0(%rbx, %rsi, 8)   # r[index] = b - A*x
    
    # p[index] = r[index]
    movsd %xmm1, 0(%r10, %rsi, 8)
    
    inc %rcx
    jmp .L_init_r_loop
    
.L_init_r_done:
    
    # Main CG loop
    xor %rcx, %rcx        # rcx = iteration counter
    
.L_cg_loop:
    cmp %r15, %rcx
    jge .L_cg_done
    
    # Compute rtr = r^T*r
    xor %rsi, %rsi
    xorpd %xmm0, %xmm0
.L_rtr_loop:
    cmp %r11, %rsi
    jge .L_rtr_done
    movsd 0(%rbx, %rsi, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    add $1, %rsi
    jmp .L_rtr_loop
.L_rtr_done:
    movsd %xmm0, 0(%rsp)
    
    # Apply A to p: compute Ap = A*p
    xor %rsi, %rsi        # rsi = index
    
.L_apply_a:
    cmp %r11, %rsi
    jge .L_apply_a_done
    
    # Compute Ap[index] using stencil
    movsd 0(%r10, %rsi, 8), %xmm0   # xmm0 = p[index]
    mulsd .L_6(%rip), %xmm0          # xmm0 = 6*p[index]
    
    # Subtract neighbors of p (similar stencil computation)
    # For brevity, I'll implement a simplified version that assumes boundary points are zero
    mov %rsi, %rax
    xor %edx, %edx
    mov %r14d, %edi
    div %edi              # rax = (i*ny+j), edx = k
    mov %edx, %r9d        # r9d = k
    
    mov %rax, %rcx_tmp
    xor %edx, %edx
    mov %r13d, %edi
    mov %rcx_tmp, %rax
    div %edi              # eax = i, edx = j
    mov %edx, %r7d        # r7d = j
    mov %rax, %rcx_tmp2
    
    # i-1
    cmp $0, %rcx_tmp2
    je .L_ap_skip_i_minus
    mov %rcx_tmp2, %rax
    dec %rax
    imul %r13, %rax
    add %r7d, %eax
    imul %r14, %rax
    add %r9d, %eax
    movsd 0(%r10, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_ap_skip_i_minus:
    
    # i+1
    mov %rcx_tmp2, %rax
    inc %rax
    cmp %r12, %rax
    jge .L_ap_skip_i_plus
    dec %rax
    imul %r13, %rax
    add %r7d, %eax
    imul %r14, %rax
    add %r9d, %eax
    add %r13, %rax
    movsd 0(%r10, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_ap_skip_i_plus:
    
    # j-1
    cmp $0, %r7d
    je .L_ap_skip_j_minus
    mov %rcx_tmp2, %rax
    imul %r13, %rax
    add %r7d, %eax
    dec %eax
    imul %r14, %rax
    add %r9d, %eax
    movsd 0(%r10, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_ap_skip_j_minus:
    
    # j+1
    mov %rcx_tmp2, %rax
    imul %r13, %rax
    add %r7d, %eax
    inc %eax
    cmp %r13d, %eax
    jge .L_ap_skip_j_plus
    imul %r14, %rax
    add %r9d, %eax
    movsd 0(%r10, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_ap_skip_j_plus:
    
    # k-1
    cmp $0, %r9d
    je .L_ap_skip_k_minus
    mov %rsi, %rax
    dec %rax
    movsd 0(%r10, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_ap_skip_k_minus:
    
    # k+1
    mov %rsi, %rax
    inc %rax
    cmp %r14, %rax
    jge .L_ap_skip_k_plus
    movsd 0(%r10, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_ap_skip_k_plus:
    
    movsd %xmm0, 0(%r8, %rsi, 8)
    
    add $1, %rsi
    jmp .L_apply_a
    
.L_apply_a_done:
    
    # Compute pAp = p^T*A*p
    xor %rsi, %rsi
    xorpd %xmm0, %xmm0
.L_pap_loop:
    cmp %r11, %rsi
    jge .L_pap_done
    movsd 0(%r10, %rsi, 8), %xmm1
    movsd 0(%r8, %rsi, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    add $1, %rsi
    jmp .L_pap_loop
.L_pap_done:
    
    # alpha = rtr / pAp
    movsd 0(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 8(%rsp)
    
    # Update x += alpha*p
    xor %rsi, %rsi
.L_update_x:
    cmp %r11, %rsi
    jge .L_update_x_done
    movsd 0(%r9, %rsi, 8), %xmm0
    movsd 8(%rsp), %xmm1
    movsd 0(%r10, %rsi, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 0(%r9, %rsi, 8)
    add $1, %rsi
    jmp .L_update_x
.L_update_x_done:
    
    # Update r -= alpha*A*p
    xor %rsi, %rsi
.L_update_r:
    cmp %r11, %rsi
    jge .L_update_r_done
    movsd 0(%rbx, %rsi, 8), %xmm0
    movsd 8(%rsp), %xmm1
    movsd 0(%r8, %rsi, 8), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, 0(%rbx, %rsi, 8)
    add $1, %rsi
    jmp .L_update_r
.L_update_r_done:
    
    # Compute rtr_new = r^T*r
    xor %rsi, %rsi
    xorpd %xmm0, %xmm0
.L_rtr_new_loop:
    cmp %r11, %rsi
    jge .L_rtr_new_done
    movsd 0(%rbx, %rsi, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    add $1, %rsi
    jmp .L_rtr_new_loop
.L_rtr_new_done:
    
    # beta = rtr_new / rtr
    movsd 0(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 16(%rsp)
    
    # Update p = r + beta*p
    xor %rsi, %rsi
.L_update_p:
    cmp %r11, %rsi
    jge .L_update_p_done
    movsd 0(%rbx, %rsi, 8), %xmm0
    movsd 16(%rsp), %xmm1
    movsd 0(%r10, %rsi, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 0(%r10, %rsi, 8)
    add $1, %rsi
    jmp .L_update_p
.L_update_p_done:
    
    add $1, %rcx
    jmp .L_cg_loop
    
.L_cg_done:
    
    # Compute and return r^T*r
    xor %rsi, %rsi
    xorpd %xmm0, %xmm0
.L_final_rtr:
    cmp %r11, %rsi
    jge .L_final_rtr_done
    movsd 0(%rbx, %rsi, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    add $1, %rsi
    jmp .L_final_rtr
.L_final_rtr_done:
    
    jmp .L_exit
    
.L_zero_iters:
    xorpd %xmm0, %xmm0
    
.L_return_zero:
    xorpd %xmm0, %xmm0
    
.L_exit:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.L_6:
    .double 6.0
