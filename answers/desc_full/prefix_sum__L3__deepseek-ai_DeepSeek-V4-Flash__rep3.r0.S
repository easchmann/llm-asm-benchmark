    .text
    .globl prefix_sum
    .type prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out

prefix_sum:
    test    %rdi, %rdi
    jle     .Ldone          # if n <= 0, nothing to do

    xorl    %eax, %eax      # running scalar sum = 0
    movq    %rdi, %rcx      # keep n in rcx

    # Handle small n (n < 8) with scalar loop
    cmpq    $8, %rdi
    jl      .Lscalar_loop

    # Vectorized path for n >= 8
    movq    %rdi, %r8       # r8 = n
    andq    $-8, %r8        # r8 = n rounded down to multiple of 8 (number of elements processed vectorized)
    xorl    %r9d, %r9d      # i = 0 (used as index for vector loop)

    vpxor   %ymm0, %ymm0, %ymm0   # ymm0 = running prefix sum for this block (zero)

.Lvec_loop:
    vmovdqu (%rsi,%r9,8), %ymm1   # load 8 elements of a[i..i+7]
    vpaddq  %ymm0, %ymm1, %ymm2   # ymm2 = block_sum = running + current
    vmovdqu %ymm2, (%rdx,%r9,8)   # store to out[i..i+7]

    # Now compute the 8 prefix sums within this block for next iteration
    # We need to shift the block prefix sums left by one, adding the last of previous block
    # For simplicity, we'll just compute the total sum of this block and add to running.
    vpermq  $0x39, %ymm2, %ymm3   # ymm3 = [ymm2[7], ymm2[0], ymm2[1], ymm2[2]] (rotate right by 1 element)
    vpaddq  %ymm2, %ymm3, %ymm4   # ymm4 = [s0+s7, s1+s0, s2+s1, s3+s2] + ... (but we need proper prefix)
    # Actually the above is not correct for prefix sums because we don't need intra-vector prefix here,
    # only the total summation for the next block. So:
    # Better: we accumulate total sum in scalar. We can extract lane 7 after permutation.
    vextracti128 $1, %ymm2, %xmm5  # high 128 bits
    vpextrq $1, %xmm5, %r10        # r10 = element 7 of ymm2
    addq    %r10, %rax             # running += sum of this block (element 7 is total because ymm0 had previous total)

    # Prepare ymm0 = sum of this block repeated across all lanes for next iteration
    vpbroadcastq %r10, %ymm0

    addq    $8, %r9
    cmpq    %r8, %r9
    jl      .Lvec_loop

    # Now handle remaining elements (n % 8) with scalar loop
    cmpq    %r8, %rcx
    je      .Ldone

    # r9 now equals r8 (number of vector elements done), r8 = vector count
    movq    %r8, %r9        # index = r8
    jmp     .Lscalar_loop

.Lscalar_loop:
    movq    (%rsi,%r9,8), %r10
    addq    %r10, %rax
    movq    %rax, (%rdx,%r9,8)
    incq    %r9
    cmpq    %rcx, %r9
    jl      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size prefix_sum, .-prefix_sum
