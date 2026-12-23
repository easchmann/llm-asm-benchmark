.globl cg
cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $80, %rsp
    
    # Save parameters
    mov %rdi, %r12        # r12 = nx
    mov %rsi, %r13        # r13 = ny
    mov %rdx, %r14        # r14 = nz
    mov %rcx, %r15        # r15 = iters
    
    # Save b and x pointers
    mov %r8, 24(%rsp)     # [rsp+24] = b
    mov %r9, 32(%rsp)     # [rsp+32] = x
    
    # Get work pointer
    mov 16(%rbp), %rbx    # rbx = work
    
    # Calculate n = nx * ny * nz
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    
    test %rax, %rax
    jz .L_return_zero
    
    mov %rax, %r11        # r11 = n
    
    # Work arrays: r at rbx, p at rbx+n*8, Ap at rbx+2*n*8
    lea (%rbx, %r11, 8), %r10         # r10 = p array
    mov %r11, %rax
    shl $1, %rax                      # rax = 2*n
    lea (%rbx, %rax, 8), %r8          # r8 = Ap array
    mov %r8, 40(%rsp)                 # save Ap pointer
    
    # Stack layout:
    # [rsp] = rtr, [rsp+8] = alpha, [rsp+16] = beta
    # [rsp+24] = b, [rsp+32] = x, [rsp+40] = Ap
    # [rsp+48] = i_temp, [rsp+56] = j_temp, [rsp+64] = k_temp
    
    # Initialize r = b - A*x (always, even if iters=0)
    xor %rcx, %rcx
