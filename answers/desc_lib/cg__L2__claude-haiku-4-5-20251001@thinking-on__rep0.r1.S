.globl cg
cg:
    push %rbp
    mov %rsp, %rbp
    sub $256, %rsp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x
    mov %rdi, %r12          # r12 = nx
    mov %rsi, %r13          # r13 = ny
    mov %rdx, %r14          # r14 = nz
    mov %rcx, %r15          # r15 = iters
    mov %r8, %rbx           # rbx = b
    # r9 = x
    
    # Compute N = nx*ny*nz
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, %r11          # r11 = N
    
    # Get work pointer (48 = 8 (return) + 8 (rbp) + 5*8 (saved regs))
    mov 48(%rbp), %r10      # r10 = work
    
    # Stack layout:
    # -8(%rbp): ptr_r = work
    # -16(%rbp): ptr_p = work + N*8
    # -24(%rbp): ptr_Ap = work + 2*N*8
    # -32(%rbp): rr (scalar double)
    
    mov %r10, -8(%rbp)
    lea (%r10,%r11,8), %rax
    mov %rax, -16(%rbp)
    lea (%rax,%r11,8), %rax
    mov %rax, -24(%rbp)
    
    test %r11, %r11
    jz .Lcg_zero_result
    
    # Initialize r = b - A*x
    xor %rcx, %rcx
    
.Lcg_init_r_loop:
    cmp %r11, %rcx
    jge .Lcg_init_r_done
    
    # Convert linear index rcx to (i,j,k)
    mov %rcx, %rax
    xor %rdx, %rdx
    mov %r14, %rsi
    div %rsi                # rax = idx / nz, rdx = k
    mov %rdx, %r8           # r8 = k
    
    mov %rax, %rsi
    xor %rdx, %rdx
    mov %r13, %r10
    mov %rsi, %rax
    div %r10                # rax = i, rdx = j
    mov %rax, %rdi          # rdi = i
    mov %rdx, %rsi          # rsi = j
    
    # Compute A*x[idx] = 6*x - neighbors
    movsd (%r9,%rcx,8), %xmm0
    movsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1      # xmm1 = 6*x[idx]
    
    # Subtract x[i-1,j,k]
    test %rdi, %rdi
    jz .Lcg_skip_im
    mov %rdi, %rax
    dec %rax
    imul %r13, %rax
    add %rsi, %rax
    imul %r14, %rax
    add %r8, %rax
    subsd (%r9,%rax,8), %xmm1
.Lcg_skip_im:
    
    # Subtract x[i+1,j,k]
    mov %rdi, %rax
    inc %rax
    cmp %r12, %rax
    jge .Lcg_skip_ip
    mov %rdi, %rax
    inc %rax
    imul %r13, %rax
    add %rsi, %rax
    imul %r14, %rax
    add %r8, %rax
    subsd (%r9,%rax,8), %xmm1
.Lcg_skip_ip:
    
    # Subtract x[i,j-1,k]
    test %rsi, %rsi
    jz .Lcg_skip_jm
    mov %rdi, %rax
    imul %r13, %rax
    mov %rsi, %rdx
    dec %rdx
    add %rdx, %rax
    imul %r14, %rax
    add %r8, %rax
    subsd (%r9,%rax,8), %xmm1
.Lcg_skip_jm:
    
    # Subtract x[i,j+1,k]
    mov %rsi, %rax
    inc %rax
    cmp %r13, %rax
    jge .Lcg_skip_jp
    mov %rdi, %rax
    imul %r13, %rax
    mov %rsi, %rdx
    inc %rdx
    add %rdx, %rax
    imul %r14, %rax
    add %r8, %rax
    subsd (%r9,%rax,8), %xmm1
.Lcg_skip_jp:
    
    # Subtract x[i,j,k-1]
    test %r8, %r8
    jz .Lcg_skip_km
    mov %rcx, %rax
    dec %rax
    subsd (%r9,%rax,8), %xmm1
