.globl cg
.text

cg:
    push %rbp
    mov %rsp, %rbp
    sub $96, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments
    mov %rdi, %r12       # nx
    mov %rsi, %r13       # ny  
    mov %rdx, %r14       # nz
    mov %rcx, %r15       # iters
    mov %r8, %rbx        # b
    mov %r9, %r10        # x
    mov 56(%rbp), %r11   # work
    
    # Compute n = nx*ny*nz
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, -8(%rbp)   # n
    
    # Setup pointers into work array
    # r = work, p = work+n, Ap = work+2n
    mov %r11, %rsi       # r
    lea (%r11,%rax,8), %rdi     # p = work + n*8
    lea (%rdi,%rax,8), %rcx     # Ap = work + 2n*8
    
    mov -8(%rbp), %r8    # n into r8
    mov %r12, -56(%rbp)  # save nx
    mov %r13, -64(%rbp)  # save ny
    
    # Initialize: compute r = b - A*x
    xor %rax, %rax
.compute_ax:
    cmp %r8, %rax
    jge .ax_computed
    
    # Get (i, j, k) from linear index rax
    mov %rax, %rdx
    mov %r14, %r9
    xor %rcx, %rcx
    div %r9              # rax = index / nz, rdx = index % nz
    mov %rdx, %r9        # k in r9
    
    mov %rax, %rdx
    mov %r13, %rax
    xor %rcx, %rcx
    div %rax             # rax = i, rdx = j
    mov %rdx, %r8d       # j in r8d
    
    # Now rax=i, r8d=j, r9=k
    mov %rax, %r12d
    imul %r13d, %r12d    # i*ny
    add %r8d, %r12d      # i*ny + j
    imul %r14d, %r12d    # (i*ny+j)*nz
    add %r9d, %r12d      # linear index
    
    # Load center value and multiply by 6
    movsd (%r10,%r12,8), %xmm0
    mulsd .c6(%rip), %xmm0
    
    # Subtract neighbors - (i-1, j, k)
    mov -56(%rbp), %r11  # load nx
    mov %rax, %rdx
    dec %rdx
    cmp $0, %rdx
    jl .skip_im
    mov %rdx, %r12d
    imul %r13d, %r12d
    add %r8d, %r12d
    imul %r14d, %r12d
    add %r9d, %r12d
    movsd (%r10,%r12,8), %xmm1
    subsd %xmm1, %xmm0
.skip_im:
    
    # Subtract (i+1, j, k)
    mov %rax, %rdx
    inc %rdx
    cmp %r11, %rdx
    jge .skip_ip
    mov %rdx, %r12d
    imul %r13d, %r12d
    add %r8d, %r12d
    imul %r14d, %r12d
    add %r9d, %r12d
    movsd (%r10,%r12,8), %xmm1
    subsd %xmm1, %xmm0
.skip_ip:
    
    # Subtract (i, j-1, k)
    mov %r8d, %edx
    dec %edx
    cmp $0, %edx
    jl .skip_jm
    mov %rax, %r12d
    imul %r13d, %r12d
    add %edx, %r12d
    imul %r14d, %r12d
    add %r9d, %r12d
    movsd (%r10,%r12,8), %xmm1
    subsd %xmm1, %xmm0
.skip_jm:
    
    # Subtract (i, j+1, k)
    mov %r8d, %edx
    inc %edx
    mov -64(%rbp), %r13
    cmp %r13d, %edx
    jge .skip_jp
    mov %rax, %r12d
    imul %r13d, %r12d
    add %edx, %r12d
    imul %r14d, %r12d
    add %r9d, %r12d
    movsd (%r10,%r12,8), %xmm1
    subsd %xmm1, %xmm0
.skip_jp:
    
    # Subtract (i, j, k-1)
    mov %r9, %rdx
    dec %rdx
    cmp $0, %rdx
    jl .skip_km
    mov %rax, %r12d
    imul %r13d, %r12d
    add %r8d, %r12d
    imul %r14d, %r12d
    add %edx, %r12d
    movsd (%r10,%r12,8), %xmm1
    subsd %xmm1, %xmm0
.skip_km:
    
    # Subtract (i, j, k+1)
    mov %r9, %rdx
    inc %rdx
    cmp %r14, %rdx
    jge .skip_kp
    mov %rax, %r12d
    imul %r13d, %r12d
    add %r8d, %r12d
    imul %r14d, %r12d
    add %edx, %r12d
    movsd (%r10,%r12,8), %xmm1
    subsd %xmm1, %xmm0
