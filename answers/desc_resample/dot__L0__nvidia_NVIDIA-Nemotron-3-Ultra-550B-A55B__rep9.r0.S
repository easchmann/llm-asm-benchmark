.section .text
.globl dot
.type dot, @function
.align 16
dot:
    # double dot(long n, const double *x, const double *y)
    # RDI = n, RSI = x, RDX = y
    # Returns dot product in XMM0

    testq   %rdi, %rdi
    jle     .Lreturn_zero          # n <= 0 (spec says n>=1, but safe guard)

    cmpq    $16, %rdi
    jl      .Lscalar_cleanup       # If n < 16, skip vector loop

    # --- Vectorized Loop (AVX2, 4x YMM = 16 doubles per iteration) ---
    xorq    %rax, %rax             # Byte offset index
    vxorpd  %ymm0, %ymm0, %ymm0    # Accumulator 0
    vxorpd  %ymm1, %ymm1, %ymm1    # Accumulator 1
    vxorpd  %ymm2, %ymm2, %ymm2    # Accumulator 2
    vxorpd  %ymm3, %ymm3, %ymm3    # Accumulator 3

    movq    %rdi, %rcx
    shrq    $4, %rcx               # RCX = n / 16 (loop count)
    testq   %rcx, %rcx
    jz      .Lvector_remainder

.align 16
.Lvector_loop:
    # Load 4 YMM vectors from x (16 doubles)
    vmovupd (%rsi,%rax,8), %ymm4
    vmovupd 32(%rsi,%rax,8), %ymm5
    vmovupd 64(%rsi,%rax,8), %ymm6
    vmovupd 96(%rsi,%rax,8), %ymm7

    # Load 4 YMM vectors from y
    vmovupd (%rdx,%rax,8), %ymm8
    vmovupd 32(%rdx,%rax,8), %ymm9
    vmovupd 64(%rdx,%rax,8), %ymm10
    vmovupd 96(%rdx,%rax,8), %ymm11

    # Multiply x * y
    vmulpd  %ymm8, %ymm4, %ymm4
    vmulpd  %ymm9, %ymm5, %ymm5
    vmulpd  %ymm10, %ymm6, %ymm6
    vmulpd  %ymm11, %ymm7, %ymm7

    # Accumulate
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $16, %rax              # Advance by 16 elements (128 bytes)
    decq    %rcx
    jnz     .Lvector_loop

.Lvector_remainder:
    # Combine 4 YMM accumulators into YMM0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # Reduce YMM0 (4 doubles) -> XMM0 (1 double)
    vextractf128 $1, %ymm0, %xmm1  # High 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0    # Add high to low (XMM0 has 2 partial sums)
    vhaddpd %xmm0, %xmm0, %xmm0    # Horizontal add pairs -> [sum, sum]
    vmovhlps %xmm0, %xmm0, %xmm1   # Move high 64 bits to low 64 bits of xmm1
    vaddsd  %xmm1, %xmm0, %xmm0    # Scalar add -> final sum in xmm0[0]

    # Remaining elements (n % 16)
    subq    %rax, %rdi             # RDI = remaining count
    jz      .Lreturn               # No remainder

    # Advance pointers to remainder start
    leaq    (%rsi,%rax,8), %rsi
    leaq    (%rdx,%rax,8), %rdx

    # Fall through to scalar cleanup for remainder (max 15 iterations)

.Lscalar_cleanup:
    vxorpd  %xmm0, %xmm0, %xmm0    # Initialize sum (for n<16 case)
.align 4
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Lreturn:
    vzeroupper                     # Avoid AVX-SSE transition penalty
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.size dot, .-dot
