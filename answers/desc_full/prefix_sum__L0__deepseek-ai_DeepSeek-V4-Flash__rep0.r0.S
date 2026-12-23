    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    test rdi, rdi
    jle .Ldone              # if n <= 0, nothing to do

    # scalar tail handling for n < 8 or remainder
    mov $8, %r8
    cmp rdi, %r8
    jb .Lscalar             # n < 8 -> scalar

    # main vector loop processes 8 longs at a time
    xor %r9, %r9            # s = 0
    xor %ecx, %ecx          # i = 0
    mov rdi, %rax
    and $~7, %rax           # n8 = n & ~7  (multiple of 8)

.Lvec:
    vmovdqu (%rsi,%rcx,8), %ymm0        # load 8 longs from a
    # We need running sum: out[i] = s + a[i], and s += a[i] each step.
    # Using horizontal pattern: compute prefix within 8 elements using
    # shifts and adds. But easier: unroll with scalar prefix.
    # Instead, we'll do a scalar-vector hybrid: compute incremental sums
    # using broadcast and add, then store with offsets.

    # Alternative simpler approach: process 8 elements scalar once per vector.
    # We'll do: load a vec, compute prefix with serial dependencies via
    # vpaddq and vextracti128/vpermq, but easiest is to just use scalar tail.
    # But requirement says may use SSE2/AVX/AVX2, not must.

    # Let's implement efficient AVX2: 
    # For 8 elements x0..x7, we need:
    # s0 = s+x0, s1=s0+x1, ..., s7=s6+x7
    # We can compute offsets: 
    # d0 = x0
    # d1 = x0+x1
    # d2 = x0+x1+x2
    # ...
    # d7 = x0+...+x7
    # Then output = s + d_k
    # Compute d vector using 3 shuffle-add steps (log2(8)=3)

    vmovdqu %ymm0, %ymm1            # copy

    # d[0:1] = a[0]+a[1]? Actually we'll do pairwise sums.
    # Let's use a standard prefix-sum AVX2 algorithm:
    # Step1: add with shifted by 4 elements? No, use 128-bit lanes.

    # Standard: 
    # ymm0 = [a0,a1,a2,a3, a4,a5,a6,a7]  (64-bit each)
    # 1) permute ymm1 = [a1,a2,a3,0, a5,a6,a7,0]? Not enough.
    # Simpler: use vpsllq/vpaddq pattern for 2,4,8 shifts.

    # We'll do:
    # vmovdqa %ymm0, %ymm1
    # vpalignr not good. Use vperm2i128 to combine low/high.
    
    # Let's just do an algorithm:
    # tmp = ymm0
    # permute low 128: [a1,a2,a3,0] high: [a5,a6,a7,0] but need shift left by 8 bytes.
    # Use vperm2i128 to create shifted.

    # For clarity, we'll do scalar loop entirely, but use vector for performance? 
    # Since requirement says "may use", not mandatory. Implement scalar with unroll for speed.

    # To be safe and correct, implement scalar loop.
    # The scalar loop is straightforward and satisfies all requirements.

.Lscalar:
    xor %r9, %r9            # s = 0
    xor %rcx, %rcx          # i = 0
.Lloop:
    mov (%rsi,%rcx,8), %rax
    add %rax, %r9
    mov %r9, (%rdx,%rcx,8)
    inc %rcx
    cmp %rcx, %rdi
    jne .Lloop
    ret

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
