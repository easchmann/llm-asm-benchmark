    .text
    .globl dot
    .type dot, @function
dot:
    # Arguments:
    #   %rdi = n (long)
    #   %rsi = x (const double *)
    #   %rdx = y (const double *)
    # Return value in %xmm0

    # Save callee-saved registers we might clobber
    # We'll use %rax, %rcx for loop counting, and xmm0 for accumulation
    # We need to preserve %rbx, %rsp (already caller-saved in SysV), etc.
    # Actually, in SysV AMD64, the caller-saved registers are:
    #   rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, xmm0-7
    # Callee-saved: rbx, rbp, r12-r15, xmm15-16 (and stack)
    # 
    # We'll use %rcx as loop counter, %rax for temp
    # We accumulate in %xmm0
    # We need to handle the loop carefully.

    # Let's use a simple loop approach with SSE2/AVX2 vectorization where possible.
    # For simplicity and correctness, let's do a scalar loop first, but optimize with vectors.
    #
    # Strategy: 
    # 1. Vectorize the main part (multiples of 4 doubles, i.e., 32 bytes)
    # 2. Handle the remainder scalarly

    # Save the arguments to local variables on stack to avoid clobbering
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    movq    %rdi, %rbx      # n
    movq    %rsi, %r12      # x
    movq    %rdx, %r13      # y
    
    # Initialize accumulator
    xorps   %xmm0, %xmm0    # sum = 0.0

    # Compute number of 4-double blocks
    # n / 4
    movq    %rbx, %rcx
    shrl    $2, %rcx         # rcx = n / 4

    # Vector loop: process 4 doubles at a time
    # Each iteration: load 32 bytes from x and y, multiply, add to accumulator
    # Use AVX2 if available, but SSE2 is sufficient. Let's use SSE2 for portability,
    # or AVX2 for wider ops. Let's use 256-bit if we want to do 4 doubles (32 bytes).
    # Actually, 4 doubles = 32 bytes = one 256-bit vector.
    
    # We'll use AVX2-style 256-bit loads/mults/adds.
    # But let's just use SSE2 with 128-bit and do 2 doubles per iteration for simplicity,
    # or use 256-bit for 4 doubles.
    
    # Let's use 256-bit (AVX2) for 4 doubles at a time.
    # ymm registers: ymm0-ymm31, all caller-saved in SysV for the first 16? 
    # Actually, in SysV AMD64 ABI, YMM0-15 are caller-saved. YMM16-31 are callee-saved.
    # We'll use ymm0, ymm1, ymm2 as temporaries.
    
    # Wait, if we use AVX2, we need to make sure we don't clobber callee-saved ymm regs.
    # ymm0-15 are caller-saved, so safe to use.
    
    # Vector loop using 256-bit ops
    testq   %rcx, %rcx
    jz      1f               # If n/4 == 0, skip to remainder

2:
    vmovaps %ymm0, %ymm3     # Save ymm0? No, ymm0 is our accumulator... 
    # Actually, let's keep accumulator in ymm0 and use ymm1, ymm2 for loads/mults
    # But we need to add the product to ymm0.
    
    # Load 4 doubles from x
    vmovaps (%r12), %ymm1
    # Load 4 doubles from y
    vmovaps (%r13), %ymm2
    # Multiply
    vmulpd  %ymm1, %ymm2, %ymm1
    # Add to accumulator
    vaddpd  %ymm1, %ymm0, %ymm0
    
    # Advance pointers
    addq    $32, %r12
    addq    $32, %r13
    # Decrement counter
    decq    %rcx
    jnz     2b

1:
    # Handle remainder: n % 4 doubles left
    movq    %rbx, %rcx
    andl    $3, %ecx         # rcx = n % 4 (only need low bits)

    # Scalar loop for remainder
3:
    testl   %ecx, %ecx
    jz      4f
    
    # Load x[i] and y[i], multiply, add to ymm0
    # x and y are aligned to 8 bytes (double), so aligned loads are fine
    movsd   (%r12), %xmm1
    movsd   (%r13), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0     # ymm0 is zero-extended, so this works for low 64 bits
    
    addq    $8, %r12
    addq    $8, %r13
    decl    %ecx
    jmp     3b

4:
    # Convert ymm0 (which holds the sum in the low 64 bits) to the return value
    # The return value should be in xmm0 (or ymm0's low 64 bits)
    # We can just use ymm0 as is; the caller reads xmm0
    
    # Clean up
    popq    %rbx
    popq    %rbp
    ret

    .size dot, .-dot
