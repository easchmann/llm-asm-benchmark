.globl dot
.text

dot:
    # System V AMD64: rdi = n, rsi = x, rdx = y
    # We'll use AVX/AVX2, but fall back to SSE if not supported?
    # We'll just use SSE2 as baseline, but AVX2 is allowed. 
    # We'll write code that uses AVX2 but checks CPUID? 
    # Requirement says "may use AVX2" but it shouldn't assume runtime support. 
    # Typically we just use SSE2 because it's guaranteed on x86-64. 
    # But since explicitly allowed AVX, we can just use SSE2. 
    # Best practice: simply use SSE2 which is on all x86-64. 
    # We'll do vectorized loop using SSE2: 2 doubles per vector.

    xor   %rax, %rax            # for accumulation? We'll use xmm0 for scalar ret.
    xorpd %xmm0, %xmm0          # zero result accumulator (scalar)

    # Check if n >= 2 for vectorization.
    cmp   $2, %rdi
    jl    .scalar_loop

    # Prepare vector loop
    # We'll process 2 at a time.
    # Use: xmm1 = sum, xmm2 = vector element from x, xmm3 = y
    # We can't use xmm0 for accumulation because we need it for scalar return.
    # But we can just use xmm0 as vector sum too.
    # We'll just use xmm0 as vector sum, then scalar combine at end.

    xorpd %xmm0, %xmm0          # vector sum (two lanes)
    mov   %rdi, %rcx            # copy n
    and   $-2, %rcx             # n - (n%2) : multiple of 2
    xor   %eax, %eax            # i = 0

.Lloop2:
    movupd (%rsi,%rax,8), %xmm1 # load 2 doubles from x  (aligned not assumed)
    movupd (%rdx,%rax,8), %xmm2
    mulpd  %xmm2, %xmm1         # x[i]*y[i] for two lanes
    addpd  %xmm1, %xmm0         # sum vector
    add    $2, %rax
    cmp    %rcx, %rax
    jl     .Lloop2

    # Combine two lanes
    movapd %xmm0, %xmm1
    unpckhpd %xmm0, %xmm1       # high64 = xmm0[1], low64 = ?? Actually:
    # better: hadd? We'll use: 
    movsd  %xmm0, %xmm1         # copy low
    shufpd $1, %xmm0, %xmm1     # ?? simpler: 
    # Let's do: 
    movhlps %xmm0, %xmm2        # copy high to low
    addsd  %xmm0, %xmm2         # low + high
    movsd  %xmm2, %xmm0         # return in xmm0

    # Now handle remainder if n odd: n%2 == 1
    test   $1, %rdi
    jz     .done
    # rem: last element at index n-1
    movq   -8(%rsi,%rdi,8), %xmm1   # x[n-1]
    movq   -8(%rdx,%rdi,8), %xmm2   # y[n-1]
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    ret

.scalar_loop:
    # n = 1 or more, but small: just do scalar
    xorpd  %xmm0, %xmm0
    xor    %eax, %eax
.Lscalar:
    movsd  (%rsi,%rax,8), %xmm1
    movsd  (%rdx,%rax,8), %xmm2
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    inc    %rax
    cmp    %rdi, %rax
    jl     .Lscalar
    ret

.done:
    ret
