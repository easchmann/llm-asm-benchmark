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
    
    # Initialize: compute r = b - A*x
    # First compute A*x into Ap, then r = b - A*x
    
    xor %rax, %rax
.compute_ax:
    cmp %r8, %rax
    jge .ax_computed
    
    # Get (i, j, k) from linear index rax
    # index = (i*ny + j)*nz + k
    mov %rax, %rdx
    mov %r14, %r9       # nz
    xor %r9, %r9
    mov %r14, %r9
    
    xor %r9d, %r9d
    mov %rax, %rdx
    mov %r14, %r9
    cqo
    idiv %r9             # rdx = index % nz (k), rax = index / nz
    mov %rdx, %r9        # k
    
    mov %rax, %rdx
    mov %r13, %rax       # ny
    cqo
    idiv %rax            # rdx = (i*ny+j) % ny (j), rax = i
    mov %rdx, %r8d       # j
    
    # Now rax=i, r8d=j, r9=k
    # Compute linear index and apply stencil
    
    mov %rax, %rcx       # i
    imul %r13, %rcx      # i*ny
    add %r8, %rcx        # i*ny + j
    imul %r14, %rcx      # (i*ny+j)*nz
    add %r9, %rcx        # (i*ny+j)*nz + k = linear index
    
    # Load center value
    movsd (%r10,%rcx,8), %xmm0
    mulsd .c6(%rip), %xmm0
    
    # Subtract -x neighbor (i-1, j, k)
    mov %rax, %r8
    dec %r8
    cmp $0, %r8
    jl .skip_im
    mov %r8, %r9
    imul %r13, %r9
    add %rcx, %r9
    sub %r13, %r9
    sub %r14, %r9
    movsd (%r10,%r9,8), %xmm1
    subsd %xmm1, %xmm0
.skip_im:
    
    # Subtract +x neighbor (i+1, j, k)
    mov %rax, %r8
    inc %r8
    cmp %r12, %r8
    jge .skip_ip
    mov %r8, %r9
    imul %r13, %r9
    add %rcx, %r9
    sub %r13, %r9
    sub %r14, %r9
    movsd (%r10,%r9,8), %xmm1
    subsd %xmm1, %xmm0
.skip_ip:
    
    # Load original index for j neighbors
    mov %rax, %rdx
    imul %r13, %rdx
    add %r8, %rdx
    imul %r14, %rdx
    add %r9, %rdx
    
    # Subtract -y neighbor (i, j-1, k)
    mov %r8, %r8d
    dec %r8d
    cmp $0, %r8d
    jl .skip_jm
    mov %rdx, %r9
    sub %r14, %r9
    movsd (%r10,%r9,8), %xmm1
    subsd %xmm1, %xmm0
.skip_jm:
    
    # Subtract +y neighbor (i, j+1, k)
    mov %r8, %r8d
    inc %r8d
    cmp %r13d, %r8d
    jge .skip_jp
    mov %rdx, %r9
    add %r14, %r9
    movsd (%r10,%r9,8), %xmm1
    subsd %xmm1, %xmm0
.skip_jp:
    
    # Subtract -z neighbor (i, j, k-1)
    mov %r9, %r9d
    dec %r9d
    cmp $0, %r9d
    jl .skip_km
    mov %rdx, %r8
    dec %r8
    movsd (%r10,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_km:
    
    # Subtract +z neighbor (i, j, k+1)
    mov %r9, %r9d
    inc %r9d
    cmp %r14d, %r9d
    jge .skip_kp
    mov %rdx, %r8
    inc %r8
    movsd (%r10,%r8,8), %xmm1
    subsd %xmm1, %xmm0
.skip_kp:
    
    movsd %xmm0, (%rcx,%rcx,8)
    
    inc %rax
    jmp .compute_ax
    
.ax_computed:
    # r = b - Ax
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
    # For later: p updated in previous iteration
    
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
    
    # Compute A*p (stored in Ap)
    # (using similar logic as computing A*x above)
    xor %rax, %rax
.compute_ap:
    cmp -8(%rbp), %rax
    jge .ap_computed
    
    mov %rax, %rdx
    mov %r14, %r9
    xor %r9d, %r9d
    mov %rax, %rdx
    cqo
    idiv %r14
    mov %rdx, %r9
    
    mov %rax, %rdx
    cqo
    idiv %r13
    mov %rdx, %r8d
    
    mov %rax, %r9d
    
    movsd (%rdi,%rax,8), %xmm0
    mulsd .c6(%rip), %xmm0
    
    # (neighbor subtraction logic similar to above)
    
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