.Lcg_skip_km:
    
    # Subtract x[i,j,k+1]
    mov %r8, %rax
    inc %rax
    cmp %r14, %rax
    jge .Lcg_skip_kp
    mov %rcx, %rax
    inc %rax
    subsd (%r9,%rax,8), %xmm1
.Lcg_skip_kp:
    
    # r[idx] = b[idx] - A*x[idx]
    movsd (%rbx,%rcx,8), %xmm0
    subsd %xmm1, %xmm0
    mov -8(%rbp), %rax
    movsd %xmm0, (%rax,%rcx,8)
    
    inc %rcx
    jmp .Lcg_init_r_loop
    
.Lcg_init_r_done:
    
    # p = r
    mov -8(%rbp), %rax
    mov -16(%rbp), %rdx
    xor %rcx, %rcx
    
.Lcg_init_p_loop:
    cmp %r11, %rcx
    jge .Lcg_init_p_done
    movsd (%rax,%rcx,8), %xmm0
    movsd %xmm0, (%rdx,%rcx,8)
    inc %rcx
    jmp .Lcg_init_p_loop
    
.Lcg_init_p_done:
    
    # Compute rr = r^T * r
    mov -8(%rbp), %rax
    xor %rcx, %rcx
    pxor %xmm0, %xmm0
    
