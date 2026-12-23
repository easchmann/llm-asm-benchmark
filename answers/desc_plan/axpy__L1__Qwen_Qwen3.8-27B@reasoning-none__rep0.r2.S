# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# void axpy(long n, double a, const double *x, double *y)
#
# rdi: n
# xmm0: a
# rsi: x
# rdx: y

    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Precompute broadcast of a into ymm1
    # xmm0 contains a in the lower 64 bits
    # We want ymm1 = [a, a, a, a]

    # Move a to xmm1 (lower 64 bits), zeroing upper
    vmovq   xmm1, xmm0

    # Build ymm1 = [a, a, a, a]
    # ymm1 lower 128 = xmm1 = [a, 0]
    vinsertf128 ymm1, ymm0, xmm1, 0
    # ymm1 upper 128 = xmm1 = [a, 0]
    vinsertf128 ymm1, ymm1, xmm1, 1
    # Now ymm1 = [a, 0, a, 0]
    # Shuffle to duplicate element 0 of each 128-bit lane
    vshufpd ymm1, ymm1, $0
    # Now ymm1 = [a, a, a, a]

    # Main vector loop: process 4 elements at a time while rdi >= 4
    # Check if rdi >= 4
    # If rdi < 4, skip to remainder
    cmp     rdi, $4
    jb      .Lremainder

.Lvector_loop:
    # Load 4 doubles from x (rsi) into ymm0
    vmovapd ymm0, 0(rsi)

    # Load 4 doubles from y (rdx) into ymm2
    vmovapd ymm2, 0(rdx)

    # Compute ymm0 = ymm0 * ymm1 (a broadcast)
    vmulpd  ymm0, ymm0, ymm1

    # Compute ymm2 = ymm2 + ymm0
    vaddpd  ymm2, ymm2, ymm0

    # Store result back to y (rdx)
    vmovapd 0(rdx), ymm2

    # Update pointers: +32 bytes (4 * 8)
    addq    $32, rsi
    addq    $32, rdx

    # Decrement count by 4
    subq    $4, rdi

    # Check if we can continue
    cmpq    rdi, $4
    jge     .Lvector_loop

    # Remainder: process remaining 1, 2, or 3 elements scalar
.Lremainder:
    # Scalar loop for remaining elements
    # rdi is the number of remaining elements (0, 1, 2, or 3)
    # If rdi == 0, we're done
    testq   rdi, rdi
    jz      .Ldone

.Lscalar_loop:
    # Load x[i] into xmm2
    vmovsd  xmm2, 0(rsi)

    # Multiply by a (xmm0)
    vmulsd  xmm2, xmm2, xmm0

    # Load y[i] into xmm3
    vmovsd  xmm3, 0(rdx)

    # Add
    vaddsd  xmm3, xmm3, xmm2

    # Store back to y
    vmovsd  0(rdx), xmm3

    # Update pointers: +8 bytes
    addq    $8, rsi
    addq    $8, rdx

    # Decrement count
    decq    rdi

    # Check if more elements
    testq   rdi, rdi
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
