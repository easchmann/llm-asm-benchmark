.section .text
.globl dot
.type dot, @function

dot:
    # double dot(long n, const double *x, const double *y)
    # rdi = n, rsi = x, rdx = y
    # Return value in xmm0

    vxorpd   %ymm0, %ymm0, %ymm0       # vector accumulator = 0
    vxorpd   %xmm1, %xmm1, %xmm1       # scalar accumulator = 0

    movq     %rdi, %rax                # rax = n
    movq     %rax, %rcx
    shrq     $2, %rcx                  # rcx = n / 4 (number of vector iterations)
    testq    %rcx, %rcx
    jz       2f                        # skip vector loop if n < 4

1:  # Vector loop: process 4 doubles per iteration
    vmovupd  (%rsi), %ymm1             # load 4 doubles from x
    vmovupd  (%rdx), %ymm2             # load 4 doubles from y
    vmulpd   %ymm2, %ymm1, %ymm1       # ymm1 = x * y
    vaddpd   %ymm1, %ymm0, %ymm0       # accumulate in ymm0
    addq     $32, %rsi                 # advance x pointer by 4*8 bytes
    addq     $32, %rdx                 # advance y pointer by 4*8 bytes
    decq     %rcx
    jnz      1b

2:  # Reduce vector accumulator (ymm0) to a scalar and add to xmm1
    vextractf128 $1, %ymm0, %xmm2      # xmm2 = high 128 bits (elements 2,3)
    vextractf128 $0, %ymm0, %xmm3      # xmm3 = low 128 bits (elements 0,1)
    vaddpd   %xmm2, %xmm3, %xmm3       # xmm3 = [e0+e2, e1+e3]
    vhaddpd  %xmm3, %xmm3, %xmm3       # xmm3 = [sum, sum]
    vaddsd   %xmm3, %xmm1, %xmm1       # add vector sum to scalar accumulator

    # Handle remainder elements (n % 4)
    andq     $3, %rax                  # rax = n % 4
    testq    %rax, %rax
    jz       4f

3:  # Scalar loop for remaining 1-3 elements
    vmovsd   (%rsi), %xmm2
    vmulsd   (%rdx), %xmm2, %xmm2
    vaddsd   %xmm2, %xmm1, %xmm1
    addq     $8, %rsi
    addq     $8, %rdx
    decq     %rax
    jnz      3b

4:  # Final result in xmm0
    vmovsd   %xmm1, %xmm0
    vzeroupper
    ret

.size dot, .-dot