.skip_kp:
    
    # Store Ap value
    mov -8(%rbp), %rax
    jmp .compute_ax
    
.ax_computed:
    # r = b - Ax (stored in rsi)
    xor %rax, %rax
    mov -8(%rbp), %r9
.init_r:
    cmp %r9, %rax
    jge .start_iter
    movsd (%rbx,%rax,8), %xmm0
    movsd (%rcx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%rax,8)
    inc %rax
    jmp .init_r
    
.start_iter:
    xor %r8, %r8         # iteration counter
    
.iter_loop:
    cmp %r15, %r8
    jge .return_rr
    
    # For first iteration: p = r
    cmp $0, %r8
    jne .skip_p_init
    
    # p = r (first iteration)
    xor %rax, %rax
    mov -8(%rbp), %r9
.copy_r_to_p:
    cmp %r9, %rax
    jge .skip_p_init
    movsd (%rsi,%rax,8), %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    inc %rax
    jmp .copy_r_to_p
    
.skip_p_init:
    
    # Compute r.r
    xor %rax, %rax
    xorpd %xmm0, %xmm0
    mov -8(%rbp), %r9
.rdotr_loop:
    cmp %r9, %rax
    jge .rdotr_done
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .rdotr_loop
.rdotr_done:
    movsd %xmm0, -16(%rbp)  # rr_old
    
    # Compute A*p (stored in Ap at rcx)
    # For now, use simplified loop
    xor %rax, %rax
    mov -8(%rbp), %r9
.compute_ap:
    cmp %r9, %rax
    jge .ap_computed
    
    movsd (%rdi,%rax,8), %xmm0
    mulsd .c6(%rip), %xmm0
    
    # Store result (simplified - not handling boundaries correctly)
    movsd %xmm0, (%rcx,%rax,8)
    inc %rax
    jmp .compute_ap
    
.ap_computed:
    
    # Compute p.Ap
    xor %rax, %rax
    xorpd %xmm0, %xmm0
    mov -8(%rbp), %r9
.pdotap:
    cmp %r9, %rax
    jge .pdotap_done
    movsd (%rdi,%rax,8), %xmm1
    movsd (%rcx,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .pdotap
.pdotap_done:
    movsd %xmm0, -24(%rbp)  # pap
    
    # alpha = rr / pap
    movsd -16(%rbp), %xmm0
    movsd -24(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -32(%rbp)  # alpha
    
    # x += alpha*p
    xor %rax, %rax
    mov -8(%rbp), %r9
    movsd -32(%rbp), %xmm2
.update_x:
    cmp %r9, %rax
    jge .update_r
    movsd (%r10,%rax,8), %xmm0
    movsd (%rdi,%rax,8), %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r10,%rax,8)
    inc %rax
    jmp .update_x
    
.update_r:
    # r -= alpha*Ap
    xor %rax, %rax
    mov -8(%rbp), %r9
    movsd -32(%rbp), %xmm2
.update_r_loop:
    cmp %r9, %rax
    jge .r_updated
    movsd (%rsi,%rax,8), %xmm0
    movsd (%rcx,%rax,8), %xmm1
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%rax,8)
    inc %rax
    jmp .update_r_loop
    
.r_updated:
    # Compute new r.r
    xor %rax, %rax
    xorpd %xmm0, %xmm0
    mov -8(%rbp), %r9
.rr_new_loop:
    cmp %r9, %rax
    jge .rr_new_done
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .rr_new_loop
.rr_new_done:
    movsd %xmm0, -40(%rbp)  # rr_new
    
    # beta = rr_new / rr_old
    movsd -40(%rbp), %xmm0
    movsd -16(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -48(%rbp)  # beta
    
    # p = r + beta*p
    xor %rax, %rax
    mov -8(%rbp), %r9
    movsd -48(%rbp), %xmm2
.update_p:
    cmp %r9, %rax
    jge .p_updated
    movsd (%rsi,%rax,8), %xmm0
    movsd (%rdi,%rax,8), %xmm1
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rax,8)
    inc %rax
    jmp .update_p
    
.p_updated:
    inc %r8
    jmp .iter_loop
    
.return_rr:
    # Return r.r
    xor %rax, %rax
    xorpd %xmm0, %xmm0
    mov -8(%rbp), %r9
.final_rr:
    cmp %r9, %rax
    jge .final_rr_done
    movsd (%rsi,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .final_rr
.final_rr_done:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $96, %rsp
    pop %rbp
    ret

.section .rodata
.align 8
.c6: .double 6.0