.L_init_loop:
    cmp %r11, %rcx
    jge .L_init_done
    
    # Decode linear index: rcx -> (i,j,k)
    mov %rcx, %rax
    xor %edx, %edx
    mov %r14d, %esi
    div %esi              # eax = (i*ny+j), edx = k
    mov %edx, 64(%rsp)    # save k
    
    mov %rax, %r9
    xor %edx, %edx
    mov %r13d, %esi
    mov %r9, %rax
    div %esi              # eax = i, edx = j
    mov %rax, 48(%rsp)    # save i
    mov %rdx, 56(%rsp)    # save j
    
    # Compute A*x at this point
    mov 32(%rsp), %rsi    # rsi = x
    movsd (%rsi, %rcx, 8), %xmm0
    mulsd .L_6(%rip), %xmm0
    
    # Subtract i-1 neighbor
    mov 48(%rsp), %rax
    test %rax, %rax
    jz .L_init_skip_im
    mov %rcx, %rax
    mov %r13, %rsi
    mov %r14, %rdx
    imul %rdx, %rsi
    sub %rsi, %rax
    mov 32(%rsp), %rsi
    movsd (%rsi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_init_skip_im:
    
    # Subtract i+1 neighbor
    mov 48(%rsp), %rax
    mov %r12, %rsi
    dec %rsi
    cmp %rax, %rsi
    jle .L_init_skip_ip
    mov %rcx, %rax
    mov %r13, %rsi
    mov %r14, %rdx
    imul %rdx, %rsi
    add %rsi, %rax
    mov 32(%rsp), %rsi
    movsd (%rsi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_init_skip_ip:
    
    # Subtract j-1 neighbor
    mov 56(%rsp), %rax
    test %rax, %rax
    jz .L_init_skip_jm
    mov %rcx, %rax
    mov %r14, %rsi
    sub %rsi, %rax
    mov 32(%rsp), %rsi
    movsd (%rsi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_init_skip_jm:
    
    # Subtract j+1 neighbor
    mov 56(%rsp), %rax
    mov %r13, %rsi
    dec %rsi
    cmp %rax, %rsi
    jle .L_init_skip_jp
    mov %rcx, %rax
    mov %r14, %rsi
    add %rsi, %rax
    mov 32(%rsp), %rsi
    movsd (%rsi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_init_skip_jp:
    
    # Subtract k-1 neighbor
    mov 64(%rsp), %rax
    test %rax, %rax
    jz .L_init_skip_km
    mov %rcx, %rax
    dec %rax
    mov 32(%rsp), %rsi
    movsd (%rsi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_init_skip_km:
    
    # Subtract k+1 neighbor
    mov 64(%rsp), %rax
    mov %r14, %rsi
    dec %rsi
    cmp %rax, %rsi
    jle .L_init_skip_kp
    mov %rcx, %rax
    inc %rax
    mov 32(%rsp), %rsi
    movsd (%rsi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_init_skip_kp:
    
    # r = b - A*x
    mov 24(%rsp), %rsi    # rsi = b
    movsd (%rsi, %rcx, 8), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%rbx, %rcx, 8)   # store in r
    movsd %xmm1, (%r10, %rcx, 8)   # store in p (p=r initially)
    
    inc %rcx
    jmp .L_init_loop
.L_init_done:
    
    # Main CG loop (only if iters > 0)
    test %r15, %r15
    jz .L_skip_loop
    
    xor %rcx, %rcx
.L_cg_loop:
    cmp %r15, %rcx
    jge .L_cg_done
    
    # Compute r^T*r
    xor %rsi, %rsi
    xorpd %xmm0, %xmm0
.L_rtr_loop:
    cmp %r11, %rsi
    jge .L_rtr_done
    movsd (%rbx, %rsi, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rsi
    jmp .L_rtr_loop
.L_rtr_done:
    movsd %xmm0, (%rsp)
    
    # Compute A*p
    xor %rsi, %rsi
.L_apply_a:
    cmp %r11, %rsi
    jge .L_apply_a_done
    
    # Decode index
    mov %rsi, %rax
    xor %edx, %edx
    mov %r14d, %r9d
    div %r9d
    mov %edx, 64(%rsp)    # k
    
    mov %rax, %r9
    xor %edx, %edx
    mov %r13d, %r8d
    mov %r9, %rax
    div %r8d
    mov %rax, 48(%rsp)    # i
    mov %rdx, 56(%rsp)    # j
    
    # Compute A*p at this index
    movsd (%r10, %rsi, 8), %xmm0
    mulsd .L_6(%rip), %xmm0
    
    # Subtract neighbors (similar pattern as before)
    mov 48(%rsp), %rax
    test %rax, %rax
    jz .L_ap_skip_im
    mov %rsi, %rax
    mov %r13, %r9
    mov %r14, %rdx
    imul %rdx, %r9
    sub %r9, %rax
    movsd (%r10, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_ap_skip_im:
    
    mov 48(%rsp), %rax
    mov %r12, %r9
    dec %r9
    cmp %rax, %r9
    jle .L_ap_skip_ip
    mov %rsi, %rax
    mov %r13, %r9
    mov %r14, %rdx
    imul %rdx, %r9
    add %r9, %rax
    movsd (%r10, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_ap_skip_ip:
    
    mov 56(%rsp), %rax
    test %rax, %rax
    jz .L_ap_skip_jm
    mov %rsi, %rax
    mov %r14, %r9
    sub %r9, %rax
    movsd (%r10, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_ap_skip_jm:
    
    mov 56(%rsp), %rax
    mov %r13, %r9
    dec %r9
    cmp %rax, %r9
    jle .L_ap_skip_jp
    mov %rsi, %rax
    mov %r14, %r9
    add %r9, %rax
    movsd (%r10, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_ap_skip_jp:
    
    mov 64(%rsp), %rax
    test %rax, %rax
    jz .L_ap_skip_km
    mov %rsi, %rax
    dec %rax
    movsd (%r10, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_ap_skip_km:
    
    mov 64(%rsp), %rax
    mov %r14, %r9
    dec %r9
    cmp %rax, %r9
    jle .L_ap_skip_kp
    mov %rsi, %rax
    inc %rax
    movsd (%r10, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.L_ap_skip_kp:
    
    mov 40(%rsp), %rax
    movsd %xmm0, (%rax, %rsi, 8)
    
    inc %rsi
    jmp .L_apply_a
.L_apply_a_done:
    
    # Compute p^T*A*p
    xor %rsi, %rsi
    xorpd %xmm0, %xmm0
.L_pap_loop:
    cmp %r11, %rsi
    jge .L_pap_done
    movsd (%r10, %rsi, 8), %xmm1
    mov 40(%rsp), %rax
    movsd (%rax, %rsi, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rsi
    jmp .L_pap_loop
.L_pap_done:
    
    # alpha = r^T*r / p^T*A*p
    movsd (%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 8(%rsp)
    
    # x += alpha*p
    xor %rsi, %rsi
.L_update_x:
    cmp %r11, %rsi
    jge .L_update_x_done
    mov 32(%rsp), %rax
    movsd (%rax, %rsi, 8), %xmm0
    movsd 8(%rsp), %xmm1
    movsd (%r10, %rsi, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rax, %rsi, 8)
    inc %rsi
    jmp .L_update_x
.L_update_x_done:
    
    # r -= alpha*A*p
    xor %rsi, %rsi
.L_update_r:
    cmp %r11, %rsi
    jge .L_update_r_done
    movsd (%rbx, %rsi, 8), %xmm0
    movsd 8(%rsp), %xmm1
    mov 40(%rsp), %rax
    movsd (%rax, %rsi, 8), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rbx, %rsi, 8)
    inc %rsi
    jmp .L_update_r
.L_update_r_done:
    
    # Compute r^T*r (new)
    xor %rsi, %rsi
    xorpd %xmm0, %xmm0
.L_rtr_new_loop:
    cmp %r11, %rsi
    jge .L_rtr_new_done
    movsd (%rbx, %rsi, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rsi
    jmp .L_rtr_new_loop
.L_rtr_new_done:
    
    # beta = r_new^T*r_new / r_old^T*r_old
    movsd (%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 16(%rsp)
    
    # p = r + beta*p
    xor %rsi, %rsi
.L_update_p:
    cmp %r11, %rsi
    jge .L_update_p_done
    movsd (%rbx, %rsi, 8), %xmm0
    movsd 16(%rsp), %xmm1
    movsd (%r10, %rsi, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r10, %rsi, 8)
    inc %rsi
    jmp .L_update_p
.L_update_p_done:
    
    inc %rcx
    jmp .L_cg_loop
.L_cg_done:

.L_skip_loop:
    # Return r^T*r
    xor %rsi, %rsi
    xorpd %xmm0, %xmm0
.L_final_rtr:
    cmp %r11, %rsi
    jge .L_final_rtr_done
    movsd (%rbx, %rsi, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rsi
    jmp .L_final_rtr
.L_final_rtr_done:
    jmp .L_exit
    
.L_return_zero:
    xorpd %xmm0, %xmm0
    
.L_exit:
    add $80, %rsp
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
