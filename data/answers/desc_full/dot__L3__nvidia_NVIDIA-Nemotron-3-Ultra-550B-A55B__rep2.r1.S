.section .text
.globl dot
.type dot, @function

dot:
    # Arguments:
    #   RDI = n (long)
    #   RSI = x (const double*)
    #   RDX = y (const double*)
    # Returns: XMM0 = sum(x[i] * y[i]) for i=0..n-1

    # Zero accumulator (2 doubles)
    vxorpd  %xmm0, %xmm0, %xmm0

    # Compute number of 2-element chunks
    mov     %rdi, %rcx
    shr     $1, %rcx              # rcx = n / 2
    jz      .Lscalar              # if n < 2, skip vector loop

    # Vector loop: process 2 doubles per iteration
.Lvector:
    vmovupd (%rsi), %xmm1         # load 2 doubles from x
    vmovupd (%rdx), %xmm2         # load 2 doubles from y
    vmulpd  %xmm2, %xmm1, %xmm1   # xmm1 = x * y
    vaddpd  %xmm1, %xmm0, %xmm0   # accumulate
    add     $16, %rsi             # advance x by 2*8 = 16 bytes
    add     $16, %rdx             # advance y by 16 bytes
    dec     %rcx
    jnz     .Lvector

    # Process remaining element (n % 2)
.Lscalar:
    mov     %rdi, %rcx
    and     $1, %rcx              # rcx = n % 2
    jz      .Lreduce

    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0   # add to first lane of accumulator

    # Reduce 2 doubles in xmm0 to a single double in xmm0
.Lreduce:
    vhaddpd %xmm0, %xmm0, %xmm0   # horizontal add -> result in low 64 bits

    ret

.size dot, .-dot
