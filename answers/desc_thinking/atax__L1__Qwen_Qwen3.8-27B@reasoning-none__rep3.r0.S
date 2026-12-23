    .text
    .globl atax
    .type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# Arguments (System V ABI):
#   %rdi = m
#   %rsi = n
#   %rdx = A
#   %rcx = x
#   %r8  = y
#   %r9  = tmp
#
# Strategy:
#   1. Zero out y[0..n-1]
#   2. For each row i in 0..m-1:
#        Compute dot product: t = sum_j A[i*n+j] * x[j]  -> tmp[i]
#        For each j in 0..n-1:
#            y[j] += A[i*n+j] * t
#
# We can use vectorization for the inner loops.
# Let's use YMM registers (256-bit) which hold 4 doubles.
# AVX2 is allowed.

atax:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Save non-volatile XMM/YMM registers if we use them
    # Actually, per System V ABI, YMM0-15 are caller-saved.
    # We don't need to save them unless we want to preserve them for the caller?
    # Wait, in System V ABI on x86-64 Linux:
    # XMM0-15 are caller-saved (scratch). We don't need to save/restore them.
    # Let's verify: yes, XMM0-15 are caller-saved.
    
    # %rdi = m
    # %rsi = n
    # %rdx = A
    # %rcx = x
    # %r8  = y
    # %r9  = tmp
    
    movq    %rdi, %r14      # r14 = m
    movq    %rsi, %r15      # r15 = n
    movq    %rdx, %rbx      # rbx = A
    movq    %rcx, %r12      # r12 = x
    movq    %r8, %r13       # r13 = y
    # r9 = tmp (keep in r9)
    
    # Step 1: Zero out y[0..n-1]
    # y is at %r13, n is at %r15
    # Use ypxor to zero out YMM, then store
    # We need to zero n doubles. n is in bytes: n*8
    # Let's loop over n in chunks of 4 (16 bytes)
    
    testq   %r15, %r15
    je      .L_y_zero_done
    
    # Zero out y
    movq    $0, %r11
    .L_y_zero_loop:
        cmpq  %r15, %r11
        jge   .L_y_zero_done
        
        # Load 4 doubles at a time if possible
        # Actually, let's just use a simple loop with scalar or vector store
        # For efficiency, let's use vector store of zeros
        
        # Create a zero YMM
        vpxor %ymm0, %ymm0, %ymm0
        
        # We can store up to 4 doubles at a time
        # Check if we have at least 4 left
        movq  %r11, %r10
        addq  $3, %r10
        cmpq  %r15, %r10
        jb    .L_y_zero_scalar  # If fewer than 4 left, do scalar
        
        # Store 4 zero doubles
        vmovaps %ymm0, (%r13, %r11, 8)
        addq  $4, %r11
        jmp   .L_y_zero_loop
    
    .L_y_zero_scalar:
        # Do scalar zero stores for remaining
        vmovsd  %xmm0, (%r13, %r11, 8)
        incq    %r11
        cmpq    %r15, %r11
        jl      .L_y_zero_scalar
    
    .L_y_zero_done:
    
    # Step 2: Main loop over rows i
    # i is in a register, let's use %r11 for i
    movq    $0, %r11
    
    .L_row_loop:
        cmpq  %r14, %r11
        jge   .L_done
        
        # i is at %r11
        # Compute dot product for row i: t = sum_j A[i*n+j] * x[j]
        # A row i starts at A + i*n
        # x starts at x
        
        movq  %r11, %r10
        imulq %r15, %r10          # r10 = i * n
        leaq  (%rbx, %r10, 8), %r10  # r10 = &A[i*n]
        
        # Compute dot product
        # Initialize YMM registers for partial sums
        vpxor %ymm0, %ymm0, %ymm0
        vpxor %ymm1, %ymm1, %ymm1
        vpxor %ymm2, %ymm2, %ymm2
        vpxor %ymm3, %ymm3, %ymm3
        
        # Loop over j in chunks of 4
        movq  $0, %r12            # j offset in doubles
        movq  %r15, %r13          # n (we'll use r13 temporarily, but we saved y in r13... 
        # Oops, we used r13 for y. Let me re-check.
        # We have: r14=m, r15=n, rbx=A, r12=x, r13=y, r9=tmp
        # So I can't use r13 as a scratch for n. Let me use a different register.
        # Let me reload n into a scratch register.
        
        # Actually, let me re-allocate registers:
        # We'll use %rax as a scratch for n inside the inner loop
        
        # Let me redo this with clearer register usage.
        # Let me restart the register assignment for the inner computation.
        
        # Current state:
        # r14 = m, r15 = n, rbx = A, r12 = x, r13 = y, r9 = tmp
        # r10 = &A[i*n]
        # r11 = i
        
        # Inner loop for dot product:
        # j from 0 to n-1, step by 4 where possible
        
        # Use %rax as j counter
        movq  $0, %rax            # j
        
        # Number of full groups of 4
        movq  %r15, %rcx
        shrq  $2, %rcx            # rcx = n/4 (full groups)
        
        # Pointer to current A element and x element
        leaq  (%rbx, %r10, 8), %r10  # Already done above, r10 = &A[i*n]
        movq  %r12, %rcx           # Wait, rcx = x? No, rcx was used for n/4.
        # Let me use different registers.
        
        # Let me be more careful:
        # r10 = &A[i*n]
        # r12 = x
        # %rax = j (in units of 4 doubles for the vector part)
        
        # Full groups of 4
        movq  %r15, %rdx
        shrq  $2, %rdx            # rdx = n/4
        
        # Pointer for A row and x
        movq  %r10, %rcx          # rcx = &A[i*n] (current)
        movq  %r12, %r8           # r8 = x (current)
        # But r8 was y! We saved y in r13. So r8 is free.
        
        .L_dot_vec:
            testq %rdx, %rdx
            je    .L_dot_vec_done
            
            # Load 4 A values and 4 x values
            vmovupd (%rcx), %ymm4
            vmovupd (%r8), %ymm5
            
            # Multiply and accumulate
            vmulpd  %ymm5, %ymm4, %ymm4
            vaddpd  %ymm4, %ymm0, %ymm0
            
            # Use multiple accumulators for ILP
            vmovupd (%rcx, $32), %ymm6
            vmovupd (%r8, $32), %ymm7
            vmulpd  %ymm7, %ymm6, %ymm6
            vaddpd  %ymm6, %ymm1, %ymm1
            
            vmovupd (%rcx, $64), %ymm8
            vmovupd (%r8, $64), %ymm9
            vmulpd  %ymm9, %ymm8, %ymm8
            vaddpd  %ymm8, %ymm2, %ymm2
            
            vmovupd (%rcx, $96), %ymm10
            vmovupd (%r8, $96), %ymm11
            vmulpd  %ymm11, %ymm10, %ymm10
            vaddpd  %ymm10, %ymm3, %ymm3
            
            addq  $128, %rcx      # 4 doubles = 32 bytes each, 4*32=128
            addq  $128, %r8
            decq  %rdx
            jmp   .L_dot_vec
        
        .L_dot_vec_done:
        # Add up the 4 accumulators
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        
        # Handle remaining elements (n % 4)
        # Remaining count
        movq  %r15, %rax
        andq  $3, %rax            # rax = n % 4
        
        # Current position in A row and x
        # We've processed (n/4)*4 = n - (n%4) elements
        # So current index = n - (n%4)
        # A pointer: r10 was original, rcx is current
        # x pointer: r12 was original, r8 is current
        
        # But we need to handle the tail
        # Current j = (n/4)*4
        # We need to process rax more elements
        
        # Store current accumulators to temp storage? 
        # Actually, let's just continue with scalar for the tail.
        # The current value in ymm0 is the sum so far (as a vector of 4)
        # But we need the scalar sum.
        
        # Let me rethink. The tail handling is tricky with multiple accumulators.
        # Let me simplify: just do the whole dot product in a simpler way.
        
        # Actually, let me just accumulate into a single YMM and handle tail separately.
        
        # This is getting complex. Let me restart with a cleaner approach.
        
        jmp   .L_skip_recompute   # Skip the old computation
        
    .L_skip_recompute:
        # Let me just re-do this section cleanly.
        # I'll start fresh for the row processing.
        
        # At this point we have:
        # r14 = m, r15 = n, rbx = A, r12 = x, r13 = y, r9 = tmp
        # r11 = i (current row)
        
        # Compute row pointer
        movq  %r11, %rax
        imulq %r15, %rax
        leaq  (%rbx, %rax, 8), %rax    # rax = &A[i*n]
        
        # Compute dot product: t = sum_j A[i*n+j] * x[j]
        # Initialize accumulators
        vpxor %ymm0, %ymm0, %ymm0
        vpxor %ymm1, %ymm1, %ymm1
        
        # Process in groups of 4
        movq  %r15, %rcx
        shrq  $2, %rcx                # rcx = number of full groups of 4
        
        movq  %rax, %rdx              # rdx = &A[i*n]
        movq  %r12, %r8               # r8 = x
        
        .L_dot_inner:
            testq %rcx, %rcx
            je    .L_dot_inner_done
            
            vmovupd (%rdx), %ymm2
            vmovupd (%r8), %ymm3
            vmulpd  %ymm3, %ymm2, %ymm2
            vaddpd  %ymm2, %ymm0, %ymm0
            
            vmovupd (%rdx, $32), %ymm4
            vmovupd (%r8, $32), %ymm5
            vmulpd  %ymm5, %ymm4, %ymm4
            vaddpd  %ymm4, %ymm1, %ymm1
            
            addq  $32, %rdx
            addq  $32, %r8
            decq  %rcx
            jmp   .L_dot_inner
        
        .L_dot_inner_done:
        # Add accumulators
        vaddpd  %ymm1, %ymm0, %ymm0
        
        # Handle tail (n % 4 elements)
        movq  %r15, %rax
        andq  $3, %rax                # rax = n % 4
        
        # Current rdx points to A[i*n + (n/4)*4]
        # Current r8 points to x[(n/4)*4]
        
        .L_dot_tail:
            testq %rax, %rax
            je    .L_dot_tail_done
            
            # Load one element
            vmovsd  (%rdx), %xmm2
            vmovsd  (%r8), %xmm3
            vmulsd  %xmm3, %xmm2, %xmm2
            vaddsd  %xmm2, %xmm0, %xmm0
            
            addq  $8, %rdx
            addq  $8, %r8
            decq  %rax
            jmp   .L_dot_tail
        
        .L_dot_tail_done:
        # Now ymm0 has 4 partial sums. Horizontal sum.
        # Move to XMM for horizontal sum
        vmovd   %ymm0, %xmm0          # Low 64 bits of ymm0
        # We need to add all 4 doubles in ymm0
        
        # Shuffle to get the sum
        # ymm0 = [s0, s1, s2, s3]
        # We want s0+s1+s2+s3
        
        # Use vextractf128 or vpshufd
        vmovdqu %ymm0, 0(%rsp)         # Store to stack
        vmovdqu %ymm0, 16(%rsp)
        
        # Load back and shuffle
        vmovups 0(%rsp), %xmm0
        vmovups 16(%rsp), %xmm1
        
        # Actually, let me just do it element-wise from the stored values
        vmovsd  0(%rsp), %xmm0         # s0
        vmovsd  8(%rsp), %xmm1         # s1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  16(%rsp), %xmm1
        vmovsd  24(%rsp), %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        
        # xmm0 now has the scalar sum t
        # Store to tmp[i]
        vmovsd  %xmm0, (%r9, %r11, 8)  # tmp[i] = t
        
        # Now update y: for each j, y[j] += A[i][j] * t
        # t is in xmm0
        # We need to multiply each A[i][j] by t and add to y[j]
        
        # Reload A row pointer
        movq  %r11, %rax
        imulq %r15, %rax
        leaq  (%rbx, %rax, 8), %rax    # rax = &A[i*n]
        
        # Loop over j in chunks of 4
        movq  %r15, %rcx
        shrq  $2, %rcx                # rcx = n/4
        
        movq  %rax, %rdx              # rdx = &A[i*n]
        movq  %r13, %r8               # r8 = y
        
        # Broadcast t to YMM
        vbroadcastsd 0(%rsp), %ymm2   # Wait, t is in xmm0, not on stack
        # Let me store t to stack first, or just use it directly
        
        # Actually, t is in xmm0. Let me broadcast it.
        # vbroadcastsd takes a memory operand in AVX2? 
        # vbroadcastsd xmm, mem64
        # For YMM: vbroadcastsd ymm, mem64
        # We need t in memory. Let's store it.
        vmovsd  %xmm0, 0(%rsp)
        vbroadcastsd 0(%rsp), %ymm2
        
        .L_y_update_vec:
            testq %rcx, %rcx
            je    .L_y_update_vec_done
            
            vmovupd (%rdx), %ymm3
            vmulpd  %ymm3, %ymm2, %ymm3
            vmovupd (%r8), %ymm4
            vaddpd  %ymm4, %ymm3, %ymm3
            vmovupd %ymm3, (%r8)
            
            addq  $32, %rdx
            addq  $32, %r8
            decq  %rcx
            jmp   .L_y_update_vec
        
        .L_y_update_vec_done:
        # Handle tail
        movq  %r15, %rax
        andq  $3, %rax                # rax = n % 4
        
        .L_y_update_tail:
            testq %rax, %rax
            je    .L_y_update_tail_done
            
            vmovsd  (%rdx), %xmm3
            vmulsd  %xmm0, %xmm3, %xmm3
            vmovsd  (%r8), %xmm4
            vaddsd  %xmm4, %xmm3, %xmm3
            vmovsd  %xmm3, (%r8)
            
            addq  $8, %rdx
            addq  $8, %r8
            decq  %rax
            jmp   .L_y_update_tail
        
        .L_y_update_tail_done:
        # Next row
        incq  %r11
        jmp   .L_row_loop
    
    .L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size atax, .-atax
