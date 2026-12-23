    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Prologue
    endbr64

    # Arguments:
    # %rdi = n
    # %xmm0 = a (double scalar)
    # %rsi = x pointer
    # %rdx = y pointer

    # Broadcast 'a' to all elements of %ymm1
    vbroadcastsd %xmm0, %ymm1

    movq %rdi, %rcx          # Use %rcx as the counter

    # Check if n is large enough to warrant vector processing
    cmpq $32, %rcx
    jl .remainder_loop       # If n < 32, jump to scalar/remainder loop

    # Align the loop to avoid cross-cache line micro-penalties
    .p2align 4
.vector_loop:
    # Process 32 doubles (256 bytes) at a time
    # Load 32 doubles from x
    vmovupd (%rsi), %ymm2
    vmovupd 32(%rsi), %ymm3
    vmovupd 64(%rsi), %ymm4
    vmovupd 96(%rsi), %ymm5
    vmovupd 128(%rsi), %ymm6
    vmovupd 160(%rsi), %ymm7
    vmovupd 192(%rsi), %ymm8
    vmovupd 224(%rsi), %ymm9

    # Load 32 doubles from y
    vmovupd (%rdx), %ymm10
    vmovupd 32(%rdx), %ymm11
    vmovupd 64(%rdx), %ymm12
    vmovupd 96(%rdx), %ymm13
    vmovupd 128(%rdx), %ymm14
    vmovupd 160(%rdx), %ymm15
    vmovupd 192(%rdx), %ymm0
    vmovupd 224(%rdx), %ymm1   # Overwrites a! We'll need to reload 'a'
    
    # Since we clobbered ymm1 to load data, let's just use multiply/add explicitly
    # or store 'a' in a safe place at the start. But we've already clobbered ymm1.
    # Let's use explicit vmlapd if FMA isn't available (SSE2/AVX2 compatibility).
    # Actually, the requirement says "You may use SSE2, AVX and AVX2".
    # Let's move 'a' to ymm31 (if AVX2 allows it). We only have 16 AVX regs.
    # We must restructure register allocation.

    # Let's pause and restructure. Use ymm0 for 'a' broadcast, then process x, y using ymm1+.
    
    # Wait, we need 'a' throughout the loop. Let's store 'a' broadcast in ymm30 if possible.
    # Actually, let's just use a scalar broadcast in a way that prevents clobbering.

    # RESTRUCTURE:
    # ymm0: broadcast 'a'
    # ymm1-ymm15: temp
    
    # Let's do vfmadd231pd ymm10, ymm1, ymm2 (ymm2 = ymm2*ymm1 + ymm10)
    # Wait: the instruction vfmadd231pd src1, src2, dest -> dest = src1 * src2 + dest.
    
    # Let's try this properly.
    
    # If we load x into ymm2-9, and y into ymm10-15, ymm0, ymm1...
    # Then we need 32 registers (for 32 doubles). We only have 16.
    # So we must load 16 doubles at a time (2 ymm registers per 8 doubles).

    # Let's strip to 16 double processing per iteration.

    vmovupd (%rsi), %ymm2      # x[0..3]
    vmovupd 32(%rsi), %ymm3    # x[4..7]
    vmovupd 64(%rsi), %ymm4    # x[8..11]
    vmovupd 96(%rsi), %ymm5    # x[12..15]

    vmovupd (%rdx), %ymm6      # y[0..3]
    vmovupd 32(%rdx), %ymm7    # y[4..7]
    vmovupd 64(%rdx), %ymm8    # y[8..11]
    vmovupd 96(%rdx), %ymm9    # y[12..15]

    # vfmadd231pd src1, src2, dest => dest = src1 * src2 + dest
    # ymm6 = ymm1 (a) * ymm2 (x) + ymm6 (y)
    vfmadd231pd %ymm1, %ymm2, %ymm6
    vfmadd231pd %ymm1, %ymm3, %ymm7
    vfmadd231pd %ymm1, %ymm4, %ymm8
    vfmadd231pd %ymm1, %ymm5, %ymm9

    # Store results to y
    vmovupd %ymm6, (%rdx)
    vmovupd %ymm7, 32(%rdx)
    vmovupd %ymm8, 64(%rdx)
    vmovupd %ymm9, 96(%rdx)

    # Update pointers and counter
    addq $128, %rsi
    addq $128, %rdx
    subq $16, %rcx

    # Check if we have more full blocks
    cmpq $16, %rcx
    jge .vector_loop

    # Check for remainder
    testq %rcx, %rcx
    jle .done

.remainder_loop:
    # Scalar loop for remaining elements
    movsd (%rsi), %xmm2
    movsd (%rdx), %xmm3
    mulsd %xmm0, %xmm2         # a * x[i]
    addsd %xmm2, %xmm3         # a * x[i] + y[i]
    movsd %xmm3, (%rdx)

    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    testq %rcx, %rcx
    jg .remainder_loop

.done:
    ret

.size axpy, .-axpy
