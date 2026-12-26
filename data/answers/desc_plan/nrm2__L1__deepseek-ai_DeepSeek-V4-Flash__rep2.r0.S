.globl nrm2
nrm2:
    # n in %rdi, x in %rsi
    # Return result in %xmm0
    vxorpd %ymm0, %ymm0, %ymm0      # accumulator = 0.0

    # Compute vector count = n / 4
    movq %rdi, %rcx                 # copy n
    shrq $2, %rcx                   # n / 4

    testq %rcx, %rcx
    jz .tail_loop

    # Vector loop: process 4 doubles per iteration
.Lvector_loop:
    vmovupd (%rsi), %ymm1           # load 4 doubles
    vmulpd %ymm1, %ymm1, %ymm2      # square each
    vaddpd %ymm2, %ymm0, %ymm0      # accumulate
    addq $32, %rsi                  # advance pointer by 32 bytes
    decq %rcx
    jnz .Lvector_loop

.tail_loop:
    # rem = n % 4
    movq %rdi, %rcx
    andq $3, %rcx                   # rem in %rcx
    testq %rcx, %rcx
    jz .reduce

.Lscalar_loop:
    movsd (%rsi), %xmm1             # load one double
    mulsd %xmm1, %xmm1              # square it
    addsd %xmm1, %xmm0              # add to accumulator (low 64-bit)
    addq $8, %rsi                   # advance 8 bytes
    decq %rcx
    jnz .Lscalar_loop

.reduce:
    # Reduce 4 partial sums in %ymm0 to scalar in %xmm0
    vextractf128 $1, %ymm0, %xmm3   # upper 2 doubles
    vaddpd %xmm3, %xmm0, %xmm0      # low + high → 2 doubles
    haddpd %xmm0, %xmm0             # horizontal add → 1 double
    vsqrtpd %xmm0, %xmm0            # square root
    ret
