.globl nrm2
.type nrm2, @function

nrm2:
    # x86-64 System V: rdi = n, rsi = x
    # Returns xmm0 = sqrt(sum(x[i]^2))

    vxorpd %ymm0, %ymm0, %ymm0      # accumulator in ymm0 (4 doubles)
    xor %eax, %eax                  # i = 0

    # Handle n >= 8 using AVX2 (each iteration processes 4 doubles)
    cmp $4, %rdi
    jl .Lsmall                      # if n < 4, go scalar

    # Vector loop processing 4 doubles at a time
.Lloop:
    vmovupd (%rsi, %rax, 8), %ymm1  # load 4 doubles
    vmulpd %ymm1, %ymm1, %ymm1      # square them
    vaddpd %ymm1, %ymm0, %ymm0      # accumulate
    add $4, %rax
    sub $4, %rdi
    cmp $4, %rdi
    jge .Lloop                      # continue while n >= 4

    # Reduce ymm0 (4 lanes) to a single sum
    vextractf128 $1, %ymm0, %xmm1   # get high 2 doubles
    vaddpd %xmm1, %xmm0, %xmm0      # add to low 2
    vpermilpd $1, %xmm0, %xmm1      # swap doubles
    vaddsd %xmm1, %xmm0, %xmm0      # add to get single sum

    # If there are remaining elements (0-3), process them
    test %rdi, %rdi
    jz .Lsqrt                       # if none, go compute sqrt

.Lsmall:
    # Scalar loop for remaining elements
    vxorpd %xmm1, %xmm1, %xmm1      # scalar accumulator
.Lscalar:
    vmovsd (%rsi, %rax, 8), %xmm2   # load one double
    vmulsd %xmm2, %xmm2, %xmm2      # square
    vaddsd %xmm2, %xmm1, %xmm1      # accumulate
    inc %rax
    dec %rdi
    jnz .Lscalar

    # Add scalar sum to vector sum if needed
    test %rax, %rax                 # if we processed >= 4 elements, add
    jz .Lsqrt
    vaddsd %xmm1, %xmm0, %xmm0      # add to vector partial sum

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0     # square root
    vzeroupper                      # clear upper parts for return
    ret

.size nrm2, .-nrm2
