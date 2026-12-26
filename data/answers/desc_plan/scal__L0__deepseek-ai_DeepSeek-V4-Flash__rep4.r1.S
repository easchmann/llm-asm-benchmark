.globl scal
scal:
    # System V: rdi = n, xmm0 = a, rdx = x
    # Use AVX: process 4 doubles per iteration (ymm = 256-bit)

    # Save original n for remainder calculation
    movq    %rdi, %r9           # r9 = n (original)
    
    # Compute vector_count and remainder
    movq    %r9, %rcx           # rcx = n
    shrq    $2, %rcx            # rcx = n / 4 (number of vector iterations)
    andq    $3, %r9             # r9 = n % 4 (remainder, 0..3)
    
    # Initialize byte offset to 0 (this is critical!)
    xorl    %r8d, %r8d          # byte offset = 0

    testq   %rcx, %rcx
    jz      scalar_loop         # if no vector iterations, go scalar

    # Vector loop
.Lvector:
    vbroadcastsd %xmm0, %ymm2   # broadcast a to 4 doubles
    vmovupd (%rdx,%r8), %ymm1   # load 4 doubles
    vmulpd  %ymm2, %ymm1, %ymm1 # multiply
    vmovupd %ymm1, (%rdx,%r8)   # store back
    addq    $32, %r8            # advance 4*8 = 32 bytes
    decq    %rcx
    jnz     .Lvector

    # Scalar loop for remainder
scalar_loop:
    # r9 holds remainder (0..3)
    testq   %r9, %r9
    jz      done
    # r8 already has the correct byte offset
.Lscalar:
    movsd   (%rdx,%r8), %xmm1   # load one double
    mulsd   %xmm0, %xmm1        # multiply by a
    movsd   %xmm1, (%rdx,%r8)   # store back
    addq    $8, %r8             # advance 8 bytes
    decq    %r9
    jnz     .Lscalar

done:
    vzeroupper                   # clear upper halves of ymm registers
    ret
