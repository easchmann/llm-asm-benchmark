    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Arguments:
    # rdi = m, rsi = n, xmm0 = alpha
    # rdx = A, rcx = B
    
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Save alpha in xmm14 (callee-saved in ABI sense for this function)
    vmovapd %xmm0, %xmm14
    
    # m in r8, n in r9
    movq    %rdi, %r8
    movq    %r9, %r9
    
    # Outer loop over rows i (r10 = i)
    xorq    %r10, %r10
.Lrow_loop:
    cmpq    %r8, %r10
    jge     .Ldone
    
    # Process columns in blocks of 4 using AVX2 if n >= 4
    xorq    %r11, %r11          # j_block = 0
    
.Lcol_loop4:
    # Check if at least 4 columns remaining
    movq    %r9, %rax
    subq    %r11, %rax
    cmpq    $4, %rax
    jl      .Lcol_remainder
    
    # Initialize 4-wide accumulator to zero
    vxorpd  %ymm0, %ymm0, %ymm0
    
    # k = i+1
    leaq    1(%r10), %r12
.Lk_loop4:
    cmpq    %r8, %r12
    jge     .Lk_done4
    
    # Load A[k][i] and broadcast to ymm1
    imulq   %r8, %r12, %rax      # k * m
    addq    %r10, %rax           # + i
    vbroadcastsd (%rdx,%rax,8), %ymm1
    
    # Load B[k][j..j+3]
    imulq   %r9, %r12, %rax      # k * n
    addq    %r11, %rax           # + j_block
    vmovupd (%rcx,%rax,8), %ymm2
    
    # acc += A[k][i] * B[k][j..j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0
    
    incq    %r12
    jmp     .Lk_loop4
    
.Lk_done4:
    # Add B[i][j..j+3]
    imulq   %r9, %r10, %rax
    addq    %r11, %rax
    vmovupd (%rcx,%rax,8), %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    
    # Multiply by alpha
    vmulpd  %ymm14, %ymm0, %ymm0
    
    # Store back
    vmovupd %ymm0, (%rcx,%rax,8)
    
    addq    $4, %r11
    jmp     .Lcol_loop4
    
.Lcol_remainder:
    # Scalar loop for remaining 0-3 columns
    movq    %r11, %r13          # j = j_block
.Lcol_scalar:
    cmpq    %r9, %r13
    jge     .Lnext_row
    
    # Scalar accumulator
    vxorpd  %xmm0, %xmm0, %xmm0
    
    # k = i+1
    leaq    1(%r10), %r12
.Lk_loop_scalar:
    cmpq    %r8, %r12
    jge     .Lk_done_scalar
    
    # Load A[k][i]
    imulq   %r8, %r12, %rax
    addq    %r10, %rax
    vmovsd  (%rdx,%rax,8), %xmm1
    
    # Load B[k][j]
    imulq   %r9, %r12, %rax
    addq    %r13, %rax
    vmovsd  (%rcx,%rax,8), %xmm2
    
    # acc += A[k][i] * B[k][j]
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    
    incq    %r12
    jmp     .Lk_loop_scalar
    
.Lk_done_scalar:
    # Add B[i][j]
    imulq   %r9, %r10, %rax
    addq    %r13, %rax
    vmovsd  (%rcx,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    
    # Multiply by alpha
    vmulsd  %xmm14, %xmm0, %xmm0
    
    # Store
    vmovsd  %xmm0, (%rcx,%rax,8)
    
    incq    %r13
    jmp     .Lcol_scalar
    
.Lnext_row:
    incq    %r10
    jmp     .Lrow_loop
    
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size trmm, .-trmm
