    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # returns sqrt(sum(x[i]^2)) in xmm0

    # Zero the 256-bit accumulator
    vxorpd %ymm0, %ymm0, %ymm0    # ymm0 = 0

    # Compute main loop count: n / 4
    movq %rdi, %rcx              # rcx = n
    shrq $2, %rcx                # rcx = n / 4 (integer division)

    # Main vector loop (4 doubles per iteration)
    testq %rcx, %rcx
    jz .tail                     # if n < 4, skip to tail

.Lmain_loop:
    vmovupd (%rsi), %ymm1        # load 4 doubles
    vmulpd %ymm1, %ymm1, %ymm1   # square each
    vaddpd %ymm1, %ymm0, %ymm0   # add to accumulator
    addq $32, %rsi               # advance by 4 doubles (32 bytes)
    decq %rcx
    jnz .Lmain_loop

    # Horizontal reduction of 4 partial sums in ymm0
    vextractf128 $1, %ymm0, %xmm1   # upper 128 bits
    vaddpd %xmm1, %xmm0, %xmm0      # add low and high 128-bit halves
    vshufpd $1, %xmm0, %xmm0, %xmm1 # shuffle: [x1,x0]
    vaddpd %xmm1, %xmm0, %xmm0      # result in low 64 bits

.tail:
    # Compute remainder: n % 4
    movq %rdi, %rcx
    andq $3, %rcx                  # rcx = n & 3 (remainder)

    testq %rcx, %rcx
    jz .done                       # if remainder == 0, done

.tail_loop:
    movsd (%rsi), %xmm1            # load one double
    mulsd %xmm1, %xmm1             # square it
    addsd %xmm1, %xmm0             # add to accumulator
    addq $8, %rsi                  # advance 1 double
    decq %rcx
    jnz .tail_loop

.done:
    # Compute square root
    sqrtsd %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
