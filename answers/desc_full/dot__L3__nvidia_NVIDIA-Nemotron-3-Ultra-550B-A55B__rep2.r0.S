.section .text
.globl dot
.type dot, @function

dot:
    # Arguments:
    #   RDI = n (long)
    #   RSI = x (const double*)
    #   RDX = y (const double*)
    # Returns: XMM0 = sum(x[i] * y[i]) for i=0..n-1

    # Vector accumulator (4 doubles)
    vxorpd  %ymm0, %ymm0, %ymm0

    # Compute number of full 4-element chunks
    mov     %rdi, %rcx
    shr     $2, %rcx              # rcx = n / 4
    jz      .Lscalar              # if n < 4, skip vector loop

    # Vector loop: process 4 doubles per iteration
.Lvector:
    vmovupd (%rsi), %ymm1         # load 4 doubles from x
    vmovupd (%rdx), %ymm2         # load 4 doubles from y
    vmulpd  %ymm2, %ymm1, %ymm1   # ymm1 = x * y
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate
    add     $32, %rsi             # advance x by 4*8 = 32 bytes
    add     $32, %rdx             # advance y by 32 bytes
    dec     %rcx
    jnz     .Lvector

    # Process remaining elements (n % 4)
.Lscalar:
    mov     %rdi, %rcx
    and     $3, %rcx              # rcx = n % 4
    jz      .Lreduce

    # Scalar accumulator
    vxorpd  %xmm1, %xmm1, %xmm1
.Lscalar_loop:
    vmovsd  (%rsi), %xmm2
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscalar_loop

    # Add scalar sum to the first lane of vector accumulator
    vaddsd  %xmm1, %xmm0, %xmm0

    # Reduce 4 doubles in ymm0 to a single double in xmm0
.Lreduce:
    vextractf128 $1, %ymm0, %xmm2  # high 128 bits (2 doubles)
    vaddpd  %xmm2, %xmm0, %xmm0    # add high to low -> 2 doubles in xmm0
    vhaddpd %xmm0, %xmm0, %xmm0    # horizontal add -> result in low 64 bits of xmm0

    ret

.size dot, .-dot
