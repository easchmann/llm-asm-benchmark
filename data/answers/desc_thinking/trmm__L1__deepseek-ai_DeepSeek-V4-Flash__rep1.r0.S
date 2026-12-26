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
    
    # Save alpha in a register
    vmovapd %xmm0, %xmm15
    
    # m in r8, n in r9
    movq    %rdi, %r8
    movq    %rsi, %r9
    
    # We'll process columns in blocks of 4 using AVX2
    # Outer loop over rows i
    xorq    %r10, %r10          # i = 0
.Lrow_loop:
    cmpq    %r8, %r10
    jge     .Ldone
    
    # For row i, we need to accumulate sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
    # We'll process columns j in blocks of 4
    
    # r11 = number of columns processed (in multiples of 4)
    xorq    %r11, %r11          # j_block = 0
.Lcol_loop:
    # Check if we have at least 4 columns remaining
    leaq    4(%r11), %rax
    cmpq    %r9, %rax
    jg      .Lcol_remainder      # less than 4 remaining
    
    # Process 4 columns at once
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator for current row (4 doubles)
    
    # Loop over k from i+1 to m-1
    leaq    1(%r10), %r12        # k = i+1
.Lk_loop4:
    cmpq    %r8, %r12
    jge     .Lk_done4
    
    # Load A[k][i] (scalar)
    imulq   %r8, %r12, %rax      # k * m
    addq    %r10, %rax           # + i = index of A[k][i]
    vbroadcastsd (%rdx,%rax,8), %ymm1   # broadcast A[k][i]
    
    # Load B[k][j..j+3]
    imulq   %r9, %r12, %rax      # k * n
    addq    %r11, %rax           # + j_block
    vmovupd (%rcx,%rax,8), %ymm2
    
    # Accumulate: acc += A[k][i] * B[k][j]
    vfmadd231pd %ymm1, %ymm2, %ymm0
    
    incq    %r12
    jmp     .Lk_loop4
    
.Lk_done4:
    # Now add current B[i][j..j+3] before multiplying by alpha
    imulq   %r9, %r10, %rax      # i * n
    addq    %r11, %rax           # + j_block
    vmovupd (%rcx,%rax,8), %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    
    # Multiply by alpha
    vmulpd  %ymm15, %ymm0, %ymm0
    
    # Store back
    vmovupd %ymm0, (%rcx,%rax,8)
    
    addq    $4, %r11
    jmp     .Lcol_loop
    
.Lcol_remainder:
    # Handle remaining 1-3 columns with scalar code
    movq    %r11, %r13          # j = j_block
.Lcol_scalar:
    cmpq    %r9, %r13
    jge     .Lnext_row
    
    # Scalar accumulator
    vxorpd  %xmm0, %xmm0, %xmm0
    
    # Loop over k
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
    vmulsd  %xmm15, %xmm0, %xmm0
    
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
