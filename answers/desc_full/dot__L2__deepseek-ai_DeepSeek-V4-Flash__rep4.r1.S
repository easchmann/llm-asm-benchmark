# dot product: sum x[i] * y[i]
# long n in %rdi, const double *x in %rsi, const double *y in %rdx
# returns double in %xmm0

.globl dot
dot:
    # Handle small n directly with scalar path if n < 4
    cmp $4, %rdi
    jl .Lscalar

    # Vectorized path using AVX (8 doubles per iteration)
    xor %eax, %eax                 # i = 0
    vxorpd %ymm0, %ymm0, %ymm0     # main accumulator = 0

.Lloop_avx:
    # Check if there are at least 8 more elements
    lea 8(%rax), %rcx
    cmp %rdi, %rcx
    ja .Ltail_avx

    vmovupd (%rsi,%rax,8), %ymm1   # load 8 x[i]
    vmovupd (%rdx,%rax,8), %ymm2   # load 8 y[i]
    vmulpd %ymm2, %ymm1, %ymm1     # multiply elementwise
    vaddpd %ymm1, %ymm0, %ymm0     # add to accumulator

    add $8, %rax
    jmp .Lloop_avx

.Ltail_avx:
    # Process remaining with SSE (4 doubles at a time)
    lea 4(%rax), %rcx
    cmp %rdi, %rcx
    ja .Ltail_sse

    # Use separate xmm accumulators to avoid mixing with ymm
    vextractf128 $1, %ymm0, %xmm5  # extract high 4 doubles to temp xmm5
    vzeroupper                      # clear upper bits for safe xmm use
    vmovupd (%rsi,%rax,8), %xmm1   # load 4 x[i]
    vmovupd (%rdx,%rax,8), %xmm2   # load 4 y[i]
    vmulpd %xmm2, %xmm1, %xmm1     # multiply elementwise
    vaddpd %xmm1, %xmm0, %xmm0     # add to low 4 doubles of ymm0
    vaddpd %xmm5, %xmm0, %xmm0     # add high 4 doubles
    add $4, %rax
    
    # After processing 4, re-extract high 4 as xmm5 for final reduction
    vextractf128 $1, %ymm0, %xmm5
    vzeroupper
    # Now xmm5 has high 4, xmm0 low 4
    vaddpd %xmm5, %xmm0, %xmm0     # combine low and high
    # Horizontal add
    vhaddpd %xmm0, %xmm0, %xmm0
    # Now xmm0[0] has sum of first 4 processed elements
    vzeroupper
    jmp .Lscalar_tail

.Ltail_sse:
    # Process remaining 0-3 elements with scalar
    cmp %rdi, %rax
    jge .Lreduce

.Lscalar_loop:
    vmovsd (%rsi,%rax,8), %xmm1
    vmovsd (%rdx,%rax,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %rax
    cmp %rdi, %rax
    jl .Lscalar_loop
    jmp .Lreduce

.Lscalar_tail:
    # Continue with remaining elements after SSE processing
    cmp %rdi, %rax
    jge .Lreduce
    jmp .Lscalar_loop

.Lscalar:
    # scalar path for n < 4
    xor %eax, %eax
    vxorpd %xmm0, %xmm0, %xmm0
    jmp .Lscalar_loop

.Lreduce:
    # Reduce ymm0 to single double if we used AVX
    # First check if we used AVX path (n >= 8)
    cmp $8, %rdi
    jl .Lalready_scalar
    
    vextractf128 $1, %ymm0, %xmm1   # high 4 doubles
    vaddpd %xmm1, %xmm0, %xmm0      # combine low+high
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add
    # Result is now in xmm0[0]
    ret

.Lalready_scalar:
    # Already have result in xmm0[0] from scalar path
    ret
