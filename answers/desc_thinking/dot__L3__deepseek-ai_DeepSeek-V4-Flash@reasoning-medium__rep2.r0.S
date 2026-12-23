    .text
    .globl dot
    .type dot, @function
dot:
    # System V AMD64: rdi = n, rsi = x, rdx = y
    # Return result in xmm0

    xorps %xmm0, %xmm0                  # scalar sum for remainder
    vxorpd %ymm2, %ymm2, %ymm2          # vector accumulator 1
    vxorpd %ymm3, %ymm3, %ymm3          # vector accumulator 2

    mov %rdi, %rax
    shr $3, %rax                        # number of 8-element blocks
    test %rax, %rax
    jz .Lhandle_remainder

.Lloop8:
    # First 4 elements
    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2

    # Second 4 elements
    vmovupd 32(%rsi), %ymm0
    vmovupd 32(%rdx), %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm3, %ymm3

    addq $64, %rsi
    addq $64, %rdx
    decq %rax
    jnz .Lloop8

    # Combine accumulators and reduce to scalar
    vaddpd %ymm3, %ymm2, %ymm2          # 4 partial sums in ymm2
    vextractf128 $1, %ymm2, %xmm1       # high 128 bits
    vaddpd %xmm1, %xmm2, %xmm0          # two partial sums
    vhaddpd %xmm0, %xmm0, %xmm0         # total sum in low double

.Lhandle_remainder:
    mov %rdi, %rax
    and $7, %rax                        # remainder = n % 8
    test %rax, %rax
    jz .Ldone

.Lremainder:
    vmovsd (%rsi), %xmm1
    vmulsd (%rdx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rsi
    addq $8, %rdx
    decq %rax
    jnz .Lremainder

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot
