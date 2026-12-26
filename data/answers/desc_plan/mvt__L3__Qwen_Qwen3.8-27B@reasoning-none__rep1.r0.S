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
    pushq   %r16
    pushq   %r17
    pushq   %r18
    pushq   %r19

    # Move input arguments to callee-saved registers
    # rdi = n
    movq    %rdi, %r15
    # rsi = x1
    # rdx = x2
    movq    %rdx, %rbx
    # rcx = y_1
    movq    %rcx, %r12
    # r8 = y_2
    movq    %r8, %r13
    # r9 = A
    movq    %r9, %r14

    # Set up pointers for Loop 1
    # rsi will be the running pointer for x1
    # r14 is A base, we need a running pointer for A rows
    # Let's use r16 as the running pointer for A in Loop 1
    movq    %r14, %r16

    # Loop 1: x1 += A * y_1
    # for i in 0..n-1:
    #   x1[i] += sum_{j=0}^{n-1} A[i][j] * y_1[j]
    
    xorl    %eax, %eax      # i = 0
.L1_outer:
    cmpq    %r15, %rax
    jge     .L1_done

    # Initialize accumulator for this row
    # We will use ymm0 for vector accumulation
    # and a scalar remainder accumulator
    vmovapd %xmm0, %xmm0    # zero out xmm0? No, vfmadd will use ymm0. Let's zero ymm0.
    # Actually, we need to zero the vector accumulator.
    # vmovddup or just xor is not valid for ymm in all contexts, use vmovapd from mem or vpxor.
    vpxorq  %xmm1, %xmm1, %xmm1  # zero xmm1 (used as temp?) No, let's use a dedicated register.
    # Let's use ymm0 for accumulation.
    vpxorq  %ymm0, %ymm0, %ymm0  # zero ymm0

    # Compute n % 4 and n / 4
    # r15 = n
    # We can compute the number of vector iterations
    movq    %r15, %rcx
    # rcx = n
    # We want to iterate n/4 times in the vector loop
    # But we also need to handle the remainder.
    # Let's just loop j from 0 to n, checking for vector chunks.
    # A simpler approach for the inner loop:
    # Compute base addresses for this row.
    # A_row = r16
    # y_1 = r12
    # x1_i = rsi (points to x1[i])
    
    # Vector loop over j
    # Count of elements = r15
    movq    %r15, %rdx      # j counter (total)
    # We will process 4 at a time
    # Shift right 2 to get n/4
    movq    %r15, %rdx
    shrq    $2, %rdx         # d = n / 4
    
    # Pointers for inner loop
    # r8 = pointer to A[i] current position
    movq    %r16, %r8
    # r11 = pointer to y_1 current position
    movq    %r12, %r11
    
    .L1_inner_vec:
    testq   %rdx, %rdx
    jz      .L1_inner_rem
    
    # Load 4 doubles from A
    vmovapd %ymm1, (%r8)
    # Load 4 doubles from y_1
    vmovapd %ymm2, (%r11)
    # FMA: ymm0 += ymm1 * ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    
    # Advance pointers
    addq    $32, %r8
    addq    $32, %r11
    decq    %rdx
    jmp     .L1_inner_vec

    .L1_inner_rem:
    # Handle remainder (n % 4 elements)
    # Number of remaining elements = n - (n/4)*4
    movq    %r15, %rdx
    andq    $3, %rdx         # d = n % 4
    
    # Scalar accumulator for remainder
    # We can just add them to ymm0? No, they are scalar.
    # Let's accumulate into a scalar register, say xmm3? 
    # Or just do scalar FMAs into a scalar part of ymm0? 
    # Easier: keep a separate scalar accumulator.
    # But we already have ymm0 with the vector sum.
    # Let's accumulate the remainder into xmm4 (scalar).
    vmovsd  %xmm4, %xmm4    # zero xmm4? vmovsd src, dst. 
    # Actually, initialize scalar accumulator to 0.
    # Use a temporary register, e.g., xmm5.
    vpxorq  %xmm5, %xmm5, %xmm5  # zero xmm5

    .L1_rem_loop:
    testq   %rdx, %rdx
    jz      .L1_end_inner
    
    # Load A[i][j]
    vmovsd  %xmm6, (%r8)
    # Load y_1[j]
    vmovsd  %xmm7, (%r11)
    # Multiply and add to accumulator
    vfmadd231sd %xmm6, %xmm7, %xmm5
    
    # Advance pointers
    addq    $8, %r8
    addq    $8, %r11
    decq    %rdx
    jmp     .L1_rem_loop

    .L1_end_inner:
    # Now we have vector sum in ymm0 and scalar sum in xmm5.
    # Reduce ymm0 to a scalar.
    # ymm0 contains 4 doubles: d0, d1, d2, d3.
    # We need d0+d1+d2+d3.
    # Move high 128 bits to xmm1
    vextractf128 %xmm1, %ymm0, 1
    # Now xmm0 has d0, d1. xmm1 has d2, d3.
    # Add them: xmm0 = d0+d2, d1+d3
    vaddpd  %xmm1, %xmm0
    # Now xmm0 has [d0+d2, d1+d3].
    # Permute to add them: 
    # vshufpd with 0x1: swaps lanes? 
    # 0x1 is 0001b: lane 0 from lane 1, lane 1 from lane 0.
    # So xmm1 = [d1+d3, d0+d2]
    vshufpd $0x1, %xmm0, %xmm1
    # Add: xmm0 = [(d0+d2)+(d1+d3), ...]
    vaddpd  %xmm1, %xmm0
    # Now xmm0[0] is the sum of the 4 elements.
    
    # Add the scalar remainder sum (xmm5)
    vaddsd  %xmm5, %xmm0
    
    # Add to x1[i]
    vmovsd  %xmm6, (%rsi)
    vaddsd  %xmm0, %xmm6
    vmovsd  %xmm6, (%rsi)

    # Advance pointers for next outer iteration
    # x1 pointer advances by 8
    addq    $8, %rsi
    # A row pointer advances by n*8
    # r16 = current A row start
    # Need to add n*8
    # n is in r15
    # leaq or imul?
    # Since n is variable, we can use a running offset or multiply.
    # movq %r15, %rax; imulq $8, %rax; addq %rax, %r16
    # But rax is used for outer loop counter? No, rax holds i. 
    # We can use a scratch register.
    movq    %r15, %rcx
    imulq   $8, %rcx
    addq    %rcx, %r16

    incq    %rax
    jmp     .L1_outer

.L1_done:
    # Loop 2: x2 += A^T * y_2
    # for j in 0..n-1:
    #   for i in 0..n-1:
    #     x2[i] += A[j][i] * y_2[j]
    # Interchanged form:
    # for j in 0..n-1:
    #   scalar = y_2[j]
    #   x2[0..n-1] += scalar * A[j][0..n-1]
    
    # Reset pointers
    # r16 = A base again
    movq    %r14, %r16
    # rsi was x1, now we need x2 base. x2 is in rbx.
    # Let's use rsi as the running pointer for x2 in the inner loop? 
    # No, in the inner loop we reset the x2 pointer for each j.
    # Let's use rsi for the x2 pointer in the inner vector loop.
    # r13 = y_2 base.
    
    xorl    %eax, %eax      # j = 0
.L2_outer:
    cmpq    %r15, %rax
    jge     .L2_done

    # Load scalar y_2[j]
    vmovsd  %xmm0, (%r13)
    
    # Pointers for inner loop
    # A row j starts at r16
    # x2 starts at rbx
    movq    %rbx, %rsi      # x2 pointer
    
    # Inner loop over i
    # Vectorized over i
    movq    %r15, %rdx      # d = n
    shrq    $2, %rdx        # d = n / 4
    
    # Pointers for inner vector loop
    movq    %r16, %r8       # A pointer
    # rsi is x2 pointer
    
    .L2_inner_vec:
    testq   %rdx, %rdx
    jz      .L2_inner_rem
    
    # Load 4 doubles from A[j]
    vmovapd %ymm1, (%r8)
    # Load 4 doubles from x2
    vmovapd %ymm2, (%rsi)
    
    # Multiply A[j] by scalar y_2[j]
    # ymm1 = ymm1 * xmm0 (broadcast)
    vfmul231pd %xmm0, %ymm1, %ymm1
    
    # Add to x2
    vaddpd  %ymm1, %ymm2
    
    # Store back to x2
    vmovapd %ymm2, (%rsi)
    
    # Advance pointers
    addq    $32, %r8
    addq    $32, %rsi
    decq    %rdx
    jmp     .L2_inner_vec

    .L2_inner_rem:
    # Handle remainder (n % 4 elements)
    movq    %r15, %rdx
    andq    $3, %rdx        # d = n % 4
    
    .L2_rem_loop:
    testq   %rdx, %rdx
    jz      .L2_end_inner
    
    # Load A[j][i]
    vmovsd  %xmm1, (%r8)
    # Multiply by scalar y_2[j]
    vmulpd  %xmm1, %xmm0    # xmm0 is the scalar broadcast? 
    # Wait, vfmul231pd uses the 128-bit part for broadcast in 128-bit op?
    # For scalar sd:
    vmovsd  %xmm1, (%r8)    # A[j][i]
    vfmul231sd %xmm1, %xmm0, %xmm1  # xmm1 = A[j][i] * y_2[j]
    
    # Load x2[i]
    vmovsd  %xmm2, (%rsi)
    # Add
    vaddsd  %xmm1, %xmm2
    # Store
    vmovsd  %xmm2, (%rsi)
    
    # Advance pointers
    addq    $8, %r8
    addq    $8, %rsi
    decq    %rdx
    jmp     .L2_rem_loop

    .L2_end_inner:
    # Advance A row pointer
    movq    %r15, %rcx
    imulq   $8, %rcx
    addq    %rcx, %r16
    
    # Advance y_2 pointer
    addq    $8, %r13

    incq    %rax
    jmp     .L2_outer

.L2_done:
    # Restore registers
    popq    %r19
    popq    %r18
    popq    %r17
    popq    %r16
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
