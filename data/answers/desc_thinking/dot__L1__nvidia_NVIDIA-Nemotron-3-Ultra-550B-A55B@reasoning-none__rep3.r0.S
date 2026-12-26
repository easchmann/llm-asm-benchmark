    .text
    .p2align 4
    .globl dot
    .type dot, @function
dot:
    /* 
     * double dot(long n, const double *x, const double *y)
     * RDI = n (count)
     * RSI = x (pointer)
     * RDX = y (pointer)
     * Return: XMM0 = sum
     */
    
    testq   %rdi, %rdi
    jle     .Lreturn_zero

    vxorpd  %ymm0, %ymm0, %ymm0       # sum4 = 0 (4 doubles)
    vxorpd  %ymm1, %ymm1, %ymm1       # sum4_2 = 0 (for unrolling)

    movq    %rdi, %rcx                # rcx = n
    shrq    $4, %rcx                  # rcx = n / 4 (number of 4-element chunks)
    je      .Ltail                    # if n < 4, jump to tail

    .p2align 4
.Lvec_loop:
    vmovupd (%rsi), %ymm2             # load x[i..i+3]
    vmovupd (%rdx), %ymm3             # load y[i..i+3]
    vmovupd 32(%rsi), %ymm4           # load x[i+4..i+7]
    vmovupd 32(%rdx), %ymm5           # load y[i+4..i+7]

    vmulpd  %ymm3, %ymm2, %ymm2       # x*y
    vmulpd  %ymm5, %ymm4, %ymm4       # x*y

    vaddpd  %ymm2, %ymm0, %ymm0       # sum4 += prod
    vaddpd  %ymm4, %ymm1, %ymm1       # sum4_2 += prod

    addq    $64, %rsi                 # advance pointers by 4 doubles * 2 = 64 bytes
    addq    $64, %rdx
    decq    %rcx
    jne     .Lvec_loop

    # Horizontal add of the two YMM accumulators
    vaddpd  %ymm1, %ymm0, %ymm0       # sum4 += sum4_2
    
    # Horizontal add within ymm0: [a,b,c,d] -> [a+c, b+d, ...]
    vperm2f128 $0x1, %ymm0, %ymm0, %ymm1  # swap high/low 128-bit lanes
    vaddpd  %ymm1, %ymm0, %ymm0       # sum low + high
    
    # Now ymm0 = [a+c, b+d, a+c, b+d]
    # Extract high 64-bit of low 128-bit lane (b+d) and add to low 64-bit (a+c)
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = high 128 bits (which is [a+c, b+d])
    vaddsd  %xmm1, %xmm0, %xmm0       # xmm0[0] += xmm1[0] -> (a+c) + (b+d)

.Ltail:
    # Handle remaining elements (n % 8 * 2? No, we processed 8 per loop iter (4 per ymm * 2 accum))
    # Loop processed chunks of 8 doubles. Remaining count = original_n % 8.
    # rcx is 0. We need original n % 8.
    # rdi holds original n. We can compute remainder.
    andq    $7, %rdi                  # rdi = n % 8
    je      .Lreturn

    .p2align 4
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1             # load x[i]
    vmovsd  (%rdx), %xmm2             # load y[i]
    vmulsd  %xmm2, %xmm1, %xmm1       # x[i] * y[i]
    vaddsd  %xmm1, %xmm0, %xmm0       # sum += prod
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lscalar_loop

.Lreturn:
    vzeroupper
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size dot, .-dot
