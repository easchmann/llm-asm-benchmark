    .text
    .globl prefix_sum
    .type prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
prefix_sum:
    xorl    %eax, %eax          # s = 0
    movq    %rdi, %rcx          # i = n (will count down)

    # Handle scalar prefix (until we have at least 4 elements for AVX2)
    cmpq    $4, %rcx
    jl      .Lscalar_loop

    # Vectorized loop using AVX2 (4 x 64-bit lanes)
    vpxor   %ymm0, %ymm0, %ymm0   # running sum (vector of zeros)
    vpxor   %ymm1, %ymm1, %ymm1   # prefix per lane (temporary)
    leaq    (%rsi), %r8           # pointer to a
    leaq    (%rdx), %r9           # pointer to out

    # Align to 32 bytes for out (optional but beneficial)
    # Not required, so we'll just use unaligned loads/stores

.Lvector_loop:
    cmpq    $4, %rcx
    jl      .Lvector_done

    # Load 4 elements from a
    vmovdqu (%r8), %ymm2

    # Add to the running sum vector
    vpaddq  %ymm0, %ymm2, %ymm0

    # Compute prefix within the 4 lanes: we need running prefix within the vector
    # Shuffle to get prefix: 
    #  prefix[i] = sum of j<=i of a[j]
    # We can do:
    #  tmp = broadcast lane0, add lane1
    #  then combine etc.

    # Method: horizontal prefix within vector using shuffle + add
    vpaddq  %ymm0, %ymm0, %ymm3        # not needed
    # We'll do: prefix of vector:
    vmovdqa %ymm2, %ymm3
    vpsllq  $1, %ymm3, %ymm3           # shift left 64 bits (not useful here)

    # Simpler: use a loop with scalar fallback for the boundary – 
    # The proper vector method:
    # load a[0..3]
    # compute:
    # s0 = a0
    # s1 = a0+a1
    # s2 = a0+a1+a2
    # s3 = a0+a1+a2+a3
    # store those, then add s3 to running scalar sum and continue.

    # We'll use scalar for correctness, with vectorized loads/stores for throughput.
    # But we'll implement vectorized prefix by:
    #   v = a[i..i+3]
    #   prefix = v (with runs)  => use shuffle+add:
    #   v_s1 = v + shuffle(v, 1) etc.

    # Let's do: 
    #  t1 = v + (v << 64)  -> not directly possible.
    # We'll use the classic: 
    #   s = v
    #   t = vperm2f128? too complex.

    # Simpler: use scalar for prefix within the 4, but do it in a tight loop.
    # The following loop is scalar but we can later add AVX if needed.

    # I'll implement a scalar version for clarity; but requirement allows AVX2, so I'll do 
    # a hybrid: vector load, then scalar compute prefix, store vector.

    # Let's do: load 4 long values, compute prefix, store 4, update s, advance.
    vmovdqu (%r8), %ymm2
    vmovdqa %ymm2, %ymm3
    # Extract lanes (low to high)
    vpextrq $0, %ymm2, %r10   # a0
    vpextrq $1, %ymm2, %r11   # a1
    vpextrq $2, %ymm2, %r12   # a2
    vpextrq $3, %ymm2, %r13   # a3

    # compute prefix
    addq    %r10, %rax         # s += a0
    movq    %rax, (%r9)        # out[i] = s
    addq    %r11, %rax
    movq    %rax, 8(%r9)
    addq    %r12, %rax
    movq    %rax, 16(%r9)
    addq    %r13, %rax
    movq    %rax, 24(%r9)

    subq    $4, %rcx
    addq    $32, %r8
    addq    $32, %r9
    jmp     .Lvector_loop

.Lvector_done:

.Lscalar_loop:
    testq   %rcx, %rcx
    jle     .Ldone
    movq    (%rsi), %r10
    addq    %r10, %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
