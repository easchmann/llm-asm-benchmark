    .text
    .globl mvt
    .type mvt, @function

mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    # r10 = i (row index)
    # r11 = j (column index)  
    # r12 = row stride (n*8)
    # rax = n & -4 (vector count)
    
    movq    %rdi, %r12
    shlq    $3, %r12              # r12 = n * 8 (row stride)
    
    movq    %rdi, %rax
    andq    $-4, %rax             # rax = n & ~3
    
    xorl    %r10d, %r10d          # i = 0

.row_loop:
    cmpq    %r10, %rdi
    jge     .done                  # if i >= n, done
    
    # Zero accumulator for x1 dot product
    vxorpd  %ymm2, %ymm2, %ymm2
    
    # Broadcast y_2[i] into ymm3 (lower 64 bits)
    vbroadcastsd (%r8,%r10,8), %ymm3
    
    # Column loop
    xorl    %r11d, %r11d          # j = 0
    cmpq    %rax, %r11
    jge     .scalar_tail           # if j >= vec_count go to scalar
    
.vec_loop:
    # Load A[i][j..j+3]
    vmovupd (%r9,%r11,8), %ymm4
    # Load y_1[j..j+3]  
    vmovupd (%rcx,%r11,8), %ymm5
    
    # Update dot product: ymm2 += A * y_1
    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    
    # Update x2[j..j+3] += A * y_2[i]
    vmulpd  %ymm4, %ymm3, %ymm6     # A * y_2[i]
    vmovupd (%rdx,%r11,8), %ymm7    # load x2[j..j+3]
    vaddpd  %ymm6, %ymm7, %ymm6     # x2[j..j+3] + A*y_2[i]
    vmovupd %ymm6, (%rdx,%r11,8)    # store back
    
    addq    $4, %r11
    cmpq    %rax, %r11
    jl      .vec_loop
    
.scalar_tail:
    # First reduce the 4 lanes of ymm2 to scalar
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm2, %xmm0, %xmm0     # add high and low 128-bit halves
    vhaddpd %xmm0, %xmm0, %xmm1     # horizontal add to get sum in xmm0[0]
    # Actually we want sum in xmm0[0]; vhaddpd xmm0, xmm0, xmm1 gives xmm1
    # Let's use vhaddpd xmm0, xmm0, xmm0 instead
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = xmm0[0]+xmm0[1] = sum
    # Now xmm0[0] holds the scalar sum
    
    # Scalar loop for remaining columns
    cmpq    %rdi, %r11
    jge     .after_scalar
    
.scalar_loop:
    # load A[i][j]
    movsd   (%r9,%r11,8), %xmm4
    # load y_1[j]  
    movsd   (%rcx,%r11,8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm0           # sum += A*y_1
    
    # x2[j] += A * y_2[i]
    movsd   (%r9,%r11,8), %xmm6    # reload A
    mulsd   %xmm3, %xmm6           # A * y_2[i] (xmm3[0] = y_2[i])
    movsd   (%rdx,%r11,8), %xmm7   # load x2[j]
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%rdx,%r11,8)   # store x2[j]
    
    incq    %r11
    cmpq    %rdi, %r11
    jl      .scalar_loop
    
.after_scalar:
    # Add sum to x1[i]
    movsd   (%rsi,%r10,8), %xmm4
    addsd   %xmm0, %xmm4
    movsd   %xmm4, (%rsi,%r10,8)
    
    # Advance row pointer
    addq    %r12, %r9               # r9 += n*8
    
    incq    %r10
    jmp     .row_loop

.done:
    vzeroupper
    ret
    .size mvt, .-mvt
