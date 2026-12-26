    .text
    .globl popcount
    .type popcount, @function

popcount:
    # System V x86-64 calling convention:
    #   %rdi = n
    #   %rsi = a (const unsigned long *)
    #   %rdx = counts (long *)
    
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # %rdi = n
    # %rsi = a
    # %rdx = counts
    
    # We'll process elements. Let's use a simple loop.
    # For each element, we need to count the number of set bits.
    
    # Let's use a loop that processes one element at a time for clarity,
    # or we can use SIMD to process multiple elements at once.
    # Since AVX2 is allowed, let's use it for efficiency.
    
    # With AVX2, we can use _popcnt on 64-bit integers via SSE/AVX instructions?
    # Actually, AVX2 doesn't have a direct vectorized popcount for 64-bit integers.
    # We can use the pshufb trick or use scalar popcnt for each element.
    
    # Let's think: we have 64-bit integers. We can use the following approach:
    # For each 64-bit value, we can count the bits using a series of shifts and adds,
    # or we can use the CPU's popcnt instruction if available.
    
    # Since we need to be compatible with x86-64 Linux and may or may not have popcnt,
    # let's use a portable method. But actually, popcnt is available on most modern CPUs.
    # However, to be safe, let's use a software implementation or check.
    
    # Actually, let's just use a simple loop with scalar operations.
    # For each element in a, compute popcount and store in counts.
    
    # Let's use %r12 as the loop counter (remaining elements)
    # %r13 as pointer to current element in a
    # %r14 as pointer to current element in counts
    
    movq    %rsi, %r13       # r13 = a
    movq    %rdx, %r14       # r14 = counts
    movq    %rdi, %r12       # r12 = n (loop counter)
    
    # Loop: for each element
.Lloop_start:
    testq   %r12, %r12
    jz      .Lloop_end
    
    # Load the 64-bit value from a
    movq    (%r13), %rax
    
    # Count the number of set bits in %rax
    # We'll use a simple popcount algorithm
    # Method: use successive shifts and adds
    
    # Let's use the standard popcount algorithm:
    # count = x
    # count = (count & 0x5555555555555555) + ((count >> 1) & 0x5555555555555555)
    # count = (count & 0x3333333333333333) + ((count >> 2) & 0x3333333333333333)
    # count = (count & 0x0F0F0F0F0F0F0F0F) + ((count >> 4) & 0x0F0F0F0F0F0F0F0F)
    # count = (count & 0x00FF00FF00FF00FF) + ((count >> 8) & 0x00FF00FF00FF00FF)
    # count = (count & 0x0000FFFF0000FFFF) + ((count >> 16) & 0x0000FFFF0000FFFF)
    # count = (count & 0x00000000FFFFFFFF) + ((count >> 32) & 0x00000000FFFFFFFF)
    
    movq    %rax, %rcx
    # Now %rcx holds the value to count
    
    # Step 1
    movq    %rcx, %rdx_tmp    # We'll use %rdx_tmp as temp, but we need to be careful with register usage
    # Actually, let's use a different approach. Let me restructure.
    
    # Let me restart with cleaner register usage.
    # I'll use %rax for the loaded value and compute popcount step by step.
    
    # Actually, let me just use a cleaner approach:
    # Load the value and use a helper sequence.
    
    # Let me rewrite this more carefully.
    
    # First, let me save the original registers I need.
    # I'll use %rax, %rcx, %rdx for the popcount computation, then restore.
    
    # But wait, %rdx is used for the counts pointer. Let me use different registers.
    
    # Let me restart the whole thing more carefully.
    
    # Actually, let me just write it out properly:
    
.Lloop_body_start:
    # %r13 points to current a element
    # %r14 points to current counts element
    
    movq    (%r13), %rax      # Load the 64-bit value
    
    # Compute popcount of %rax into %rax
    # Using the standard algorithm
    
    # We'll use %rcx as a temporary
    movq    %rax, %rcx
    
    # Step 1: count pairs
    movq    $0x5555555555555555, %rdx
    andq    %rdx, %rcx
    movq    %rax, %r8
    shrq    $1, %r8
    andq    $0x5555555555555555, %r8
    addq    %r8, %rcx
    
    # Step 2: count groups of 4
    movq    $0x3333333333333333, %r8
    movq    %rcx, %r9
    andq    %r8, %r9
    shrq    $2, %rcx
    andq    %r8, %rcx
    addq    %r9, %rcx
    
    # Step 3: count groups of 8
    movq    $0x0F0F0F0F0F0F0F0F, %r8
    movq    %rcx, %r9
    andq    %r8, %r9
    shrq    $4, %rcx
    andq    %r8, %rcx
    addq    %r9, %rcx
    
    # Step 4: count groups of 16
    movq    $0x00FF00FF00FF00FF, %r8
    movq    %rcx, %r9
    andq    %r8, %r9
    shrq    $8, %rcx
    andq    %r8, %rcx
    addq    %r9, %rcx
    
    # Step 5: count groups of 32
    movq    $0x0000FFFF0000FFFF, %r8
    movq    %rcx, %r9
    andq    %r8, %r9
    shrq    $16, %rcx
    andq    %r8, %rcx
    addq    %r9, %rcx
    
    # Step 6: final count
    movq    $0x00000000FFFFFFFF, %r8
    movq    %rcx, %r9
    andq    %r8, %r9
    shrq    $32, %rcx
    andq    %r8, %rcx
    addq    %r9, %rcx
    
    # Now %rcx has the popcount
    # Store it in counts
    movq    %rcx, (%r14)
    
    # Advance pointers
    addq    $8, %r13
    addq    $8, %r14
    decq    %r12
    
    jmp     .Lloop_start
    
.Lloop_end:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size popcount, .-popcount
