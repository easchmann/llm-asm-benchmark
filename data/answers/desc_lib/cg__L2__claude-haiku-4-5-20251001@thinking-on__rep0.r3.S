.globl cg
cg:
    mov 8(%rsp), %r10       # Get work pointer (7th argument) before pushing
    push %rbp
    mov %rsp, %rbp
    sub $272, %rsp
    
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
    # r9 = x, r10 = work
    
    # Compute N = nx*ny*nz
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, %r11          # r11 = N
    
    # Stack layout:
    # -8(%rbp): ptr_r = work
    # -16(%rbp): ptr_p = work + N*8
    # -24(%rbp): ptr_Ap = work + 2*N*8
    # -32(%rbp): rr (scalar double)
    # -40(%rbp): temp_i
    # -48(%rbp): temp_j
    # -56(%rbp): temp_k
    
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
    mov %r14, %r8
    div %r8                 # rax = (i*ny+j), rdx = k
    mov %rdx, -56(%rbp)     # save k
    
    mov %r13, %r8
    xor %rdx, %rdx
    div %r8                 # rax = i, rdx = j
    mov %rax, -40(%rbp)     # save i
    mov %rdx, -48(%rbp)     # save j
    
    # Compute A*x[idx]
    movsd (%r9,%rcx,8), %xmm0
    movsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1      # xmm1 = 6*x[idx]
    
    # Load i, j, k
    mov -40(%rbp), %rdi     # rdi = i
    mov -48(%rbp), %rsi     # rsi = j
    mov -56(%rbp), %rax     # rax = k
    
    # Subtract x[i-1,j,k]
    test %rdi, %rdi
    jz .Lcg_skip_im
    mov %rdi, %r8
    dec %r8
    imul %r13, %r8
    add %rsi, %r8
    imul %r14, %r8
    add %rax, %r8
    subsd (%r9,%r8,8), %xmm1
.Lcg_skip_im:
    
    # Subtract x[i+1,j,k]
    mov %rdi, %r8
    inc %r8
    cmp %r12, %r8
    jge .Lcg_skip_ip
    mov %rdi, %r8
    inc %r8
    imul %r13, %r8
    add %rsi, %r8
    imul %r14, %r8
    add %rax, %r8
    subsd (%r9,%r8,8), %xmm1
.Lcg_skip_ip:
    
    # Subtract x[i,j-1,k]
    test %rsi, %rsi
    jz .Lcg_skip_jm
    mov %rdi, %r8
    imul %r13, %r8
    mov %rsi, %rdx
    dec %rdx
    add %rdx, %r8
    imul %r14, %r8
    add %rax, %r8
    subsd (%r9,%r8,8), %xmm1
.Lcg_skip_jm:
    
    # Subtract x[i,j+1,k]
    mov %rsi, %r8
    inc %r8
    cmp %r13, %r8
    jge .Lcg_skip_jp
    mov %rdi, %r8
    imul %r13, %r8
    mov %rsi, %rdx
    inc %rdx
    add %rdx, %r8
    imul %r14, %r8
    add %rax, %r8
    subsd (%r9,%r8,8), %xmm1
.Lcg_skip_jp:
    
    # Subtract x[i,j,k-1]
    test %rax, %rax
    jz .Lcg_skip_km
    mov %rcx, %r8
    dec %r8
    subsd (%r9,%r8,8), %xmm1
.Lcg_skip_km:
    
    # Subtract x[i,j,k+1]
    mov %rax, %r8
    inc %r8
    cmp %r14, %r8
    jge .Lcg_skip_kp
    mov %rcx, %r8
    inc %r8
    subsd (%r9,%r8,8), %xmm1
.Lcg_skip_kp:
    
    # r[idx] = b[idx] - A*x[idx]
    movsd (%rbx,%rcx,8), %xmm0
    subsd %xmm1, %xmm0
    mov -8(%rbp), %r8
    movsd %xmm0, (%r8,%rcx,8)
    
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
    movsd %xmm0, -32(%rbp)
    
    test %r15, %r15
    jz .Lcg_return_final_rr
    
    xor %r10, %r10
    
.Lcg_main_loop:
    cmp %r15, %r10
    jge .Lcg_return_final_rr
    
    # Compute Ap
    mov -16(%rbp), %rsi     # rsi = ptr_p
    mov -24(%rbp), %rdi     # rdi = ptr_Ap
    xor %rcx, %rcx
    
