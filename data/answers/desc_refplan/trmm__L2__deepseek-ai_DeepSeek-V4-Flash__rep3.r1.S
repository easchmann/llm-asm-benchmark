    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    
    # rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha
    
    # Save n in r13 (callee-saved)
    movq %rsi, %r13          # r13 = n
    
    # Compute n & -4 for vector count
    movq %rsi, %r12
    andq $-4, %r12           # r12 = n & -4
    
    # Broadcast alpha to ymm0
    vbroadcastsd %xmm0, %ymm0
    
    # Row loop: r9 = i
    xorl %r9d, %r9d          # i = 0
    
.L_row_loop:
    cmpq %rdi, %r9           # if (i >= m) done
    jge .L_done
    
    # Compute B + 8*n*i for row i
    movq %r9, %rax
    imulq %r13, %rax          # rax = n*i
    leaq (%rcx,%rax,8), %r8   # r8 = B + 8*n*i
    
    # k = i+1
    movq %r9, %r11
    incq %r11                 # k = i+1
    
.L_k_loop:
    cmpq %rdi, %r11
    jge .L_scale_row
    
    # Compute &A[k][i]
    movq %r11, %rax
    imulq %rdi, %rax          # rax = k*m
    addq %r9, %rax            # rax = k*m + i
    leaq (%rdx,%rax,8), %rax  # rax = &A[k][i]
    
    # Broadcast A[k][i] to ymm2
    vbroadcastsd (%rax), %ymm2
    
    # Compute B + 8*n*k for row k
    movq %r11, %rax
    imulq %r13, %rax          # rax = n*k
    leaq (%rcx,%rax,8), %r10  # r10 = B + 8*n*k
    
    # Vector part: j = 0 to n & -4
    xorl %ebx, %ebx           # j = 0
    cmpq %r12, %rbx
    jge .L_scalar_tail_inner
    
.L_vector_inner:
    # Load B[k][j..j+3] into ymm3
    vmovupd (%r10,%rbx,8), %ymm3
    # Load B[i][j..j+3] into ymm4
    vmovupd (%r8,%rbx,8), %ymm4
    # B[i][j] += A[k][i] * B[k][j]
    vfmadd231pd %ymm2, %ymm3, %ymm4
    # Store result back
    vmovupd %ymm4, (%r8,%rbx,8)
    addq $4, %rbx
    cmpq %r12, %rbx
    jl .L_vector_inner
    
.L_scalar_tail_inner:
    cmpq %r13, %rbx
    jge .L_next_k
.L_scalar_loop_inner:
    # Scalar tail for inner k loop
    movsd (%r10,%rbx,8), %xmm3
    movsd (%r8,%rbx,8), %xmm4
    vfmadd231sd %xmm2, %xmm3, %xmm4
    movsd %xmm4, (%r8,%rbx,8)
    incq %rbx
    cmpq %r13, %rbx
    jl .L_scalar_loop_inner
    
.L_next_k:
    incq %r11
    jmp .L_k_loop
    
.L_scale_row:
    # Scale row i by alpha
    xorl %ebx, %ebx           # j = 0
    cmpq %r12, %rbx
    jge .L_scale_tail
    
.L_scale_vec:
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq $4, %rbx
    cmpq %r12, %rbx
    jl .L_scale_vec
    
.L_scale_tail:
    cmpq %r13, %rbx
    jge .L_next_row
.L_scale_scalar:
    movsd (%r8,%rbx,8), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, (%r8,%rbx,8)
    incq %rbx
    cmpq %r13, %rbx
    jl .L_scale_scalar
    
.L_next_row:
    incq %r9
    jmp .L_row_loop
    
.L_done:
    vzeroupper
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size trmm, .-trmm
