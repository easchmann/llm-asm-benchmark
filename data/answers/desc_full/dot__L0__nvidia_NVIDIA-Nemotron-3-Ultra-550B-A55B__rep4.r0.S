.section .text
.globl dot
.type dot, @function
dot:
    # RDI = n (long)
    # RSI = x (const double *)
    # RDX = y (const double *)
    # Return: XMM0 = double

    # Zero two YMM accumulators
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5

    # Main vector loop: process 8 doubles (64 bytes) per iteration
    mov     %rdi, %rax            # rax = n
    shr     $3, %rax              # rax = n / 8
    jz      .Lremainder           # if n < 8, skip vector loop

.Lvector_loop:
    # Load 4 doubles from x and y (first half)
    vmovupd (%rsi), %ymm0
    vmovupd (%rdx), %ymm1
    # Load next 4 doubles from x and y (second half)
    vmovupd 32(%rsi), %ymm2
    vmovupd 32(%rdx), %ymm3

    # Multiply and accumulate (AVX2 vmulpd + vaddpd)
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm5, %ymm5

    # Advance pointers by 8 doubles (64 bytes)
    add     $64, %rsi
    add     $64, %rdx
    dec     %rax
    jnz     .Lvector_loop

    # Combine the two partial accumulators
    vaddpd  %ymm5, %ymm4, %ymm4

.Lremainder:
    # Handle remaining n % 8 elements (0 to 7)
    mov     %rdi, %rcx            # rcx = n
    and     $7, %rcx              # rcx = n % 8
    jz      .Lhsum                # no remainder

.Lscalar_loop:
    vmovsd  (%rsi), %xmm0         # load x[i]
    vmovsd  (%rdx), %xmm1         # load y[i]
    vmulsd  %xmm1, %xmm0, %xmm0   # xmm0 = x[i] * y[i]
    vaddsd  %xmm0, %xmm4, %xmm4   # accumulate into low 64 bits of ymm4
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscalar_loop

.Lhsum:
    # Horizontal sum of 4 doubles in ymm4 -> xmm0
    # ymm4 = [s0, s1, s2, s3]
    vextractf128 $1, %ymm4, %xmm1     # xmm1 = [s2, s3]
    vaddpd       %xmm1, %xmm4, %xmm4  # xmm4 = [s0+s2, s1+s3]
    vhaddpd      %xmm4, %xmm4, %xmm4  # xmm4 = [sum, sum]
    vmovsd       %xmm4, %xmm0         # return low 64 bits

    ret
.size dot, .-dot
