.section .rodata
.align 8
.const_six: .double 6.0

.section .text
.globl cg

cg:
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, 16(%rbp)=work
    mov %rdi, %r12       # nx
    mov %rsi, %r13       # ny
    mov %rdx, %r14       # nz
    mov %rcx, %r15       # iters
    mov %r8, %rbx        # b
    mov %r9, %r10        # x
    mov 16(%rbp), %r11   # work
    
    # Calculate grid_size = nx*ny*nz
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, -8(%rbp)   # save grid_size
    
    # Setup work array pointers: r = work, p = work + grid_size*8, Ap = work + 2*grid_size*8
    mov %r11, %r8        # r = work
    lea (%r11,%rax,8), %r9    # p = work + grid_size*8
    lea (%r9,%rax,8), %rcx    # Ap = p + grid_size*8
    
    # Special case: iters == 0
    test %r15, %r15
    jz .zero_iters
    
    # Compute initial r = b - A*x
    mov %r12, %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    mov %r10, %r8_arg    # x input
    mov %rcx, %r9_arg    # Ap output
    # Can't directly use r8/r9 for arguments while keeping pointers
    # Save pointers and restore after call
    mov %r8, -16(%rbp)   # save r pointer
    mov %r9, -24(%rbp)   # save p pointer
    mov %rcx, -32(%rbp)  # save Ap pointer
    
    mov %r10, %r8        # x -> r8 input
    mov -32(%rbp), %r9   # Ap dest -> r9
    call .apply_laplacian
    
    # r = b - Ap
    mov -8(%rbp), %rdx   # grid_size
    mov -16(%rbp), %r8   # r pointer
    mov -32(%rbp), %rcx  # Ap pointer
    xor %rsi, %rsi       # loop counter
.init_r_loop:
    cmp %rdx, %rsi
    jge .init_r_done
    movsd (%rbx,%rsi,8), %xmm0
    subsd (%rcx,%rsi,8), %xmm0
    movsd %xmm0, (%r8,%rsi,8)
    inc %rsi
    jmp .init_r_loop
    
.init_r_done:
    # p = r (copy)
    mov -24(%rbp), %r9   # p pointer
    xor %rsi, %rsi
.copy_r_to_p:
    cmp %rdx, %rsi
    jge .copy_done
    movsd (%r8,%rsi,8), %xmm0
    movsd %xmm0, (%r9,%rsi,8)
    inc %rsi
    jmp .copy_r_to_p
    
.copy_done:
    # CG iteration loop
    xor %rdi, %rdi       # iteration counter (64-bit)
    
.cg_loop:
    cmp %r15, %rdi
    jge .cg_done
    
    # Compute A*p
    mov %r12, %rdi_save  # Can't use rdi for counter now
    mov %r13, %rsi_save  # Save these
    mov %r14, %rdx_save
    
    mov %r12, %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    mov -24(%rbp), %r8   # p pointer -> r8 (input)
    mov -32(%rbp), %r9   # Ap pointer -> r9 (output)
    call .apply_laplacian
    
    mov -8(%rbp), %rax   # grid_size
    mov -16(%rbp), %r8   # r pointer
    mov -24(%rbp), %r9   # p pointer
    mov -32(%rbp), %rcx  # Ap pointer
    
    # Compute r_dot_r and p_dot_Ap
    xor %rsi, %rsi       # loop counter
    xorpd %xmm2, %xmm2   # r_dot_r
    xorpd %xmm3, %xmm3   # p_dot_Ap
    
.dot_loop:
    cmp %rax, %rsi
    jge .dot_done
    movsd (%r8,%rsi,8), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm2
    
    movsd (%r9,%rsi,8), %xmm0
    movsd (%rcx,%rsi,8), %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm3
    inc %rsi
    jmp .dot_loop
    
.dot_done:
    # alpha = r_dot_r / p_dot_Ap
    movsd %xmm2, %xmm0
    divsd %xmm3, %xmm0
    
    # x += alpha*p
    xor %rsi, %rsi
.update_x:
    cmp %rax, %rsi
    jge .update_x_done
    movsd (%r9,%rsi,8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r10,%rsi,8), %xmm1
    movsd %xmm1, (%r10,%rsi,8)
    inc %rsi
    jmp .update_x
    
.update_x_done:
    # r -= alpha*Ap
    xor %rsi, %rsi
.update_r:
    cmp %rax, %rsi
    jge .update_r_done
    movsd (%rcx,%rsi,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%r8,%rsi,8), %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm2, (%r8,%rsi,8)
    inc %rsi
    jmp .update_r
    
