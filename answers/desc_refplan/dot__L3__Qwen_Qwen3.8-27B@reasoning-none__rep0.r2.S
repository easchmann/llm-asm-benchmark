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
    movq    rdi, rcx          # rcx = n

    # Compute vector loop bound: rax = n & ~3 (largest multiple of 4 <= n)
    movq    rdi, rax
    andq    rax, rax, -4

    # Clear 256-bit accumulator
    vpxor   ymm0, ymm0, ymm0

    # r8 = byte offset into x and y, start at 0
    xorq    r8, r8

    # r9 = number of 4-element chunks to process in vector loop
    movq    rax, r9
    shrq    r9, 2

.Lvloop:
    testq   r9, r9
    jz      .Lvdone

    # Load x[i..i+3], multiply by y[i..i+3], add to accumulator
    vmovupd ymm1, 8*0(rsi, r8, 1)
    vmulpd  ymm1, ymm1, 8*0(rdx, r8, 1)
    vaddpd  ymm0, ymm0, ymm1

    addq    $32, r8
    decq    r9
    jmp     .Lvloop

.Lvdone:
    # Reduce ymm0 = {d0, d1, d2, d3} to scalar in xmm0
    # Extract lower 128 bits of ymm0 into xmm0
    vextractf128 xmm0, ymm0, 0       # xmm0 = {d0, d1}

    # Extract upper 128 bits of ymm0 into xmm1
    vextractf128 xmm1, ymm0, 1       # xmm1 = {d2, d3}

    # Add: xmm0 = {d0+d2, d1+d3}
    vaddpd   xmm0, xmm0, xmm1

    # Now reduce the two doubles in xmm0 to one
    # Swap the two doubles: xmm1 = {d1+d3, d0+d2}
    vpermilpd xmm1, xmm0, 0x01

    # Add: xmm0[0] = (d0+d2) + (d1+d3)
    vaddpd   xmm0, xmm0, xmm1

    # Now xmm0[0] (lowest 64 bits) has the final vector sum

    # Scalar loop for remaining n - rax elements
    # Remaining count
    movq    rcx, r9
    subq    rax, r9

.Lsloop:
    testq   r9, r9
    jz      .Ldone

    # Load x[r8], multiply by y[r8], add to xmm0
    vmovsd  xmm1, 0(rsi, r8, 1)
    vmulsd  xmm1, xmm1, 0(rdx, r8, 1)
    vaddsd  xmm0, xmm0, xmm1

    addq    $8, r8
    decq    r9
    jmp     .Lsloop

.Ldone:
    # Clear upper YMM state before returning
    vzeroupper

    ret

.size dot, .-dot
