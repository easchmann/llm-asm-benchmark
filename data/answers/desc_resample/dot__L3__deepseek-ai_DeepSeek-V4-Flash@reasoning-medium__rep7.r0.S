.text
.globl dot
dot:
    # Initialize accumulators to zero
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    # Check if n >= 8
    cmpq $8, %rdi
    jl .Lcheck4

.Lloop8:
    # Process 8 elements: two 4-element chunks
    vmovupd (%rsi), %ymm6
    vmovupd (%rdx), %ymm7
    vmulpd %ymm7, %ymm6, %ymm6
    vaddpd %ymm6, %ymm2, %ymm2

    vmovupd 32(%rsi), %ymm8
    vmovupd 32(%rdx), %ymm9
    vmulpd %ymm9, %ymm8, %ymm8
    vaddpd %ymm8, %ymm3, %ymm3

    add $64, %rsi
    add $64, %rdx
    sub $8, %rdi
    cmpq $8, %rdi
    jge .Lloop8

.Lcheck4:
    # Process 4 elements if n >= 4
    cmpq $4, %rdi
    jl .Lcombine

    vmovupd (%rsi), %ymm6
    vmovupd (%rdx), %ymm7
    vmulpd %ymm7, %ymm6, %ymm6
    vaddpd %ymm6, %ymm2, %ymm2

    add $32, %rsi
    add $32, %rdx
    sub $4, %rdi

.Lcombine:
    # Combine accumulators and reduce horizontally
    vaddpd %ymm2, %ymm3, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Handle remaining elements (0..3) with scalar code
    test %rdi, %rdi
    jz .Ldone

.Lscalar:
    movsd (%rsi), %xmm6
    movsd (%rdx), %xmm7
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm0
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .Lscalar

.Ldone:
    vzeroupper
    ret
