    .text
    .globl dot
    .type dot, @function

# double dot(long n, const double *x, const double *y)
# rdi = n, rsi = x, rdx = y
dot:
    test    %rdi, %rdi
    jle     .Lreturn_zero        # if n <= 0, return 0

    vxorpd  %ymm0, %ymm0, %ymm0  # vector accumulator = 0 (4 doubles)
    xor     %eax, %eax           # i = 0

    # Process in chunks of 4 doubles (32 bytes) using AVX2
    mov     %rdi, %rcx
    shr     $2, %rcx             # rcx = n / 4 (number of 4-double chunks)
    jz      .Lprocess_remaining  # if fewer than 4 elements, skip vector loop

.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm1   # load x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm2   # load y[i..i+3]
    vmulpd  %ymm2, %ymm1, %ymm1   # multiply element-wise
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate
    add     $4, %eax
    dec     %rcx
    jnz     .Lvector_loop

    # Horizontal sum of the 4 accumulators
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0   # xmm0 = [a0+a1, a2+a3]
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0 = [a0+a1+a2+a3, a0+a1+a2+a3]
    vmovsd  %xmm0, %xmm0, %xmm1   # duplicate lower double to upper
    vaddsd  %xmm1, %xmm0, %xmm0   # final scalar result in xmm0

    # Handle remaining elements (0 to 3)
.Lprocess_remaining:
    mov     %rdi, %rcx
    and     $3, %rcx              # remaining elements: n % 4
    jz      .Ldone

    # For scalar remainder, we need to add to the already-computed sum
    # But xmm0 already contains the vector sum, so just add scalar products to it
.Lscalar_loop:
    movsd   (%rsi,%rax,8), %xmm1  # load x[i]
    movsd   (%rdx,%rax,8), %xmm2  # load y[i]
    mulsd   %xmm2, %xmm1          # multiply
    addsd   %xmm1, %xmm0          # accumulate into the scalar sum
    inc     %rax
    dec     %rcx
    jnz     .Lscalar_loop

.Ldone:
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

    .size dot, .-dot
