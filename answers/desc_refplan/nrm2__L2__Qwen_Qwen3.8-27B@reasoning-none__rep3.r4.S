    .file   "nrm2.S"
    .globl  nrm2
    .type   nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Return in xmm0

    # Save n in rcx
    movq    rcx, rdi

    # Compute rax = n & -4 (round down to multiple of 4)
    movq    rax, rdi
    andq    rax, $-4

    # Initialize accumulator ymm0 to zero
    vpxor   ymm0, ymm0, ymm0

    # Vector loop: process 4 doubles at a time
    testq   rax, rax
    je      .Lscalar_start

    movq    r12, rsi
    xorl    rdi, rdi          # rdi = 0, element index

.Lvector_loop:
    vmovupd ymm1, 8*(rdi)(r12)
    vmulpd  ymm1, ymm1, ymm1
    vaddpd  ymm0, ymm0, ymm1
    addq    rdi, $4
    cmpq    rdi, rax
    jl      .Lvector_loop

    # Reduce ymm0 (4 doubles) into xmm0
    # ymm0 contains [s0, s1, s2, s3] (low to high 64-bit lanes)
    # We want s0 + s1 + s2 + s3

    # Extract low 128 bits: [s0, s1]
    vmovlpd xmm0, ymm0
    # Extract high 128 bits: [s2, s3]
    vmovhpd xmm1, ymm0

    # Add corresponding pairs: [s0+s2, s1+s3]
    vaddpd  xmm0, xmm0, xmm1

    # Now sum the two doubles in xmm0
    # Extract high double (s1+s3) into xmm1
    movhlps xmm1, xmm0
    # Now xmm1 has [s1+s3] in low double
    vaddsd  xmm0, xmm0, xmm1

.Lscalar_start:
    # Scalar tail: process remaining elements from rax to n-1
    movq    rdx, rax

    cmpq    rdx, rcx
    jge     .Ldone

.Lscalar_loop:
    # Load x[rdx], square it, add to xmm0
    vmovsd  xmm1, 8*(rdx)(r12)
    vmulsd  xmm1, xmm1, xmm1
    vaddsd  xmm0, xmm0, xmm1
    incq    rdx
    cmpq    rdx, rcx
    jl      .Lscalar_loop

.Ldone:
    vsqrtsd xmm0, xmm0, xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
