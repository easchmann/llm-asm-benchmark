.globl nrm2
nrm2:
    # rdi = n, rsi = x
    # xmm0 accumulates vector sum, xmm3 accumulates scalar remainder

    xorps %xmm0, %xmm0          # vector accumulator = 0
    xorps %xmm3, %xmm3          # scalar accumulator = 0

    movq %rdi, %rax             # rax = n
    andq $-4, %rax              # rax = n & ~3 (elements for vector loop)
    jz .Lremainder              # if 0, skip main loop

    # vector loop: process 4 doubles per iteration
    .Loop:
        vmovupd (%rsi), %ymm2   # load 4 doubles
        vmulpd %ymm2, %ymm2, %ymm1  # square them
        vaddpd %ymm1, %ymm0, %ymm0  # add to accumulator
        addq $32, %rsi          # advance pointer by 4*8 bytes
        subq $4, %rax
        jnz .Loop

    # reduce ymm0 to scalar in xmm0 (still holds vector sum)
    vextractf128 $1, %ymm0, %xmm2   # upper 128 bits
    vaddpd %xmm2, %xmm0, %xmm0      # combine halves
    # Now xmm0 = [a+b, c+d] (two doubles)
    vmovhlps %xmm0, %xmm0, %xmm2    # move high 64 bits to xmm2
    vaddsd %xmm2, %xmm0, %xmm0      # xmm0[0] = a+b+c+d
    # xmm0 now holds the total vector sum

    # remainder scalar elements
    .Lremainder:
        movq %rdi, %rax
        andq $3, %rax               # rax = n % 4
        jz .Ldone                   # if 0, no remainder

    .Lremloop:
        movsd (%rsi), %xmm1         # load scalar double
        mulsd %xmm1, %xmm1          # square
        addsd %xmm1, %xmm3          # add to scalar accumulator
        addq $8, %rsi
        decq %rax
        jnz .Lremloop

    .Ldone:
        addsd %xmm3, %xmm0          # add scalar remainder to vector sum
        sqrtsd %xmm0, %xmm0         # sqrt of total sum
        ret
