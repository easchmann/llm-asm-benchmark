    .text
    .globl dot
    .type dot, @function

dot:
    # System V calling convention:
    # rdi = n, rsi = x, rdx = y
    # Returns in xmm0

    # Since n >= 1, we can start with scalar processing for alignment
    xorps %xmm0, %xmm0          # sum = 0.0

    # Process initial elements until x and y are 32-byte aligned
    test $31, %rsi              # check alignment of x
    jnz .align_x
    test $31, %rdx              # check alignment of y
    jz .aligned_loop

.align_x:
    movsd (%rsi), %xmm1         # load x[i]
    mulsd (%rdx), %xmm1         # multiply by y[i]
    addsd %xmm1, %xmm0          # add to sum
    inc %rdi                    # decrement count? Actually no, we need to track
    dec %rdi                    # (fall through approach)
    dec %rdi                    # n--
    add $8, %rsi                # advance pointers
    add $8, %rdx
    test $31, %rsi              # check alignment again
    jnz .align_x
    test $31, %rdx
    jnz .align_x

.aligned_loop:
    # Now both pointers are 32-byte aligned
    cmp $8, %rdi                # need at least 8 elements for AVX2
    jl .scalar_loop

    xorps %ymm0, %ymm0          # vector accumulator
    xorps %ymm1, %ymm1          # second vector accumulator

    # Process 8 elements at a time
    .p2align 4
.vector_loop:
    vmovupd (%rsi), %ymm2       # load 4 x[i]
    vmovupd (%rdx), %ymm3       # load 4 y[i]
    vmulpd %ymm3, %ymm2, %ymm4  # x[i] * y[i]
    vaddpd %ymm4, %ymm0, %ymm0  # accumulate

    vmovupd 32(%rsi), %ymm2     # load next 4 x[i]
    vmovupd 32(%rdx), %ymm3     # load next 4 y[i]
    vmulpd %ymm3, %ymm2, %ymm4  # x[i] * y[i]
    vaddpd %ymm4, %ymm1, %ymm1  # accumulate

    sub $8, %rdi                # process 8 elements
    add $64, %rsi               # advance pointers by 64 bytes
    add $64, %rdx
    cmp $16, %rdi               # enough for another 8?
    jge .vector_loop

    vaddpd %ymm1, %ymm0, %ymm0  # combine accumulators
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0 # horizontal add
    vmovsd %xmm0, %xmm0, %xmm0  # ensure upper part zero
    # Now xmm0 contains the sum from vector part

    # Handle remaining elements
    cmp $0, %rdi
    je .done

.scalar_loop:
    movsd (%rsi), %xmm1
    mulsd (%rdx), %xmm1
    addsd %xmm1, %xmm0
    dec %rdi
    add $8, %rsi
    add $8, %rdx
    jnz .scalar_loop

.done:
    # xmm0 already contains the result
    ret
    .size dot, .-dot
