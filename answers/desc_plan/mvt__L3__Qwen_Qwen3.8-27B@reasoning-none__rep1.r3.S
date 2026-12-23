.file   "mvt.S"
    .globl  mvt
    .type   mvt, @function
    .text
    .code64

mvt:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move input arguments to callee-saved registers
    # rdi = n
    movq    %rdi, %r15
    # rsi = x1 (kept in rsi for Loop 1)
    # rdx = x2
    movq    %rdx, %rbx
    # rcx = y_1
    movq    %rcx, %r12
    # r8 = y_2
    movq    %r8, %r13
    # r9 = A
    movq    %r9, %r14

    # Set up pointers for Loop 1
    # r16 will be the running pointer for A rows
    movq    %r14, %r16  # r16 = A base for Loop 1

    # Loop 1: x1 += A * y_1
    # for i in 0..n-1:
    #   x1[i] += sum_{j=0}^{n-1} A[i][j] * y_1[j]
    
    xorl    %eax, %eax      # i = 0
.L1_outer:
    cmpq    %r15, %rax
    jge     .L1_done

    # Initialize vector accumulator to zero
    vpxor   %ymm0, %ymm0, %ymm0

    # Compute n/4 for vector loop count
    movq    %r15, %rdx
    shrq    $2, %rdx         # d = n / 4
    
    # Pointers for inner loop
    movq    %r16, %r8        # r8 = A[i]
    movq    %r12, %r11       # r11 = y_1
    
    .L1_inner_vec:
    testq   %rdx, %rdx
    jz      .L1_inner_rem
    
    # Load 4 doubles from A
    vmovapd (%r8), %ymm1
    # Load 4 doubles from y_1
    vmovapd (%r11), %ymm2
    # FMA: ymm0 += ymm1 * ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    
    # Advance pointers
    addq    $32, %r8
    addq    $32, %r11
    decq    %rdx
    jmp     .L1_inner_vec

    .L1_inner_rem:
    # Handle remainder (n % 4 elements)
    movq    %r15, %rdx
    andq    $3, %rdx         # d = n % 4
    
    # Scalar accumulator for remainder
    vpxor   %xmm5, %xmm5, %xmm5     # zero xmm5

    .L1_rem_loop:
    testq   %rdx, %rdx
    jz      .L1_end_inner
    
    # Load A[i][j]
    vmovsd  (%r8), %xmm6
    # Load y_1[j]
    vmovsd  (%r11), %xmm7
    # Multiply and add to accumulator
    vfmadd231sd %xmm6, %xmm7, %xmm5
    
    # Advance pointers
    addq    $8, %r8
    addq    $8, %r11
    decq    %rdx
    jmp     .L1_rem_loop

    .L1_end_inner:
    # Reduce ymm0 to scalar
    # ymm0 has [d0, d1, d2, d3]
    # Move high 128 bits to xmm1
    vextractf128 $1, %ymm0, %xmm1
    # Add low and high: xmm0 = xmm0 + xmm1
    vaddpd  %xmm1, %xmm0
    # Now xmm0 has [d0+d2, d1+d3]
    # Shuffle to [d1+d3, d0+d2]
    vshufpd $0x1, %xmm0, %xmm1
    # Add: xmm0 = xmm0 + xmm1
    vaddpd  %xmm1, %xmm0
    # Now xmm0[0] is the sum
    
    # Add scalar remainder: xmm0 = xmm0 + xmm5
    vaddsd  %xmm5, %xmm0
    
    # Add to x1[i] and store
    vmovsd  (%rsi), %xmm6
    vaddsd  %xmm0, %xmm6
    vmovsd  %xmm6, (%rsi)

    # Advance pointers for next outer iteration
    addq    $8, %rsi
    # Advance A row pointer by n*8
    movq    %r15, %rcx
    imulq   $8, %rcx
    addq    %rcx, %r16

    incq    %rax
    jmp     .L1_outer

.L1_done:
    # Loop 2: x2 += A^T * y_2
    # for j in 0..n-1:
    #   x2[0..n-1] += y_2[j] * A[j][0..n-1]
    
    # Reset A pointer
    movq    %r14, %r16

    xorl    %eax, %eax      # j = 0
.L2_outer:
    cmpq    %r15, %rax
    jge     .L2_done

    # Load scalar y_2[j]
    vmovsd  (%r13), %xmm0
    
    # Pointers for inner loop
    movq    %r16, %r8       # r8 = A[j]
    movq    %rbx, %rsi      # rsi = x2

    # Vector loop over i
    movq    %r15, %rdx
    shrq    $2, %rdx        # d = n / 4
    
    .L2_inner_vec:
    testq   %rdx, %rdx
    jz      .L2_inner_rem
    
    # Load 4 doubles from A[j]
    vmovapd (%r8), %ymm1
    # Load 4 doubles from x2
    vmovapd (%rsi), %ymm2
    
    # Multiply A[j] by scalar y_2[j] (broadcast from xmm0)
    vmulpd  %xmm0, %ymm1
    # Add to x2: ymm2 = ymm2 + ymm1
    vaddpd  %ymm1, %ymm2
    # Store back
    vmovapd %ymm2, (%rsi)
    
    # Advance pointers
    addq    $32, %r8
    addq    $32, %rsi
    decq    %rdx
    jmp     .L2_inner_vec

    .L2_inner_rem:
    # Handle remainder
    movq    %r15, %rdx
    andq    $3, %rdx        # d = n % 4
    
    .L2_rem_loop:
    testq   %rdx, %rdx
    jz      .L2_end_inner
    
    # Load A[j][i]
    vmovsd  (%r8), %xmm1
    # Multiply by scalar y_2[j]: xmm1 = xmm1 * xmm0
    vmulsd  %xmm0, %xmm1
    # Load x2[i]
    vmovsd  (%rsi), %xmm2
    # Add: xmm2 = xmm2 + xmm1
    vaddsd  %xmm1, %xmm2
    # Store
    vmovsd  %xmm2, (%rsi)
    
    # Advance pointers
    addq    $8, %r8
    addq    $8, %rsi
    decq    %rdx
    jmp     .L2_rem_loop

    .L2_end_inner:
    # Advance A row pointer by n*8
    movq    %r15, %rcx
    imulq   $8, %rcx
    addq    %rcx, %r16
    
    # Advance y_2 pointer
    addq    $8, %r13

    incq    %rax
    jmp     .L2_outer

.L2_done:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
