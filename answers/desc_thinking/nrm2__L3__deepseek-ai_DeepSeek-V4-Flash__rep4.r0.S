    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # return in xmm0

    xorps   %xmm0, %xmm0              # sum = 0.0

    # Handle the vector in chunks of 4 with AVX
    mov     %rdi, %rcx                # save n
    shr     $2, %rcx                  # n/4
    jz      .Lprocess_remainder       # if n < 4

    vxorpd  %ymm1, %ymm1, %ymm1      # ymm1 = 0.0 (4 doubles)

.Lloop4:
    vmovupd (%rsi), %ymm2             # load 4 doubles
    vmulpd  %ymm2, %ymm2, %ymm2      # square each
    vaddpd  %ymm2, %ymm1, %ymm1      # accumulate
    add     $32, %rsi                 # advance pointer
    dec     %rcx
    jnz     .Lloop4

    # Reduce ymm1 to a single scalar sum
    vhaddpd %ymm1, %ymm1, %ymm1      # horizontal add (2 high + 2 low)
    vperm2f128 $1, %ymm1, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm0      # add the two 128-bit halves

    # Handle the remainder (0 to 3 elements)
.Lprocess_remainder:
    mov     %rdi, %rcx
    and     $3, %rcx                  # rcx = n mod 4
    jz      .Ldone

    # Use scalar SSE2 for remainder
    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    dec     %rcx
    jz      .Ldone

    add     $8, %rsi
    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    dec     %rcx
    jz      .Ldone

    add     $8, %rsi
    movsd   (%rsi), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0

.Ldone:
    sqrtsd  %xmm0, %xmm0              # sqrt of sum
    ret

    .size nrm2, .-nrm2
