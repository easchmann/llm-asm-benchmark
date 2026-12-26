    .text
    .globl mvt
    .type mvt, @function

mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    # Save callee-saved registers we will use
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Compute rax = n & -4 for SIMD vector count
    movq %rdi, %rax
    andq $-4, %rax
    
    # Row loop index i in r10
    xorl %r10d, %r10d          # i = 0
    
.row_loop:
    cmpq %rdi, %r10
    jge .done
    
    # Broadcast y_2[i] into ymm3
    vbroadcastsd (%r8,%r10,8), %ymm3
    
    # Clear ymm2 for dot product accumulation
    vxorpd %ymm2, %ymm2, %ymm2
    
    # Current row pointer in r11 = A + i*n
    movq %r9, %r11             # r11 = start of row i
    
    # Column index j in r12
    xorl %r12d, %r12d          # j = 0
    
.cmp_vec:
    cmpq %rax, %r12
    jge .scalar_loop_start
    
    # Vector portion: process 4 doubles at a time
    vmovupd (%r11,%r12,8), %ymm4          # A[i][j..j+3]
    vmovupd (%rcx,%r12,8), %ymm5          # y_1[j..j+3]
    vmulpd %ymm5, %ymm4, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2            # add to dot product
    
    vmovupd (%rdx,%r12,8), %ymm5          # x2[j..j+3]
    vmulpd %ymm3, %ymm4, %ymm4            # A[i][j] * y_2[i]
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdx,%r12,8)          # store back to x2
    
    addq $4, %r12
    jmp .cmp_vec
    
.scalar_loop_start:
    # Scalar loop for remaining elements
.cmp_scalar:
    cmpq %rdi, %r12
    jge .reduce_dot
    
    movsd (%r11,%r12,8), %xmm4            # A[i][j]
    movsd (%rcx,%r12,8), %xmm5            # y_1[j]
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2                    # add to dot product
    
    movsd (%rdx,%r12,8), %xmm6            # x2[j]
    movsd %xmm3, %xmm7
    mulsd %xmm4, %xmm7                    # A[i][j] * y_2[i]
    addsd %xmm7, %xmm6
    movsd %xmm6, (%rdx,%r12,8)            # store back
    
    incq %r12
    jmp .cmp_scalar
    
.reduce_dot:
    # Reduce ymm2 to scalar sum (sum all 4 lanes)
    vhaddpd %ymm2, %ymm2, %ymm2
    vperm2f128 $1, %ymm2, %ymm2, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    
    # Extract low scalar value from ymm2 into xmm0
    vmovq %xmm2, %xmm0
    
    # Add to x1[i]
    addsd (%rsi,%r10,8), %xmm0
    movsd %xmm0, (%rsi,%r10,8)
    
    # Advance row pointer by n*8 bytes
    leaq (%r9,%rdi,8), %r9
    incq %r10
    jmp .row_loop
    
.done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
    
    .size mvt, .-mvt
