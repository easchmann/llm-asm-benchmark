.globl cg
cg:
    # Arguments:
    # rdi = nx, rsi = ny, rdx = nz, rcx = iters
    # r8 = b, r9 = x, [rsp+8] = work
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 32
    
    # Save parameters
    mov r12, rdi        # r12 = nx
    mov r13, rsi        # r13 = ny
    mov r14, rdx        # r14 = nz
    mov r15, rcx        # r15 = iters
    
    # Calculate n = nx * ny * nz
    mov rax, r12
    imul rax, r13
    imul rax, r14
    
    test rax, rax
    jz .L_return_zero
    
    mov r11, rax        # r11 = n
    mov rbx, [rbp + 32] # rbx = work pointer
    
    # Work arrays: r (0*n), p (1*n), Ap (2*n)
    lea r10, [rbx + r11*8]      # r10 = p array
    lea r8, [rbx + r11*16]      # r8 = Ap array
    
    # Local variables on stack
    # [rsp] = rtr (dot product r·r)
    # [rsp+8] = alpha
    # [rsp+16] = beta
    
    test r15, r15
    jz .L_zero_iters
    
    # Compute r_0 = b - A*x_0 and p_0 = r_0
    xor rcx, rcx        # rcx = loop index
    
.L_init_r_loop:
    cmp rcx, r11
    jge .L_init_r_done
    
    # Compute (A*x)[index] for linear index rcx
    # Get i, j, k from rcx: rcx = (i*ny + j)*nz + k
    mov rax, rcx
    xor edx, edx
    mov esi, r14d
    div esi             # rax = (i*ny+j), edx = k
    
    mov r9d, edx        # r9d = k
    mov rcx, rax
    xor edx, edx
    mov eax, r13d
    div eax             # eax = i, edx = j
    
    mov r7d, edx        # r7d = j
    
    # Compute (A*x) using stencil
    mov rsi, rcx        # rsi = (i*ny+j)
    mov rax, rsi
    imul rax, r14
    add rax, r9         # rax = current index
    
    movsd xmm0, [r9 + rax*8]    # xmm0 = x[index]
    mulsd xmm0, [rip + .L_6]    # xmm0 = 6*x
    
    # Subtract x[i-1,j,k]
    cmp esi, 0
    je .L_skip_i_minus
    mov rcx, rsi
    sub rcx, r13
    imul rcx, r14
    add rcx, r9
    movsd xmm1, [r9 + rcx*8]
    subsd xmm0, xmm1
.L_skip_i_minus:
    
    # Subtract x[i+1,j,k]
    mov rcx, rsi
    add rcx, r13
    imul rcx, r14
    add rcx, r9
    cmp rcx, r11
    jge .L_skip_i_plus
    movsd xmm1, [r9 + rcx*8]
    subsd xmm0, xmm1
.L_skip_i_plus:
    
    # Subtract x[i,j-1,k]
    cmp r7d, 0
    je .L_skip_j_minus
    mov rcx, rsi
    imul rcx, r14
    add rcx, r14
    add rcx, r9
    sub rcx, r14
    movsd xmm1, [r9 + rcx*8]
    subsd xmm0, xmm1
.L_skip_j_minus:
    
    # Subtract x[i,j+1,k]
    mov rcx, rsi
    imul rcx, r14
    add rcx, r14
    add rcx, r9
    cmp rcx, r11
    jge .L_skip_j_plus
    movsd xmm1, [r9 + rcx*8]
    subsd xmm0, xmm1
.L_skip_j_plus:
    
    # Subtract x[i,j,k-1]
    cmp r9d, 0
    je .L_skip_k_minus
    mov rcx, rsi
    imul rcx, r14
    add rcx, r9
    dec rcx
    movsd xmm1, [r9 + rcx*8]
    subsd xmm0, xmm1
.L_skip_k_minus:
    
    # Subtract x[i,j,k+1]
    mov rcx, rsi
    imul rcx, r14
    add rcx, r9
    inc rcx
    cmp rcx, r11
    jge .L_skip_k_plus
    movsd xmm1, [r9 + rcx*8]
    subsd xmm0, xmm1
.L_skip_k_plus:
    
    # r[index] = b[index] - (A*x)[index]
    mov rcx, rsi
    imul rcx, r14
    add rcx, r9
    
    movsd xmm1, [r8 + rcx*8]    # xmm1 = b[index]
    subsd xmm1, xmm0
    movsd [rbx + rcx*8], xmm1   # r[index] = b - A*x
    
    # p[index] = r[index]
    movsd [r10 + rcx*8], xmm1
    
    mov rcx, rsi
    inc rcx
    jmp .L_init_r_loop
    
.L_init_r_done:
    
    # Main CG loop
    xor rcx, rcx        # rcx = iteration counter
    
.L_cg_loop:
    cmp rcx, r15
    jge .L_cg_done
    
    # Apply A to p: compute Ap = A*p
    xor rsi, rsi        # rsi = index for Ap calculation
    
.L_apply_a:
    cmp rsi, r11
    jge .L_apply_a_done
    
    mov rax, rsi
    xor edx, edx
    mov edi, r14d
    div edi
    mov r9d, edx        # r9d = k
    
    mov rcx, rax
    xor edx, edx
    mov eax, r13d
    div eax
    mov r7d, edx        # r7d = j
    
    movsd xmm0, [r10 + rsi*8]
    mulsd xmm0, [rip + .L_6]
    
    # Subtract neighbors of p
    cmp eax, 0
    je .L_ap_skip_i_minus
    mov rdx, rcx
    sub rdx, r13
    imul rdx, r14
    add rdx, r9
    movsd xmm1, [r10 + rdx*8]
    subsd xmm0, xmm1