.Lcg_apply_A_loop:
    cmp %r11, %rcx
    jge .Lcg_apply_A_done
    
    # Convert linear index rcx to (i,j,k)
    mov %rcx, %rax
    xor %rdx, %rdx
    mov %r14, %r8
    div %r8                 # rax = (i*ny+j), rdx = k
    mov %rdx, -56(%rbp)     # save k
    
    mov %r13, %r8
    xor %rdx, %rdx
    div %r8                 # rax = i, rdx = j
    mov %rax, -40(%rbp)     # save i
    mov %rdx, -48(%rbp)     # save j
    
    # Compute 6*p - neighbors
    movsd (%rsi,%rcx,8), %xmm0
    movsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm0, %xmm1
    
    mov -40(%rbp), %rax     # rax = i
    mov -48(%rbp), %rdx     # rdx = j
    mov -56(%rbp), %r8      # r8 = k
    
    # Subtract p[i-1,j,k]
    test %rax, %rax
    jz .Lcg_A_skip_im
    mov %rax, %r9
    dec %r9
    imul %r13, %r9
    add %rdx, %r9
    imul %r14, %r9
    add %r8, %r9
    subsd (%rsi,%r9,8), %xmm1
.Lcg_A_skip_im:
    
    # Subtract p[i+1,j,k]
    mov %rax, %r9
    inc %r9
    cmp %r12, %r9
    jge .Lcg_A_skip_ip
    mov %rax, %r9
    inc %r9
    imul %r13, %r9
    add %rdx, %r9
    imul %r14, %r9
    add %r8, %r9
    subsd (%rsi,%r9,8), %xmm1
.Lcg_A_skip_ip:
    
    # Subtract p[i,j-1,k]
    test %rdx, %rdx
    jz .Lcg_A_skip_jm
    mov %rax, %r9
    imul %r13, %r9
    mov %rdx, %r8
    dec %r8
    add %r8, %r9
    imul %r14, %r9
    mov -56(%rbp), %r8
    add %r8, %r9
    subsd (%rsi,%r9,8), %xmm1
.Lcg_A_skip_jm:
    
    # Subtract p[i,j+1,k]
    mov %rdx, %r9
    inc %r9
    cmp %r13, %r9
    jge .Lcg_A_skip_jp
    mov %rax, %r9
    imul %r13, %r9
    mov %rdx, %r8
    inc %r8
    add %r8, %r9
    imul %r14, %r9
    mov -56(%rbp), %r8
    add %r8, %r9
    subsd (%rsi,%r9,8), %xmm1
.Lcg_A_skip_jp:
    
    # Subtract p[i,j,k-1]
    mov -56(%rbp), %r8
    test %r8, %r8
    jz .Lcg_A_skip_km
    mov %rcx, %r9
    dec %r9
    subsd (%rsi,%r9,8), %xmm1
.Lcg_A_skip_km:
    
    # Subtract p[i,j,k+1]
    mov -56(%rbp), %r8
    mov %r8, %r9
    inc %r9
    cmp %r14, %r9
    jge .Lcg_A_skip_kp
    mov %rcx, %r9
    inc %r9
    subsd (%rsi,%r9,8), %xmm1
.Lcg_A_skip_kp:
    
    movsd %xmm1, (%rdi,%rcx,8)
    
    inc %rcx
    jmp .Lcg_apply_A_loop
    
.Lcg_apply_A_done:
    
    # Compute pAp = p^T * Ap
    mov -16(%rbp), %rsi
    mov -24(%rbp), %rdi
    xor %rcx, %rcx
    pxor %xmm0, %xmm0
    
.Lcg_pap_loop:
    cmp %r11, %rcx
    jge .Lcg_pap_done
    movsd (%rsi,%rcx,8), %xmm1
    movsd (%rdi,%rcx,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    inc %rcx
    jmp .Lcg_pap_loop
    
.Lcg_pap_done:
    # xmm0 = pAp, compute alpha = rr / pAp
    movsd -32(%rbp), %xmm1
    divsd %xmm0, %xmm1
    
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
    movsd %xmm0, -32(%rbp)
    divsd %xmm2, %xmm0
    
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
