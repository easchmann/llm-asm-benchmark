    .section .text
    .globl dot
    .type dot, @function

dot:
    # Arguments:
    # rdi = n
    # rsi = x
    # rdx = y
    # Result in xmm0 (as double)

    # Save the original n
    mov     rax, rdi          # rax = n

    # We'll process 4 doubles at a time with AVX (256-bit)
    # For the vectorized part, we need n to be at least 4
    # and we process floor(n/4) * 4 elements, then scalar for the rest.

    # Compute the number of full 4-element chunks
    # chunks = n / 4
    # We'll use a loop that processes 4 elements at a time.

    # Initialize accumulator
    vpxor   ymm0, ymm0, ymm0

    # Compute the vectorized count: (n / 4) * 4
    # We'll iterate while i < (n & ~3)
    mov     rcx, rdi          # rcx = n
    and     rax, rax, -4      # rax = n & ~3 (largest multiple of 4 <= n)

    # Pointers for x and y
    mov     rbx, rsi          # rbx = x
    mov     rdi, rdx          # rdi = y

    # Vectorized loop: process 4 doubles at a time
    .align 16
.Lvector_loop:
    cmp     rcx, rax          # if rcx >= rax, continue (we have at least 4 more)
    jae     .Lscalar_loop     # if rcx < rax, go to scalar

    # Load 4 doubles from x (rbx) and y (rdi)
    vmovupd ymm1, [rbx]
    vmulpd  ymm1, ymm1, [rdi]
    vaddpd  ymm0, ymm0, ymm1

    # Advance pointers by 32 bytes (4 doubles)
    add     rbx, 32
    add     rdi, 32
    add     rcx, 4

    jmp     .Lvector_loop

.Lscalar_loop:
    # Process remaining elements one by one
    # rcx has been advanced by 4 each iteration, so rcx = 4*floor(n/4) + (n mod 4 processed?)
    # Actually, rcx started at n, and we've been adding 4 each time we process 4.
    # Wait, let me re-think.

    # Actually, let me restructure. Let me use a cleaner approach.

    # Let me restart with a cleaner design.

    # On second thought, let me rewrite this more carefully.
    # 
    # rdi = n
    # rsi = x  
    # rdx = y
    #
    # We want to compute sum_{i=0}^{n-1} x[i]*y[i]

    # Let me use a different approach:
    # - Use AVX to process 4 doubles at a time in the main loop
    # - Keep track of how many elements remain

    # Restart
    vpxor   ymm0, ymm0, ymm0

    # rax = n
    mov     rax, rdi
    # rbx = x pointer
    mov     rbx, rsi
    # rcx = y pointer
    mov     rcx, rdx

    # We'll process (n / 4) * 4 elements with vector ops
    # and the remainder with scalar ops.

    # Compute number of full 4-chunks
    shr     rax, 2            # rax = n / 4
    jz      .Lscalar_start    # if 0, go to scalar

.Lvector_loop2:
    vmovupd ymm1, [rbx]
    vmulpd  ymm1, ymm1, [rcx]
    vaddpd  ymm0, ymm0, ymm1

    add     rbx, 32
    add     rcx, 32
    dec     rax
    jnz     .Lvector_loop2

    # Now reduce ymm0 to a scalar
    # ymm0 has 4 doubles: [sum0, sum1, sum2, sum3] in 256 bits
    # We need to add them all together.

    # Extract upper 128 bits and add to lower
    vextractf128 xmm1, ymm0, 1   # xmm1 = upper 128 bits (sum2, sum3)
    vaddpd   xmm1, xmm1, [rbx-32] # NO, this is wrong. Let me fix.

    # Actually, let me use a proper reduction:
    # vpermilpd or vshufpd to get the elements, or use extract and add.

    # Simpler: 
    # xmm1 = upper 128 of ymm0
    # add xmm1 to lower 128 of ymm0
    vextractf128 xmm1, ymm0, 1
    vaddpd   xmm1, xmm1, ymm0    # This adds lower 128 bits of ymm0 to xmm1
    # Now xmm1 has: [sum0+sum2, sum1+sum3]
    # Add the two halves:
    # We need to add the two doubles in xmm1 together.
    # Use a shuffle or just add the high to low.

    # Shuffle to get both copies, then add
    vshufpd  xmm1, xmm1, xmm1, 0x1  # [sum1+sum3, sum1+sum3] - actually this gives [hi,hi] for 0x1? 
    # vshufpd with 0x11: selects {1,0} -> [hi, lo]
    # vshufpd with 0x01: selects {0,1} -> [lo, hi]
    # Let me just add the upper double to the lower.
    # Extract the upper double:
    vextractf64x1 xmm2, xmm1, 1  # xmm2 = upper double of xmm1
    vaddsd   xmm1, xmm1, xmm2   # xmm1 = lower + upper

    # Now xmm1 has the total sum (in the low double)
    vmovsd   xmm0, xmm1