.Lcg_init_rr_loop:
    cmp %r11, %rcx
    jge .Lcg_init_rr_done
    movsd (%rax,%rcx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .Lcg_init_rr_loop
    
.Lcg_init_rr_done:
    movsd %xmm0, -32(%rbp)  # save rr
    
    test %r15, %r15
    jz .Lcg_return_final_rr
    
    xor %r10, %r10          # iteration counter
    
.Lcg_main_loop:
    cmp %r15, %r10
    jge .Lcg_return_final_rr
    
    # Compute Ap
    mov -16(%rbp), %r8      # r8 = ptr_p
    mov -24(%rbp), %r5      # r5 = ptr_Ap
    xor %rcx, %rcx
    
.Lcg_apply_A_loop:
    cmp %r11, %rcx
    jge .Lcg_apply_A_done
    
    # Convert index to (i,j,k)
    mov %rcx, %rax
    xor %rdx, %rdx
    mov %r14, %rsi
    div %rsi
    mov %rdx, %r4           # r4 = k
    
    mov %rax, %rsi
    xor %rdx, %rdx
    mov %r13, %rdi
    mov %rsi, %rax
    div %rdi
    mov %rax, %r3           # r3 = i
    mov %rdx, %rdi          # rdi = j
    
    # Compute 6*p - neighbors
    movsd (%r8,%rcx,8), %xmm0
    movsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    
    test %r3, %r3
    jz .Lcg_A_skip_im
    mov %r3, %rax
    dec %rax
    imul %r13, %rax
    add %rdi, %rax
    imul %r14, %rax
    add %r4, %rax
    subsd (%r8,%rax,8), %xmm1
.Lcg_A_skip_im:
    
    mov %r3, %rax
    inc %rax
    cmp %r12, %rax
    jge .Lcg_A_skip_ip
    mov %r3, %rax
    inc %rax
    imul %r13, %rax
    add %rdi, %rax
    imul %r14, %rax
    add %r4, %rax
    subsd (%r8,%rax,8), %xmm1
.Lcg_A_skip_ip:
    
    test %rdi, %rdi
    jz .Lcg_A_skip_jm
    mov %r3, %rax
    imul %r13, %rax
    mov %rdi, %rdx
    dec %rdx
    add %rdx, %rax
    imul %r14, %rax
    add %r4, %rax
    subsd (%r8,%rax,8), %xmm1
.Lcg_A_skip_jm:
    
    mov %rdi, %rax
    inc %rax
    cmp %r13, %rax
    jge .Lcg_A_skip_jp
    mov %r3, %rax
    imul %r13, %rax
    mov %rdi, %rdx
    inc %rdx
    add %rdx, %rax
    imul %r14, %rax
    add %r4, %rax
    subsd (%r8,%rax,8), %xmm1
.Lcg_A_skip_jp:
    
    test %r4, %r4
    jz .Lcg_A_skip_km
    mov %rcx, %rax
    dec %rax
    subsd (%r8,%rax,8), %xmm1
.Lcg_A_skip_km:
    
    mov %r4, %rax
    inc %rax
    cmp %r14, %rax
    jge .Lcg_A_skip_kp
    mov %rcx, %rax
    inc %rax
    subsd (%r8,%rax,8), %xmm1
.Lcg_A_skip_kp:
    
    movsd %xmm1, (%r5,%rcx,8)
    
    inc %rcx
    jmp .Lcg_apply_A_loop
    
.Lcg_apply_A_done:
    
    # Compute pAp = p^T * Ap
    mov -16(%rbp), %rax
    mov -24(%rbp), %rdx
    xor %rcx, %rcx
    pxor %xmm0, %xmm0
    
.Lcg_pap_loop:
    cmp %r11, %rcx
    jge .Lcg_pap_done
    movsd (%rax,%rcx,8), %xmm1
    movsd (%rdx,%rcx,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    inc %rcx
    jmp .Lcg_pap_loop
    
.Lcg_pap_done:
    # xmm0 = pAp, compute alpha = rr / pAp
    movsd -32(%rbp), %xmm1
    divsd %xmm0, %xmm1     # xmm1 = alpha
    
    # x = x + alpha*p
    mov %r9, %rax
    mov -16(%rbp), %rdx
    xor %rcx, %rcx
    
.Lcg_x_update_loop:
    cmp %r11, %rcx
    jge .Lcg_x_update_done
    movsd (%rax,%rcx,8), %xmm0
    movsd (%rdx,%rcx,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%rax,%rcx,8)
    inc %rcx
    jmp .Lcg_x_update_loop
    
.Lcg_x_update_done:
    
    # r = r - alpha*Ap
    mov -8(%rbp), %rax
    mov -24(%rbp), %rdx
    xor %rcx, %rcx
    
.Lcg_r_update_loop:
    cmp %r11, %rcx
    jge .Lcg_r_update_done
    movsd (%rax,%rcx,8), %xmm0
    movsd (%rdx,%rcx,8), %xmm2
    mulsd %xmm1, %xmm2
    subsd %xmm2, %xmm0
    movsd %xmm0, (%rax,%rcx,8)
    inc %rcx
    jmp .Lcg_r_update_loop
    
.Lcg_r_update_done:
    
    # Compute rr_new = r^T * r
    mov -8(%rbp), %rax
    xor %rcx, %rcx
    pxor %xmm0, %xmm0
    
.Lcg_rr_new_loop:
    cmp %r11, %rcx
    jge .Lcg_rr_new_done
    movsd (%rax,%rcx,8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    inc %rcx
    jmp .Lcg_rr_new_loop
    
.Lcg_rr_new_done:
    # xmm0 = rr_new, compute beta = rr_new / rr_old
    movsd -32(%rbp), %xmm2
    movsd %xmm0, -32(%rbp)  # save rr_new
    divsd %xmm2, %xmm0     # xmm0 = beta
    
    # p = r + beta*p
    mov -8(%rbp), %rax
    mov -16(%rbp), %rdx
    xor %rcx, %rcx
    
.Lcg_p_update_loop:
    cmp %r11, %rcx
    jge .Lcg_p_update_done
    movsd (%rax,%rcx,8), %xmm1
    movsd (%rdx,%rcx,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rdx,%rcx,8)
    inc %rcx
    jmp .Lcg_p_update_loop
    
.Lcg_p_update_done:
    
    inc %r10
    jmp .Lcg_main_loop
    
.Lcg_return_final_rr:
    movsd -32(%rbp), %xmm0
    jmp .Lcg_exit
    
.Lcg_zero_result:
    pxor %xmm0, %xmm0
    
.Lcg_exit:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    leave
    ret
