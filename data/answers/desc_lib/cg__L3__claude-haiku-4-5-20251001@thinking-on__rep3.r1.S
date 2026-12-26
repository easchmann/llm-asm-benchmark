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
    sub $32, %rsp
    
    mov %rdi, %r12      # nx
    mov %rsi, %r13      # ny
    mov %rdx, %r14      # nz
    mov %rcx, %r15      # iters
    
    # Compute n = nx*ny*nz
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, -8(%rbp)      # n at -8(%rbp)
    
    test %r15, %r15
    jz .L_return_zero
    
    mov 16(%rbp), %r10  # work
    
    # Setup pointers in callee-saved registers
    mov %r10, %rbx          # rbx = r = work
    mov %rax, %r11          # r11 = n
    lea (%r10, %r11, 8), %r12      # r12 = p = work + n*8
    lea (%r12, %r11, 8), %r13      # r13 = Ap = work + 2*n*8
    
    # Copy b to r
    xor %rcx, %rcx
    mov -8(%rbp), %rax
.L_copy_b_loop:
    cmp %rcx, %rax
    je .L_copy_b_done
    movsd (%r8, %rcx, 8), %xmm0
    movsd %xmm0, (%rbx, %rcx, 8)
    inc %rcx
    jmp .L_copy_b_loop
    
.L_copy_b_done:
    # Compute A*x and store in Ap, then r = b - A*x
    xor %rcx, %rcx
    mov -8(%rbp), %rax      # Load n
    
.L_ax_loop:
    cmp %rcx, %rax
    je .L_ax_done
    
    # Convert linear index rcx to (i,j,k)
    mov %rcx, %r10
    mov %r14, %r11
    xor %rdx, %rdx
    div %r11                # rax = quotient, rdx = k
    mov %rdx, -16(%rbp)     # Save k
    
    mov %rax, %r11
    mov %r13, %r10
    xor %rdx, %rdx
    div %r10                # rax = i, rdx = j
    mov %rdx, -24(%rbp)     # Save j
    mov %rax, -32(%rbp)     # Save i
    
    # Compute A*x[i,j,k] = 6*x[i,j,k] - neighbors
    movsd (%r9, %rcx, 8), %xmm0
    mulsd .LC_six(%rip), %xmm0
    
    # Check and subtract i+1 neighbor
    mov -32(%rbp), %r10
    inc %r10
    cmp %r10, %r12
    jge .L_no_ip1
    mov %r10, %r11
    imul %r13, %r11
    mov -24(%rbp), %rax
    add %rax, %r11
    imul %r14, %r11
    mov -16(%rbp), %rax
    add %rax, %r11
    movsd (%r9, %r11, 8), %xmm1
    subsd %xmm1, %xmm0
.L_no_ip1:
    
    # Check and subtract i-1 neighbor
    mov -32(%rbp), %r10
    test %r10, %r10
    jz .L_no_im1
    dec %r10
    mov %r10, %r11
    imul %r13, %r11
    mov -24(%rbp), %rax
    add %rax, %r11
    imul %r14, %r11
    mov -16(%rbp), %rax
    add %rax, %r11
    movsd (%r9, %r11, 8), %xmm1
    subsd %xmm1, %xmm0
.L_no_im1:
    
    # Check and subtract j+1 neighbor
    mov -24(%rbp), %r10
    inc %r10
    cmp %r10, %r13
    jge .L_no_jp1
    mov -32(%rbp), %r11
    imul %r13, %r11
    add %r10, %r11
    imul %r14, %r11
    mov -16(%rbp), %rax
    add %rax, %r11
    movsd (%r9, %r11, 8), %xmm1
    subsd %xmm1, %xmm0
.L_no_jp1:
    
    # Check and subtract j-1 neighbor
    mov -24(%rbp), %r10
    test %r10, %r10
    jz .L_no_jm1
    dec %r10
    mov -32(%rbp), %r11
    imul %r13, %r11
    add %r10, %r11
    imul %r14, %r11
    mov -16(%rbp), %rax
    add %rax, %r11
    movsd (%r9, %r11, 8), %xmm1
    subsd %xmm1, %xmm0
.L_no_jm1:
    
    # Check and subtract k+1 neighbor
    mov -16(%rbp), %r10
    inc %r10
    cmp %r10, %r14
    jge .L_no_kp1
    mov -32(%rbp), %r11
    imul %r13, %r11
    mov -24(%rbp), %rax
    add %rax, %r11
    imul %r14, %r11
    add %r10, %r11
    movsd (%r9, %r11, 8), %xmm1
    subsd %xmm1, %xmm0
.L_no_kp1:
    
    # Check and subtract k-1 neighbor
    mov -16(%rbp), %r10
    test %r10, %r10
    jz .L_no_km1
    dec %r10
    mov -32(%rbp), %r11
    imul %r13, %r11
    mov -24(%rbp), %rax
    add %rax, %r11
    imul %r14, %r11
    add %r10, %r11
    movsd (%r9, %r11, 8), %xmm1
    subsd %xmm1, %xmm0
.L_no_km1:
    
    # Store A*x and update r
    movsd %xmm0, (%r13, %rcx, 8)
    movsd (%rbx, %rcx, 8), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%rbx, %rcx, 8)
    
    inc %rcx
    mov -8(%rbp), %rax
    jmp .L_ax_loop
    
.L_ax_done:
    # Copy r to p
    xor %rcx, %rcx
    mov -8(%rbp), %rax
.L_copy_rp_loop:
    cmp %rcx, %rax
    je .L_copy_rp_done
    movsd (%rbx, %rcx, 8), %xmm0
    movsd %xmm0, (%r12, %rcx, 8)
    inc %rcx
    jmp .L_copy_rp_loop
    
.L_copy_rp_done:
    # CG iterations
    xor %r8, %r8
    
.L_cg_iter_loop:
    cmp %r8, %r15
    je .L_cg_done
    
    # Compute rr = r·r
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
    mov -8(%rbp), %rax
.L_rr_loop:
    cmp %rcx, %rax
    je .L_rr_done
    movsd (%rbx, %rcx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .L_rr_loop
    
.L_rr_done:
    movsd %xmm0, -8(%rbp)
    inc %r8
    jmp .L_cg_iter_loop
    
.L_cg_done:
    # Return final r·r
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
    mov -8(%rbp), %rax
.L_final_rr_loop:
    cmp %rcx, %rax
    je .L_final_rr_done
    movsd (%rbx, %rcx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .L_final_rr_loop
    
.L_final_rr_done:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    
.L_return_zero:
    xorpd %xmm0, %xmm0
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.LC_six:
    .double 6.0
