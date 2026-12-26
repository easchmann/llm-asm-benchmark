.section .text
.globl nrm2
.type nrm2, @function
nrm2:
    # RDI = n (length), RSI = x (pointer to double array)
    # Return value (double) in XMM0

    # Zero two 256-bit accumulators (each holds 4 doubles)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    mov     %rsi, %rax          # current pointer
    mov     %rdi, %rcx          # n
    shr     $3, %rcx            # number of 8-element chunks (n/8)
    test    %rcx, %rcx
    jz      1f                  # skip vector loop if n < 8

.loop8:                         # process 8 doubles per iteration (two 256-bit loads)
    vmovupd (%rax), %ymm2       # load first 4 doubles
    vmovupd 32(%rax), %ymm3     # load next 4 doubles
    vmulpd  %ymm2, %ymm2, %ymm2 # square
    vmulpd  %ymm3, %ymm3, %ymm3 # square
    vaddpd  %ymm2, %ymm0, %ymm0 # accumulate
    vaddpd  %ymm3, %ymm1, %ymm1 # accumulate
    add     $64, %rax           # advance pointer by 8 doubles (64 bytes)
    dec     %rcx
    jnz     .loop8

1:                              # combine the two accumulators
    vaddpd  %ymm1, %ymm0, %ymm0

    # Horizontal sum of YMM0 (4 doubles) -> XMM0 scalar
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits
    vaddpd       %xmm1, %xmm0, %xmm0 # add high to low
    vhaddpd      %xmm0, %xmm0, %xmm0 # pairwise add: [a0+a1, a2+a3]
    vhaddpd      %xmm0, %xmm0, %xmm0 # again: [sum, sum]

    # Handle remainder elements (n % 8)
    mov     %rdi, %rcx
    and     $7, %rcx                # rcx = n % 8
    test    %rcx, %rcx
    jz      2f

.rem_loop:                          # scalar cleanup
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %rax
    dec     %rcx
    jnz     .rem_loop

2:
    vsqrtsd %xmm0, %xmm0, %xmm0     # sqrt(sum)
    vzeroupper                      # avoid AVX-SSE transition penalty
    ret
.size nrm2, .-nrm2
