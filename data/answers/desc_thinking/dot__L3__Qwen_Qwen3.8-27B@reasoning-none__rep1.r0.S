    .file   "dot.S"
    .globl  dot
    .type   dot, @function

dot:
    # System V x86-64 calling convention:
    #   %rdi = n
    #   %rsi = x
    #   %rdx = y
    #   return in %xmm0

    # Check if n == 0 (though problem says n >= 1, be safe)
    # Actually problem says n is at least 1, so we can skip this check.
    # But let's handle it anyway for correctness.

    # Load n
    mov     %rdi, %r8      # r8 = n
    # If n == 0, return 0.0
    test    %r8, %r8
    jz      .Lreturn_zero

    # Initialize accumulator
    xorps   %xmm0, %xmm0   # xmm0 = 0.0

    # Main loop: process 4 doubles at a time using AVX2
    # Each iteration processes 4 elements (32 bytes)
    
    # We'll use a loop that handles the main part with AVX2 (4 doubles per iteration)
    # Then handle the remainder.

    # Since n can be any value, let's do:
    # 1. Process full groups of 4
    # 2. Handle the remaining 1-3 elements

    # Let's save the pointers
    mov     %rsi, %r9      # r9 = x pointer
    mov     %rdx, %r10     # r10 = y pointer

    # Main loop for 4 elements at a time
    # We need to be careful with AVX: we should use aligned or unaligned loads
    # For simplicity, use unaligned loads (vmovupd) since we don't know alignment

    # Process in chunks of 4
    # r8 = remaining count
    # r9 = x pointer
    # r10 = y pointer

    # We'll use a loop that processes 4 at a time while count >= 4
    # Then handle the rest

    # First, let's align to process 4 at a time
    # Actually, let's just loop through 4 at a time

    # Use %xmm1, %xmm2, %xmm3 as temporaries, and we need an accumulator
    # Let's use multiple accumulators to avoid dependency chains
    # Actually, for simplicity and correctness, let's use one accumulator but with unrolled loop

    # Let me restructure: use 4 accumulators for ILP
    # Or simpler: just use one accumulator with the main loop

    # Let me do a simple but correct implementation:
    # Loop processing 4 elements at a time with AVX2
    # Then scalar for the remainder

    # Initialize 4 accumulators? No, let's just use one for simplicity.
    # Actually, let's use one accumulator %xmm0.

    # Main loop: process 4 doubles at a time
    # We need at least 4 elements remaining
    mov     $4, %r11
    div     %r11, %r8      # r8 = n / 4 (quotient), we lose the remainder
    mov     %r8, %rcx      # rcx = number of 4-element groups
    lea     (%r8, %r8, 4), %r8  # r8 = n - (n/4)*4 = n % 4 (remainder)
    
    # Hmm, let me recalculate. 
    # n / 4 gives quotient q, remainder r = n - q*4
    # So q = n / 4, r = n % 4
    # Let me redo:
    
    # Actually, let me just use a simpler approach:
    # While remaining >= 4, process 4 at a time
    # Then process remaining 1-3 scalars

    # Let me restart with a cleaner approach

    # Reload values
    mov     %rdi, %r8      # r8 = n
    mov     %rsi, %r9      # r9 = x
    mov     %rdx, %r10     # r10 = y

    # Check for 0
    test    %r8, %r8
    jz      .Lreturn_zero

    # Initialize accumulator
    xorps   %xmm0, %xmm0

    # Main loop for 4 at a time
    # We'll check if we have at least 4 elements
    # Use a loop

    # Let's just do a simple while loop
    # Since n is arbitrary, let's process 4 at a time when possible

    # Align: we just use unaligned AVX loads
    # Loop: while n >= 4
    #   load 4 doubles from x, 4 from y
    #   multiply and accumulate
    #   x += 4, y += 4, n -= 4

    # Then handle n = 0,1,2,3

    # Let's use a loop structure

    # Since we can't easily do a while loop with conditional AVX, let me think...
    # We can compute how many full groups of 4 we have, then the remainder.

    # n_groups = n / 4
    # n_rem = n % 4

    # Compute n/4 and n%4
    # For unsigned: q = n >> 2, r = n & 3

    shr     %r8, 2         # r8 = n / 4
    mov     %r8, %rcx      # rcx = n / 4 (number of 4-groups)
    
    # Restore n to get remainder
    # We need original n for remainder. Let's recompute.
    # Original n was in %rdi. Let's use it.
    mov     %rdi, %r8
    and     $3, %r8        # r8 = n % 4 (remainder)

    # Now rcx = n/4, r8 = n%4
    # Process rcx groups of 4
    test    %rcx, %rcx
    jz      .Lhandle_rem

    # Loop for 4 groups
.Lloop4:
    # Load 4 doubles from x (32 bytes)
    vmovupd (%r9), %ymm1
    # Load 4 doubles from y (32 bytes)
    vmovupd (%r10), %ymm2
    # Multiply
    vpmulsd %ymm2, %ymm1
    # Accumulate
    vaddsd  %ymm1, %ymm0, %ymm0
    
    # Advance pointers by 32 bytes (4 doubles)
    lea     32(%r9), %r9
    lea     32(%r10), %r10
    dec     %rcx
    jnz     .Lloop4

.Lhandle_rem:
    # Handle remaining 1-3 elements
    # r8 = number of remaining elements (0-3)
    test    %r8, %r8
    jz      .Ldone

    # Process scalar elements
.Lscalar_loop:
    # Load one double from x
    vmovsd  (%r9), %xmm1
    # Load one double from y
    vmovsd  (%r10), %xmm2
    # Multiply
    vmulsd  %xmm2, %xmm1
    # Accumulate (only low double)
    addsd   %xmm1, %xmm0
    
    # Advance pointers by 8 bytes
    lea     8(%r9), %r9
    lea     8(%r10), %r10
    dec     %r8
    jnz     .Lscalar_loop

.Ldone:
    # Convert to scalar if needed - actually we're already in xmm register
    # The result is in %xmm0 (low double)
    vzeroupper
    ret

.Lreturn_zero:
    vzeroupper
    ret

    .size   dot, .-dot
