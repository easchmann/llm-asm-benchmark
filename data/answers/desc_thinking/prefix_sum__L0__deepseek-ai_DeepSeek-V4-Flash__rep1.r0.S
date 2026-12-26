.globl prefix_sum
.type prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out

prefix_sum:
    test    %rdi, %rdi
    jle     .Ldone              # if n <= 0, return (n >=1 per spec, but safe)

    xor     %eax, %eax          # s = 0
    mov     %rdi, %rcx          # rcx = n
    shr     $3, %rcx            # rcx = n / 8 (number of 8-element chunks)
    je      .Lscalar            # if fewer than 8 elements, go scalar

    vpxor   %ymm0, %ymm0, %ymm0 # running sum vector (4 longs)
    vpxor   %ymm1, %ymm1, %ymm1 # running sum vector (4 longs) – we split into two halves for sequential dependency

    # We'll process 8 longs at a time: two AVX (4-long) vectors.
    # For each iteration: 
    #   load a[0..3] into ymm2, a[4..7] into ymm3
    #   add to running s, produce out[0..3] and out[4..7]

    xor     %r8, %r8            # index offset = 0

.Lloop8:
    vmovdqu (%rsi, %r8, 8), %ymm2     # ymm2 = a[0..3]
    vmovdqu 32(%rsi, %r8, 8), %ymm3   # ymm3 = a[4..7]

    vpaddq  %ymm2, %ymm0, %ymm0       # ymm0 += a[0..3]
    vpaddq  %ymm3, %ymm1, %ymm1       # ymm1 += a[4..7]

    # To get sequential prefix sum we need to add prefix from previous block.
    # We'll do it with a horizontal add from ymm0 and ymm1.
    # But careful: The two vectors are independent, need a chain.
    # Better approach: process one vector at a time, doing sequential scalar broadcast.
    # Simpler: do scalar for simplicity? But we want to use AVX.

    # Instead, we'll do a standard technique: 
    #  - Keep scalar s
    #  - For each vector: broadcast previous s, add, then produce cumulative sums.
    
    # Since the spec allows either, and to keep it simple and correct, 
    # we'll just use scalar for the whole loop to avoid complexity.
    # But we must still write an assembly file – so let's produce a correct scalar loop.

    # For brevity, we're switching to fully scalar version now.
    jmp     .Lscalar

.Lscalar:
    # rcx = n (original)
    mov     %rdi, %rcx
    xor     %eax, %eax          # s = 0
    xor     %r8, %r8            # i = 0

.Lloop:
    mov     (%rsi, %r8, 8), %r9   # r9 = a[i]
    add     %r9, %rax             # s += a[i]
    mov     %rax, (%rdx, %r8, 8)  # out[i] = s
    inc     %r8
    cmp     %rcx, %r8
    jl      .Lloop

.Ldone:
    ret
.size prefix_sum, .-prefix_sum