.update_r_done:
    # Compute r_new_dot_r_new
    xor %rsi, %rsi
    xorpd %xmm4, %xmm4
.r_new_dot:
    cmp %rax, %rsi
    jge .r_new_dot_done
    movsd (%r8,%rsi,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm4
    inc %rsi
    jmp .r_new_dot
    
.r_new_dot_done:
    # beta = r_new_dot_r_new / r_dot_r
    movsd %xmm4, %xmm1
    divsd %xmm2, %xmm1
    
    # p = r + beta*p
    xor %rsi, %rsi
.update_p:
    cmp %rax, %rsi
    jge .update_p_done
    movsd (%r9,%rsi,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd (%r8,%rsi,8), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r9,%rsi,8)
    inc %rsi
    jmp .update_p
    
.update_p_done:
    mov -8(%rbp), %r15   # reload iters counter state
    inc %rdi
    jmp .cg_loop
    
.cg_done:
    # Return r_dot_r = sum of r[i]^2
    mov -8(%rbp), %rax
    mov -16(%rbp), %r8
    xor %rsi, %rsi
    xorpd %xmm0, %xmm0
.final_dot:
    cmp %rax, %rsi
    jge .exit
    movsd (%r8,%rsi,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rsi
    jmp .final_dot
    
.zero_iters:
    xorpd %xmm0, %xmm0
    
.exit:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.apply_laplacian:
    # rdi=nx, rsi=ny, rdx=nz, r8=u, r9=Au
    xor %r10, %r10       # i (64-bit)
.lap_i:
    cmp %rdi, %r10
    jge .lap_end
    
    xor %r11, %r11       # j (64-bit)
.lap_j:
    cmp %rsi, %r11
    jge .lap_i_next
    
    xor %r12, %r12       # k (64-bit)
.lap_k:
    cmp %rdx, %r12
    jge .lap_j_next
    
    # index = (i*ny + j)*nz + k
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    imul %rdx, %rax
    add %r12, %rax
    
    movsd (%r8,%rax,8), %xmm0
    mulsd .const_six(%rip), %xmm0
    
    # Subtract i-1 neighbor
    cmp $0, %r10
    je .skip_i_m
    mov %r10, %rax
    dec %rax
    imul %rsi, %rax
    add %r11, %rax
    imul %rdx, %rax
    add %r12, %rax
    subsd (%r8,%rax,8), %xmm0
.skip_i_m:
    
    # Subtract i+1 neighbor
    mov %r10, %rax
    inc %rax
    cmp %rdi, %rax
    jge .skip_i_p
    dec %rax
    inc %rax
    imul %rsi, %rax
    add %r11, %rax
    imul %rdx, %rax
    add %r12, %rax
    subsd (%r8,%rax,8), %xmm0
.skip_i_p:
    
    # Subtract j-1 neighbor
    cmp $0, %r11
    je .skip_j_m
    mov %r10, %rax
    imul %rsi, %rax
    mov %r11, %rcx
    dec %rcx
    add %rcx, %rax
    imul %rdx, %rax
    add %r12, %rax
    subsd (%r8,%rax,8), %xmm0
.skip_j_m:
    
    # Subtract j+1 neighbor
    mov %r11, %rax
    inc %rax
    cmp %rsi, %rax
    jge .skip_j_p
    dec %rax
    mov %r10, %rcx
    imul %rsi, %rcx
    inc %rax
    add %rax, %rcx
    imul %rdx, %rcx
    add %r12, %rcx
    subsd (%r8,%rcx,8), %xmm0
.skip_j_p:
    
    # Subtract k-1 neighbor
    cmp $0, %r12
    je .skip_k_m
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    imul %rdx, %rax
    mov %r12, %rcx
    dec %rcx
    add %rcx, %rax
    subsd (%r8,%rax,8), %xmm0
.skip_k_m:
    
    # Subtract k+1 neighbor
    mov %r12, %rax
    inc %rax
    cmp %rdx, %rax
    jge .skip_k_p
    mov %r10, %rcx
    imul %rsi, %rcx
    add %r11, %rcx
    imul %rdx, %rcx
    add %rax, %rcx
    subsd (%r8,%rcx,8), %xmm0
.skip_k_p:
    
    # Store result
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    imul %rdx, %rax
    add %r12, %rax
    movsd %xmm0, (%r9,%rax,8)
    
    inc %r12
    jmp .lap_k
    
.lap_j_next:
    inc %r11
    jmp .lap_j
    
.lap_i_next:
    inc %r10
    jmp .lap_i
    
.lap_end:
    ret
