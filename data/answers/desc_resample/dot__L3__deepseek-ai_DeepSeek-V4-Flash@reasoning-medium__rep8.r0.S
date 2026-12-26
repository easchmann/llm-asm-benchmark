    .text
    .globl dot

# double dot(long n, const double *x, const double *y)
# rdi = n, rsi = x, rdx = y
# returns result in xmm0 (low 64 bits)
dot:
    # Zero the vector accumulator (4 doubles)
    vxorpd %ymm0, %ymm0, %ymm0

    # Process 4 elements per iteration if n >= 4
    movq %rdi, %r8          # r8 = n
    shrq $2, %r8            # r8 = n / 4
    testq %r8, %r8
    je .Lremainder

.Lloop:
    # Load 4 doubles from x and y
    vmovupd (%rsi), %ymm1   # ymm1 = x[i..i+3]
    vmovupd (%rdx), %ymm2   # ymm2 = y[i..i+3]
    # ymm1 = x * y
    vmulpd %ymm1, %ymm2, %ymm1
    # accumulate
    vaddpd %ymm1, %ymm0, %ymm0
    # advance pointers
    addq $32, %rsi
    addq $32, %rdx
    decq %r8
    jne .Lloop

.Lremainder:
    # Horizontally sum the vector accumulator
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = upper 2 doubles
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = [sum low+high, sum mid]
    vmovhlps %xmm0, %xmm0, %xmm1   # xmm1 low = xmm0 high 64 bits
    vaddsd %xmm1, %xmm0, %xmm0      # xmm0[0] = total of the 4 doubles

    # Handle remaining elements (n % 4)
    movq %rdi, %r8
    andq $3, %r8
    testq %r8, %r8
    je .Ldone

.Lremloop:
    movsd (%rsi), %xmm1     # load x
    movsd (%rdx), %xmm2     # load y
    mulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rsi
    addq $8, %rdx
    decq %r8
    jne .Lremloop

.Ldone:
    ret
