.section .text
.globl dot
.type dot, @function
dot:
    # Arguments:
    # RDI = n (long)
    # RSI = x (const double*)
    # RDX = y (const double*)
    # Return: XMM0 = double

    testq %rdi, %rdi
    jle .Lreturn_zero

    # Main loop: 16 elements per iteration (4 YMM accumulators)
    movq %rdi, %rcx
    shrq $4, %rcx          # n / 16
    je .Lremainder_4

    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

.Lloop16:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm4
    vmovupd 64(%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm4
    vmovupd 96(%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3

    addq $128, %rsi
    addq $128, %rdx
    decq %rcx
    jne .Lloop16

    # Accumulate partial sums
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0

.Lremainder_4:
    # Process remaining elements in chunks of 4 (1 YMM)
    movq %rdi, %rcx
    andq $15, %rcx         # n % 16
    shrq $2, %rcx          # / 4
    je .Lhsum

.Lloop4:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdx), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    addq $32, %rsi
    addq $32, %rdx
    decq %rcx
    jne .Lloop4

.Lhsum:
    # Horizontal sum of ymm0 (4 doubles) -> xmm0
    vextractf128 $1, %ymm0, %xmm1   # High 128 bits
    vaddpd %xmm1, %xmm0, %xmm0      # Add high to low
    vhaddpd %xmm0, %xmm0, %xmm0     # Add the two doubles in xmm0

.Lscalar:
    # Process remaining 0-3 elements
    movq %rdi, %rcx
    andq $3, %rcx
    je .Ldone

    cmpq $1, %rcx
    je .Lsc1
    cmpq $2, %rcx
    je .Lsc2

.Lsc3:
    vmovsd (%rsi), %xmm1
    vmulsd (%rdx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rsi
    addq $8, %rdx

.Lsc2:
    vmovsd (%rsi), %xmm1
    vmulsd (%rdx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rsi
    addq $8, %rdx

.Lsc1:
    vmovsd (%rsi), %xmm1
    vmulsd (%rdx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

.Ldone:
    ret

.Lreturn_zero:
    vxorpd %xmm0, %xmm0, %xmm0
    ret

.size dot, .-dot
