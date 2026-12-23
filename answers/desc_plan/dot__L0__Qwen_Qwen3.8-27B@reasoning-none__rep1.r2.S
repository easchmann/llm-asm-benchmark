	.text
	.globl dot
	.type dot, @function

dot:
    # System V ABI: rdi = n, rsi = x, rdx = y
    # Return: xmm0 (scalar double)

    movq    %rdi, %rcx           # rcx = n (remaining elements)
    xorpd   %xmm0, %xmm0        # accumulator = 0.0 (low double)
    xorpd   %xmm1, %xmm1        # temp accumulator for vector lanes (optional, but we'll use ymm)

    # Vectorized loop: process 4 doubles at a time (256-bit, AVX2)
    .align 4
.Lvec_loop:
    cmpq    $4, %rcx
    jl      .Lscalar_loop

    # Load 4 doubles from x and y
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2

    # Multiply element-wise
    vmulpd  %ymm2, %ymm1, %ymm1

    # Add the four products to the running sum
    # We need to add all four lanes. We can use horizontal addition.
    # First, add low and high halves of ymm1
    vextractf128 $1, %ymm1, %xmm2   # xmm2 = high 128 bits of ymm1
    vaddpd     %xmm2, %xmm1, %xmm1  # xmm1 = (x0*y0 + x2*y2, x1*y1 + x3*y3)

    # Now horizontal add the two doubles in xmm1
    vshufpd    $0x1, %xmm1, %xmm1, %xmm1  # swap low and high: (x1*y1, x0*y0+x2*y2)
    vaddpd     %xmm1, %xmm1, %xmm1        # xmm1 = (sum, sum) -> both lanes have sum

    # Add to accumulator (low double of xmm0)
    vaddsd     %xmm1, %xmm0, %xmm0

    # Advance pointers and counter
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rcx

    jmp     .Lvec_loop

.Lscalar_loop:
    testq   %rcx, %rcx
    je      .Ldone

.Lscalar_body:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx

    jnz     .Lscalar_body

.Ldone:
    vzeroupper
    ret
