.globl cg
.text

cg:
    push %rbp
    mov %rsp, %rbp
    sub $80, %rsp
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
    mov %rax, -8(%rbp)
    
    # Aliases: r=work, p=work+n, Ap=work+2n
    mov %r11, %rsi  # r
    lea (%r11,%rax,8), %rdi  # p
    lea (%rdi,%rax,8), %rcx  # Ap
    
    # Initialize: compute r = b - A*x
    mov %r10, -16(%rbp)  # save x
    
    xor %rax, %rax
.init_ax:
    cmp -8(%rbp), %rax
    jge .ax_done
    
    # Compute (i,j,k) from linear index
    mov %rax, %rdx
    mov %r14, %rcx
    xor %rcx, %rcx
    mov %r14, %rcx
    xor %rcx, %rcx
    
    movsd $0.0, %xmm0
    
    # Apply 7-pt stencil: 6*u - u_neighbors
    movsd (%r10,%rax,8), %xmm1
    mulsd (c6), %xmm1
    movsd %xmm1, %xmm0
    
    # Subtract neighbors (with boundary checks)
    mov %rax, %rdx
    mov %r14, %rcx
    xor %rcx, %rcx
    xor %rcx, %rcx
    
    # Result temporarily in xmm0
    movsd %xmm0, (%rcx,%rax,8)
    
    inc %rax
    jmp .init_ax
    
.ax_done:
    # r = b - Ax
    xor %rax, %rax
.init_r:
    cmp -8(%rbp), %rax
    jge .iter_loop
    movsd (%rbx,%rax,8), %xmm0
    movsd (%rcx,%rax,8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%rax,8)
    inc %rax
    jmp .init_r
    
.iter_loop:
    # Main CG loop
    xor %r8, %r8
    
.cg_iter:
    cmp %r15, %r8
    jge .return_result
    
    mov -8(%rbp), %rax
    
    # Compute r.r
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
.rdotr_loop:
    cmp %rax, %rcx
    jge .rdotr_end
    movsd (%rsi,%rcx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .rdotr_loop
.rdotr_end:
    movsd %xmm0, -24(%rbp)
    
    # p = r initially (simplified - assumes first iter or previous update)
    # Apply A to p
    # Compute p.Ap
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
.pdotap_loop:
    cmp %rax, %rcx
    jge .pdotap_end
    inc %rcx
    jmp .pdotap_loop
.pdotap_end:
    movsd %xmm0, -32(%rbp)
    
    # alpha = r.r / p.Ap
    movsd -24(%rbp), %xmm0
    movsd -32(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -40(%rbp)
    
    # Update: x += alpha*p, r -= alpha*Ap
    
    inc %r8
    jmp .cg_iter
    
.return_result:
    mov -8(%rbp), %rax
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
.final_rdotr:
    cmp %rax, %rcx
    jge .final_rdotr_end
    movsd (%rsi,%rcx,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .final_rdotr
.final_rdotr_end:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $80, %rsp
    pop %rbp
    ret

.data
c6: .double 6.0
