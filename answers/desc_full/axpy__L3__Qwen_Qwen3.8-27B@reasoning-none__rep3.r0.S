    .text
    .globl axpy
    .type axpy, @function

axpy:
    # System V ABI:
    # %rdi = n
    # %xmm0 = a
    # %rsi = x
    # %rdx = y

    test %rdi, %rdi
    je .Ldone

    # Check if we can process with vectorized loads
    # We'll use a simple loop: handle remainder with scalar, then vector
    # Actually, let's handle it differently: 
    # 1. Process elements one by one until we have 4 or fewer remaining that are misaligned?
    #    Actually, SSE/AVX loads require 16-byte alignment for performance, but can work unaligned.
    #    Let's just use unaligned loads/stores for simplicity.

    # Strategy:
    # - Process elements 4 at a time using SSE (or AVX for 8 at a time)
    # - Handle remainder scalar

    # Let's use SSE2 for simplicity and compatibility (AVX would be better but let's be safe)
    # Actually, let's use AVX if available? The problem says we MAY use AVX. Let's stick with SSE2 to be safe, 
    # but actually AVX is fine too. Let me use SSE2 since it's more universally available.

    # Save xmm0 (a) since we might clobber it
    movaps %xmm0, %xmm1  # xmm1 = a

    # We'll process in chunks of 4 doubles (32 bytes) using SSE
    # First, handle any misaligned head so that x and y are 16-byte aligned
    # Actually, let's just do unaligned SSE loads/stores to keep it simple

    # Count how many elements we can process in chunks of 4
    movq %rdi, %rcx        # rcx = n
    andq $-4, %rcx         # rcx = n & ~3 (largest multiple of 4 <= n)
    subq %rcx, %rdi        # rdi = remainder (n % 4)

    # Process full chunks of 4
    # We need to loop, but let's use a single loop with SSE
    # Set up pointers
    movq %rsi, %r8         # r8 = x pointer
    movq %rdx, %r9         # r9 = y pointer
    movq %rcx, %rcx        # rcx = number of elements in full chunks

    # Loop: process 4 doubles at a time
.Lloop4:
    cmpq $0, %rcx
    je .Lend4

    # Load 4 doubles from x
    movupd (%r8), %xmm2
    # Multiply by a (in xmm1)
    mulpd %xmm1, %xmm2
    # Load 4 doubles from y
    movupd (%r9), %xmm3
    # Add
    addpd %xmm2, %xmm3
    # Store back to y
    movupd %xmm3, (%r9)

    # Advance pointers by 32 bytes (4 * 8)
    addq $32, %r8
    addq $32, %r9
    # Decrement count by 4
    subq $4, %rcx
    jmp .Lloop4

.Lend4:
    # Now handle the remaining rdi elements (0 to 3)
    # r8 = x + 8*rcx_original, which is x + 8*(n - remainder) = x + 8*n - 8*remainder
    # Wait, r8 has been advanced past all the chunks of 4. 
    # rdi contains the remainder count.

    test %rdi, %rdi
    je .Ldone

.Lscalar:
    # Process one double at a time
    movsd (%r8), %xmm2
    mulpd %xmm1, %xmm2
    movsd (%r9), %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r9)

    addq $8, %r8
    addq $8, %r9
    decq %rdi
    jne .Lscalar

.Ldone:
    ret

    .size axpy, .-axpy
