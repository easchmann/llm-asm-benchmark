.globl cg
.text

cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12      # nx
    mov %rsi, %r13      # ny
    mov %rdx, %r14      # nz
    mov %rcx, %r15      # iters
    mov 16(%rbp), %r10  # work
    # r8 = b, r9 = x
    
    # Compute n = nx*ny*nz
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, %r11
    
    test %r15, %r15
    jz .L_ret_zero
    
    # Work array: r[0..n), p[n..2n), Ap[2n..3n)
    mov %r10, %rdi
    lea (%r10, %r11, 8), %rsi
    lea (%rsi, %r11, 8), %rbx
    
    # Copy b to r, then subtract A*x from it
    xor %rcx, %rcx
.L_copy_b_loop:
    cmp %rcx, %r11
    je .L_copy_b_done
    movsd (%r8, %rcx, 8), %xmm0
    movsd %xmm0, (%rdi, %rcx, 8)
    inc %rcx
    jmp .L_copy_b_loop
    
.L_copy_b_done:
    # Now compute A*x into rbx and subtract from r
    xor %rcx, %rcx
.L_ax_loop:
    cmp %rcx, %r11
    je .L_ax_done
    
    # Get linear index rcx, convert to i,j,k
    mov %rcx, %rax
    xor %rdx, %rdx
    mov %r14, %r8
    div %r8                    # rax = quotient, rdx = k
    mov %rdx, %r8              # k in r8
    
    xor %rdx, %rdx
    mov %r13, %r10
    div %r10                   # rax = quotient, rdx = j
    mov %rdx, %r10             # j in r10
    mov %rax, %rdx             # i in rdx
    
    # Now: rdx=i, r10=j, r8=k, compute A*x[i,j,k]
    movsd (%r9, %rcx, 8), %xmm0  # x[i,j,k]
    mulsd .L_six(%rip), %xmm0    # 6*x[i,j,k]
    
    # Subtract neighbors
    # i+1: if i+1 < nx
    mov %rdx, %rax
    inc %rax
    cmp %rax, %r12
    jle .L_skip_ip1
    mov %rax, %r11
    imul %r13, %r11
    add %r10, %r11
    imul %r14, %r11
    add %r8, %r11
    movsd (%r9, %r11, 8), %xmm1
    subsd %xmm1, %xmm0
.L_skip_ip1:
    
    # i-1: if i > 0
    mov %rdx, %rax
    test %rax, %rax
    jz .L_skip_im1
    dec %rax
    mov %rax, %r11
    imul %r13, %r11
    add %r10, %r11
    imul %r14, %r11
    add %r8, %r11
    movsd (%r9, %r11, 8), %xmm1
    subsd %xmm1, %xmm0
.L_skip_im1:
    
    # j+1: if j+1 < ny
    mov %r10, %rax
    inc %rax
    cmp %rax, %r13
    jle .L_skip_jp1
    mov %rdx, %r11
    imul %r13, %r11
    add %rax, %r11
    imul %r14, %r11
    add %r8, %r11
    movsd (%r9, %r11, 8), %xmm1
    subsd %xmm1, %xmm0
.L_skip_jp1:
    
    # j-1: if j > 0
    mov %r10, %rax
    test %rax, %rax
    jz .L_skip_jm1
    dec %rax
    mov %rdx, %r11
    imul %r13, %r11
    add %rax, %r11
    imul %r14, %r11
    add %r8, %r11
    movsd (%r9, %r11, 8), %xmm1
    subsd %xmm1, %xmm0
.L_skip_jm1:
    
    # k+1: if k+1 < nz
    mov %r8, %rax
    inc %rax
    cmp %rax, %r14
    jle .L_skip_kp1
    mov %rdx, %r11
    imul %r13, %r11
    add %r10, %r11
    imul %r14, %r11
    add %rax, %r11
    movsd (%r9, %r11, 8), %xmm1
    subsd %xmm1, %xmm0
.L_skip_kp1:
    
    # k-1: if k > 0
    mov %r8, %rax
    test %rax, %rax
    jz .L_skip_km1
    dec %rax
    mov %rdx, %r11
    imul %r13, %r11
    add %r10, %r11
    imul %r14, %r11
    add %rax, %r11
    movsd (%r9, %r11, 8), %xmm1
    subsd %xmm1, %xmm0
.L_skip_km1:
    
    # Store in Ap and subtract from r
    mov 16(%rbp), %r11
    lea (%r11, %r15, 8), %rsi
    lea (%rsi, %r15, 8), %rsi
    movsd %xmm0, (%rsi, %rcx, 8)
    movsd (%rdi, %rcx, 8), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%rdi, %rcx, 8)
    
    inc %rcx
    jmp .L_ax_loop
    
.L_ax_done:
    # Copy r to p
    xor %rcx, %rcx
.L_copy_rp_loop:
    cmp %rcx, %r11
    je .L_copy_rp_done
    movsd (%rdi, %rcx, 8), %xmm0
    mov 16(%rbp), %rsi
    lea (%rsi, %r11, 8), %rsi
    movsd %xmm0, (%rsi, %rcx, 8)
    inc %rcx
    jmp .L_copy_rp_loop
    
.L_copy_rp_done:
    # CG iterations
    xor %r8, %r8        # iter counter
    
.L_cg_iter_loop:
    cmp %r8, %r15
    je .L_cg_done
    
    # Compute rr = r.r
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
.L_rr_loop:
    cmp %rcx, %r11
    je .L_rr_done
    movsd (%rdi, %rcx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .L_rr_loop
.L_rr_done:
    movsd %xmm0, -8(%rbp)       # Save rr
    
    inc %r8
    jmp .L_cg_iter_loop
    
.L_cg_done:
    # Return r.r
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
.L_final_rr_loop:
    cmp %rcx, %r11
    je .L_final_rr_done
    movsd (%rdi, %rcx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .L_final_rr_loop
.L_final_rr_done:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    
.L_ret_zero:
    xorpd %xmm0, %xmm0
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    
.section .rodata
.L_six:
    .double 6.0
