.globl scal
scal:
    # System V: rdi = n, xmm0 = a, rdx = x
    # Use AVX: process 4 doubles per iteration (ymm = 256-bit)

    movq    %rdi, %rcx          # rcx = n
    shrq    $2, %rcx            # rcx = n / 4 (number of vector iterations)
    andq    $3, %rdi            # rdi = n % 4 (remainder)

    testq   %rcx, %rcx
    jz      scalar_loop         # if no vector iterations, go scalar

    # Vector loop
    xorl    %r8d, %r8d          # byte offset = 0
.Lvector:
    vbroadcastsd %xmm0, %ymm2   # broadcast a to 4 doubles
    vmovupd (%rdx,%r8), %ymm1   # load 4 doubles
    vmulpd  %ymm2, %ymm1, %ymm1 # multiply
    vmovupd %ymm1, (%rdx,%r8)   # store back
    addq    $32, %r8            # advance 4*8 = 32 bytes
    decq    %rcx
    jnz     .Lvector

    # Scalar loop for remainder (rdi = remainder 0..3)
scalar_loop:
    testq   %rdi, %rdi
    jz      done
    # r8 already has the offset from vector loop (or 0 if skipped)
    # In scalar loop, r8 is the current byte offset
.Lscalar:
    movsd   (%rdx,%r8), %xmm1   # load one double
    mulsd   %xmm0, %xmm1        # multiply by a
    movsd   %xmm1, (%rdx,%r8)   # store back
    addq    $8, %r8             # advance 8 bytes
    decq    %rdi
    jnz     .Lscalar

done:
    vzeroupper                   # clear upper halves of ymm registers (optional but good practice)
    ret
