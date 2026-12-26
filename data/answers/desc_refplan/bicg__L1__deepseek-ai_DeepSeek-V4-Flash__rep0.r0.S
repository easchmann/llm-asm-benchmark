.text
.globl bicg

# void bicg(long m, long n, const double *A, double *s, double *q, 
#           const double *p, const double *r)
bicg:
    # Save callee-saved registers if needed (we use only caller-saved ones here)
    
    # Load r pointer (7th argument at 8(%rsp))
    movq    8(%rsp), %r10
    
    # Save m and n (in case we need them later)
    # rdi = m, rsi = n
    
    # Clear s: vector part (4 doubles at a time)
    movq    %rdi, %rax          # rax = m
    movq    %rdi, %r11
    andq    $-4, %r11           # r11 = m & ~3 (multiple of 4)
    
    # Clear s vector part
    xorl    %eax, %eax
.clear_s_vec:
    cmpq    %r11, %rax
    jge     .clear_s_scalar
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .clear_s_vec
    
.clear_s_scalar:
    cmpq    %rdi, %rax
    jge     .s_cleared
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .clear_s_scalar
    
.s_cleared:
    # Now loop over rows
    movq    %rsi, %rsi          # rsi = n (number of rows to process)
    movq    %rdx, %rdx          # rdx = current row pointer (A)
    
.row_loop:
    testq   %rsi, %rsi
    jz      .done
    
    # Compute r[i] broadcast
    vbroadcastsd (%r10), %ymm3
    
    # Clear ymm2 for dot product
    vxorpd  %ymm2, %ymm2, %ymm2
    
    # Initialize column index
    xorl    %eax, %eax
    
    # Vector part: j from 0 to r11-1, step 4
.vec_part:
    cmpq    %r11, %rax
    jge     .scalar_part
    
    # Load A[i][j..j+3]
    vmovupd (%rdx,%rax,8), %ymm4
    
    # Multiply by p[j..j+3] and add to dot product
    vmulpd  (%r9,%rax,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    
    # Multiply by r[i] and add to s[j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm5
    vmovupd (%rcx,%rax,8), %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)
    
    addq    $4, %rax
    jmp     .vec_part
    
.scalar_part:
    cmpq    %rdi, %rax
    jge     .row_done_scalar
    
    # Scalar operations
    vmovsd  (%rdx,%rax,8), %xmm4  # A[i][j]
    vmovsd  (%r9,%rax,8), %xmm5   # p[j]
    vmulsd  %xmm5, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2   # dot product update
    
    # s[j] += A[i][j] * r[i]
    vmovsd  (%rcx,%rax,8), %xmm6
    vmulsd  %xmm3, %xmm4, %xmm5
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx,%rax,8)
    
    incq    %rax
    jmp     .scalar_part
    
.row_done_scalar:
    # Reduce ymm2 to scalar and store to q[i]
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)
    
    # Advance pointers
    leaq    (%rdx,%rdi,8), %rdx   # row pointer += 8*m
    addq    $8, %r10              # r pointer++
    addq    $8, %r8               # q pointer++
    decq    %rsi
    jmp     .row_loop
    
.done:
    vzeroupper
    ret
