    .text
    .globl nrm2
nrm2:
    # xmm0 will hold the running total of squares
    vxorpd %xmm0, %xmm0, %xmm0

    # If n < 4, skip the vectorized loop
    cmp $4, %rdi
    jl .Ltail

    # ymm1 accumulates sums for 4 doubles at a time
    vxorpd %ymm1, %ymm1, %ymm1

.Lvector_loop:
    # While n >= 4, process 4 doubles
    cmp $4, %rdi
    jl .Lvector_done
    vmovupd (%rsi), %ymm2       # load 4 doubles
    vmulpd %ymm2, %ymm2, %ymm2  # square each
    vaddpd %ymm1, %ymm2, %ymm1  # add to accumulator
    add $32, %rsi               # advance pointer by 32 bytes
    sub $4, %rdi                # n -= 4
    jmp .Lvector_loop

.Lvector_done:
    # Reduce 4 lanes to one scalar and add to xmm0
    vextractf128 $1, %ymm1, %xmm2   # high 128 bits (elements 2,3)
    vaddpd %xmm1, %xmm2, %xmm1      # pairwise add -> [0+2, 1+3]
    vhaddpd %xmm1, %xmm1, %xmm1     # horizontal add -> single sum
    vaddsd %xmm1, %xmm0, %xmm0      # add vector result to total

.Ltail:
    # Handle remaining n < 4 elements
    test %rdi, %rdi
    jle .Ldone
.Ltail_loop:
    movsd (%rsi), %xmm2         # load one double
    mulsd %xmm2, %xmm2          # square
    addsd %xmm2, %xmm0          # add to total
    add $8, %rsi                # advance by 8 bytes
    dec %rdi
    jnz .Ltail_loop

.Ldone:
    sqrtsd %xmm0, %xmm0         # result = sqrt(total)
    ret
