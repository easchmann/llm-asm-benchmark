.globl atax
.text

atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    
    # Save original values we'll need
    pushq %rbp
    movq %rsp, %rbp
    
    # r10 = j, r11 = n & -4 (vector n)
    movq %rsi, %r10
    movq %rsi, %r11
    andq $-4, %r11
    
    # Clear y (vector part)
    xorl %r10d, %r10d
.Lclear_y_vec:
    cmpq %r11, %r10
    jge .Lclear_y_scalar
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%r10,8)
    addq $4, %r10
    jmp .Lclear_y_vec
    
.Lclear_y_scalar:
    cmpq %rsi, %r10
    jge .Lrow_loop_start
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r8,%r10,8)
    incq %r10
    jmp .Lclear_y_scalar
    
.Lrow_loop_start:
    # rdx = A row pointer, r9 = tmp pointer, rdi = m remaining
    # Need to keep m in a safe place
    movq %rdi, %rax  # save m
    
.Lrow_loop:
    testq %rax, %rax
    jz .Lfinish
    
    # --- dot product for this row ---
    # r10 = j, r11 = n_vec
    xorl %r10d, %r10d
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator
    
.Ldot_vec:
    cmpq %r11, %r10
    jge .Ldot_scalar
    vmovupd (%rdx,%r10,8), %ymm1     # A[i][j..j+3]
    vmovupd (%rcx,%r10,8), %ymm2     # x[j..j+3]
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %r10
    jmp .Ldot_vec
    
.Ldot_scalar:
    # Reduce ymm0 to scalar sum in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vunpcklpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    # scalar tail for dot product
    cmpq %rsi, %r10
    jge .Lstore_tmp
.Ldot_tail:
    vmovsd (%rdx,%r10,8), %xmm1
    vmulsd (%rcx,%r10,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r10
    cmpq %rsi, %r10
    jl .Ldot_tail
    
.Lstore_tmp:
    vmovsd %xmm0, (%r9)             # tmp[i] = s
    
    # --- update y[j] += A[i][j] * s for all j ---
    vbroadcastsd (%r9), %ymm3        # s broadcast
    
    xorl %r10d, %r10d
.Lupdate_vec:
    cmpq %r11, %r10
    jge .Lupdate_scalar
    vmovupd (%rdx,%r10,8), %ymm1     # A[i][j..j+3]
    vmulpd %ymm3, %ymm1, %ymm1
    vmovupd (%r8,%r10,8), %ymm2      # y[j..j+3]
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%r10,8)
    addq $4, %r10
    jmp .Lupdate_vec
    
.Lupdate_scalar:
    cmpq %rsi, %r10
    jge .Lnext_row
.Lupdate_tail:
    vmovsd (%rdx,%r10,8), %xmm1
    vmulsd %xmm3, %xmm1, %xmm1
    vmovsd (%r8,%r10,8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r8,%r10,8)
    incq %r10
    cmpq %rsi, %r10
    jl .Lupdate_tail
    
.Lnext_row:
    # advance pointers
    leaq (%rdx,%rsi,8), %rdx      # next row
    addq $8, %r9                  # next tmp
    decq %rax                     # decrement row counter
    jmp .Lrow_loop
    
.Lfinish:
    vzeroupper
    popq %rbp
    ret
