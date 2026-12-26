# dot: double dot(long n, const double *x, const double *y)
# System V AMD64 ABI, x86-64, AT&T syntax
# rdi = n, rsi = x, rdx = y
# returns double in xmm0

.text
.globl dot
.type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Save n in rcx
    movq    %rdi, %rcx          # rcx = n

    # Compute vector loop bound: rax = n & ~3 (largest multiple of 4 <= n)
    movq    %rdi, %rax
    andq    $-4, %rax

    # Clear 256-bit accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    # r8 = byte offset into x and y, start at 0
    xorq    %r8, %r8

    # r9 = number of 4-element chunks to process in vector loop
    movq    %rax, %r9
    shrq    $2, %r9

.Lvloop:
    testq   %r9, %r9
    jz      .Lvdone

    # Load x[i..i+3], multiply by y[i..i+3], add to accumulator
    vmovupd (%rsi,%r8), %ymm1
    vmulpd  (%rdx,%r8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %r8
    decq    %r9
    jmp     .Lvloop

.Lvdone:
    # Reduce ymm0 = {d0, d1, d2, d3} to scalar in xmm0
    # Extract lower 128 bits of ymm0 into xmm0
    vextractf128 $0, %ymm0, %xmm0       # xmm0 = {d0, d1}

    # Extract upper 128 bits of ymm0 into xmm1
    vextractf128 $1, %ymm0, %xmm1       # xmm1 = {d2, d3}

    # Add: xmm0 = {d0+d2, d1+d3}
    vaddpd   %xmm1, %xmm0, %xmm0

    # Now reduce the two doubles in xmm0 to one
    # Swap the two doubles: xmm1 = {d1+d3, d0+d2}
    vpermilpd $0x01, %xmm0, %xmm1

    # Add: xmm0[0] = (d0+d2) + (d1+d3)
    vaddpd   %xmm1, %xmm0, %xmm0

    # Now xmm0[0] (lowest 64 bits) has the final vector sum

    # Scalar loop for remaining n - rax elements
    # Remaining count
    movq    %rcx, %r9
    subq    %rax, %r9

.Lsloop:
    testq   %r9, %r9
    jz      .Ldone

    # Load x[r8], multiply by y[r8], add to xmm0
    vmovsd  (%rsi,%r8), %xmm1
    vmulsd  (%rdx,%r8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %r8
    decq    %r9
    jmp     .Lsloop

.Ldone:
    # Clear upper YMM state before returning
    vzeroupper

    ret

.size dot, .-dot
