.globl atax
.text

atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    
    # Compute n4 = n & ~3 (multiple of 4 count for vector loops)
    movq    %rsi, %r11
    andq    $-4, %r11
    
    # Clear y[0..n-1]
    xorq    %r10, %r10
    
.L_clear_y_vec:
    cmpq    %r11, %r10
    jae     .L_clear_y_scalar
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .L_clear_y_vec
    
.L_clear_y_scalar:
    cmpq    %rsi, %r10
    jae     .L_row_start
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r10,8)
    incq    %r10
    jmp     .L_clear_y_scalar
    
.L_row_start:
    # Main row loop
.L_row_loop:
    # Compute dot product: s = sum_{j=0}^{n-1} A[i][j] * x[j]
    xorq    %r10, %r10
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator = 0
    
    # Vector dot product (j = 0, 4, ..., r11-1)
    cmpq    %r11, %r10
    jae     .L_dot_scalar
    
.L_dot_vec:
    vmovupd (%rdx,%r10,8), %ymm1   # A[i][j..j+3]
    vmovupd (%rcx,%r10,8), %ymm2   # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm3    # A*x
    vaddpd  %ymm3, %ymm0, %ymm0    # acc += A*x
    addq    $4, %r10
    cmpq    %r11, %r10
    jb      .L_dot_vec
    
    # Horizontal reduction: sum the 4 lanes of ymm0
    vextractf128 $1, %ymm0, %xmm1  # upper 2 lanes → xmm1
    vaddpd  %xmm1, %xmm0, %xmm0    # xmm0 = (low_lo+high_lo, low_hi+high_hi)
    vhaddpd %xmm0, %xmm0, %xmm0    # xmm0[0] = sum of both lanes
    
.L_dot_scalar:
    # Scalar remainder (j = r11, ..., n-1)
    cmpq    %rsi, %r10
    jae     .L_dot_done
    vmovsd  (%rdx,%r10,8), %xmm1   # A[i][j]
    vmovsd  (%rcx,%r10,8), %xmm2   # x[j]
    vmulsd  %xmm2, %xmm1, %xmm1    # A*x
    vaddsd  %xmm1, %xmm0, %xmm0    # acc += A*x
    incq    %r10
    jmp     .L_dot_scalar
    
.L_dot_done:
    # Store tmp[i] = s (in low 64 bits of xmm0)
    vmovsd  %xmm0, (%r9)
    
    # Broadcast s to all lanes
    vbroadcastsd %xmm0, %ymm0
    
    # Update y[j] += A[i][j] * s for all j
    xorq    %r10, %r10
    
    # Vector update
    cmpq    %r11, %r10
    jae     .L_upd_scalar
    
.L_upd_vec:
    vmovupd (%rdx,%r10,8), %ymm1   # A[i][j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm1    # A*s
    vmovupd (%r8,%r10,8), %ymm2    # y[j..j+3]
    vaddpd  %ymm1, %ymm2, %ymm2    # y += A*s
    vmovupd %ymm2, (%r8,%r10,8)    # store
    addq    $4, %r10
    cmpq    %r11, %r10
    jb      .L_upd_vec
    
.L_upd_scalar:
    cmpq    %rsi, %r10
    jae     .L_next_row
    vmovsd  (%rdx,%r10,8), %xmm1   # A[i][j]
    vmulsd  %xmm0, %xmm1, %xmm1    # A*s
    vmovsd  (%r8,%r10,8), %xmm2    # y[j]
    vaddsd  %xmm1, %xmm2, %xmm2    # y += A*s
    vmovsd  %xmm2, (%r8,%r10,8)    # store
    incq    %r10
    jmp     .L_upd_scalar
    
.L_next_row:
    # Advance: A row pointer += 8*n; tmp pointer += 8; m--
    imulq   $8, %rsi, %rax
    addq    %rax, %rdx
    addq    $8, %r9
    decq    %rdi
    jnz     .L_row_loop
    
    vzeroupper
    ret
