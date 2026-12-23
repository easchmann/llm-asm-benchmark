# dot product: sum x[i] * y[i]
# long n in %rdi, const double *x in %rsi, const double *y in %rdx
# returns double in %xmm0

.globl dot
dot:
    # Handle small n directly with scalar path
    cmp $4, %rdi
    jl .Lscalar

    # Vectorized path using AVX (8 doubles per iteration)
    xor %eax, %eax                 # i = 0
    vxorpd %ymm0, %ymm0, %ymm0     # accumulator = 0
    vxorpd %ymm1, %ymm1, %ymm1     # temporary accumulator

.Lloop_avx:
    # Check if there are at least 8 more elements
    lea 8(%rax), %rcx
    cmp %rdi, %rcx
    ja .Ltail_avx

    vmovupd (%rsi,%rax,8), %ymm2   # load 8 x[i]
    vmovupd (%rdx,%rax,8), %ymm3   # load 8 y[i]
    vmulpd %ymm3, %ymm2, %ymm2     # multiply elementwise
    vaddpd %ymm2, %ymm0, %ymm0     # add to accumulator

    add $8, %rax
    jmp .Lloop_avx

.Ltail_avx:
    # Process remaining 4-7 elements with SSE (4 doubles per iteration)
    lea 4(%rax), %rcx
    cmp %rdi, %rcx
    ja .Ltail_sse

    vmovupd (%rsi,%rax,8), %xmm2   # low 4 doubles
    vmovupd (%rdx,%rax,8), %xmm3
    vmulpd %xmm3, %xmm2, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0

    add $4, %rax

.Ltail_sse:
    # Process remaining 1-3 elements with scalar
    cmp %rdi, %rax
    jge .Lreduce

.Lscalar_loop:
    vmovsd (%rsi,%rax,8), %xmm2
    vmovsd (%rdx,%rax,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    inc %rax
    cmp %rdi, %rax
    jl .Lscalar_loop
    jmp .Lreduce

.Lscalar:
    # scalar path for n < 4
    xor %eax, %eax
    vxorpd %xmm0, %xmm0, %xmm0
    jmp .Lscalar_loop

.Lreduce:
    # Reduce ymm0 to single double
    vextractf128 $1, %ymm0, %xmm1   # high 4 doubles
    vaddpd %xmm1, %xmm0, %xmm0      # combine
    vhaddpd %xmm0, %xmm0, %xmm0     # horizontal add
    vmovsd %xmm0, %xmm0, %xmm1      # low double only
    ret