.L_ap_skip_i_minus:
    
    mov rdx, rcx
    add rdx, r13
    imul rdx, r14
    add rdx, r9
    cmp rdx, r11
    jge .L_ap_skip_i_plus
    movsd xmm1, [r10 + rdx*8]
    subsd xmm0, xmm1
.L_ap_skip_i_plus:
    
    cmp r7d, 0
    je .L_ap_skip_j_minus
    mov rdx, rcx
    imul rdx, r14
    add rdx, r14
    add rdx, r9
    sub rdx, r14
    movsd xmm1, [r10 + rdx*8]
    subsd xmm0, xmm1
.L_ap_skip_j_minus:
    
    mov rdx, rcx
    imul rdx, r14
    add rdx, r14
    add rdx, r9
    cmp rdx, r11
    jge .L_ap_skip_j_plus
    movsd xmm1, [r10 + rdx*8]
    subsd xmm0, xmm1
.L_ap_skip_j_plus:
    
    cmp r9d, 0
    je .L_ap_skip_k_minus
    mov rdx, rcx
    imul rdx, r14
    add rdx, r9
    dec rdx
    movsd xmm1, [r10 + rdx*8]
    subsd xmm0, xmm1
.L_ap_skip_k_minus:
    
    mov rdx, rcx
    imul rdx, r14
    add rdx, r9
    inc rdx
    cmp rdx, r11
    jge .L_ap_skip_k_plus
    movsd xmm1, [r10 + rdx*8]
    subsd xmm0, xmm1
.L_ap_skip_k_plus:
    
    movsd [r8 + rsi*8], xmm0
    
    inc rsi
    jmp .L_apply_a
    
.L_apply_a_done:
    
    # Compute rtr = r^T*r
    xor rsi, rsi
    xorpd xmm0, xmm0
.L_rtr_loop:
    cmp rsi, r11
    jge .L_rtr_done
    movsd xmm1, [rbx + rsi*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    inc rsi
    jmp .L_rtr_loop
.L_rtr_done:
    movsd [rsp], xmm0
    
    # Compute pAp = p^T*A*p
    xor rsi, rsi
    xorpd xmm0, xmm0
.L_pap_loop:
    cmp rsi, r11
    jge .L_pap_done
    movsd xmm1, [r10 + rsi*8]
    movsd xmm2, [r8 + rsi*8]
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    inc rsi
    jmp .L_pap_loop
.L_pap_done:
    
    # alpha = rtr / pAp
    movsd xmm1, [rsp]
    divsd xmm1, xmm0
    movsd [rsp + 8], xmm1
    
    # Update x += alpha*p
    xor rsi, rsi
.L_update_x:
    cmp rsi, r11
    jge .L_update_x_done
    movsd xmm0, [r9 + rsi*8]
    movsd xmm1, [r10 + rsi*8]
    mulsd xmm1, xmm1
    movsd xmm1, [rsp + 8]
    mulsd xmm1, [r10 + rsi*8]
    addsd xmm0, xmm1
    movsd [r9 + rsi*8], xmm0
    inc rsi
    jmp .L_update_x
.L_update_x_done:
    
    # Update r -= alpha*A*p
    xor rsi, rsi
.L_update_r:
    cmp rsi, r11
    jge .L_update_r_done
    movsd xmm0, [rbx + rsi*8]
    movsd xmm1, [rsp + 8]
    mulsd xmm1, [r8 + rsi*8]
    subsd xmm0, xmm1
    movsd [rbx + rsi*8], xmm0
    inc rsi
    jmp .L_update_r
.L_update_r_done:
    
    # Compute rtr_new = r^T*r
    xor rsi, rsi
    xorpd xmm0, xmm0
.L_rtr_new_loop:
    cmp rsi, r11
    jge .L_rtr_new_done
    movsd xmm1, [rbx + rsi*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    inc rsi
    jmp .L_rtr_new_loop
.L_rtr_new_done:
    
    # beta = rtr_new / rtr
    movsd xmm1, [rsp]
    divsd xmm0, xmm1
    movsd [rsp + 16], xmm0
    
    # Update p = r + beta*p
    xor rsi, rsi
.L_update_p:
    cmp rsi, r11
    jge .L_update_p_done
    movsd xmm0, [rbx + rsi*8]
    movsd xmm1, [rsp + 16]
    mulsd xmm1, [r10 + rsi*8]
    addsd xmm0, xmm1
    movsd [r10 + rsi*8], xmm0
    inc rsi
    jmp .L_update_p
.L_update_p_done:
    
    inc rcx
    jmp .L_cg_loop
    
.L_cg_done:
    
    # Compute and return r^T*r
    xor rsi, rsi
    xorpd xmm0, xmm0
.L_final_rtr:
    cmp rsi, r11
    jge .L_final_rtr_done
    movsd xmm1, [rbx + rsi*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    inc rsi
    jmp .L_final_rtr
.L_final_rtr_done:
    
    jmp .L_exit
    
.L_zero_iters:
    # Compute r_0 = b - A*x and return r_0^T*r_0
    xorpd xmm0, xmm0
    xor rsi, rsi
.L_zero_iter_loop:
    cmp rsi, r11
    jge .L_zero_iter_done
    movsd xmm1, [r8 + rsi*8]
    mulsd xmm1, xmm1
    addsd xmm0, xmm1
    inc rsi
    jmp .L_zero_iter_loop
.L_zero_iter_done:
    
.L_return_zero:
    xorpd xmm0, xmm0
    
.L_exit:
    add rsp, 32
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .rodata
.L_6:
    .double 6.0