.Lscalar_start:
    # Now process the remaining n mod 4 elements
    # We need to know how many remain
    # Original n, we processed (n/4)*4 elements
    # Remaining = n - (n/4)*4 = n & 3

    # Let's recompute: we need the original n and the number processed
    # This is getting messy. Let me use a cleaner approach.

    # Let me scrap and do it cleanly.

    # Actually, let me just use a simple approach with the original plan.
    # The plan said:
    # 1. Clear ymm0
    # 2. Vector part: i from 0 while i < (n & -4), step 4
    # 3. Reduce
    # 4. Scalar part: i from (n & -4) while i < n

    # Let me implement that.

    # I already have the vector loop done above (assuming rax was n/4).
    # But I need to track where the scalar loop starts.

    # Let me redo this completely with a cleaner structure.

    # Start fresh:
    # rdi = n, rsi = x, rdx = y

    # Save arguments
    mov     r12, rdi          # r12 = n
    mov     r13, rsi          # r13 = x
    mov     r14, rdx          # r14 = y

    # Accumulator
    vpxor   ymm0, ymm0, ymm0

    # Vectorized loop: process 4 at a time
    # Number of 4-chunks: n >> 2
    mov     rax, r12
    shr     rax, 2            # rax = n / 4
    jz      .Lscalar_part

    mov     rbx, r13          # rbx = current x pointer
    mov     rcx, r14          # rcx = current y pointer

.Lvec_loop:
    vmovupd ymm1, [rbx]
    vmulpd  ymm1, ymm1, [rcx]
    vaddpd  ymm0, ymm0, ymm1

    add     rbx, 32
    add     rcx, 32
    dec     rax
    jnz     .Lvec_loop

    # Reduce ymm0 to scalar
    # ymm0 = [a, b, c, d] where these are partial sums
    # Add upper 128 to lower: [a+c, b+d]
    vextractf128 xmm1, ymm0, 1
    vaddpd   xmm1, xmm1, ymm0

    # Now xmm1 = [a+c, b+d]
    # Add the two: (a+c) + (b+d)
    # Extract upper and add to lower
    vextractf64x1 xmm2, xmm1, 1
    vaddsd   xmm1, xmm1, xmm2

    vmovsd   xmm0, xmm1

.Lscalar_part:
    # Process remaining elements
    # We processed (n/4)*4 elements, so starting index is (n/4)*4
    # Remaining: n & 3

    # Compute starting index for scalar
    mov     rax, r12
    and     rax, 3            # rax = n mod 4 (remaining count)
    jz      .Ldone

    # Starting index = n - rax
    mov     rcx, r12
    sub     rcx, rax          # rcx = start index for scalar
    shl     rcx, 3            # rcx = byte offset from start of x

    lea     rbx, [r13 + rcx]  # rbx = &x[start]
    lea     rcx, [r14 + rcx]  # rcx = &y[start]

.Lscalar_loop:
    vmulsd   xmm1, [rbx]
    vmulsd   xmm1, xmm1, [rcx]
    vaddsd   xmm0, xmm0, xmm1

    add     rbx, 8
    add     rcx, 8
    dec     rax
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
