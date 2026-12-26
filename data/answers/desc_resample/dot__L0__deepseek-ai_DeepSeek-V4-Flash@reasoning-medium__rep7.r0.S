.text
.globl dot
.type dot, @function

# double dot(long n, const double *x, const double *y)
# System V AMD64 calling convention:
#   rdi = n, rsi = x, rdx = y
# return value in xmm0

dot:
    movq %rdi, %rcx            # rcx = n
    shrq $2, %rcx              # rcx = n / 4   (number of vector iterations)
    movq %rdi, %r8
    andq $3, %r8               # r8  = n % 4   (remainder)

    vxorpd %ymm0, %ymm0, %ymm0 # accumulator = 0.0

    testq %rcx, %rcx
    je .Lremainder_start       # if n < 4 skip vector loop

.Lvector_loop:
    vmovupd (%rsi), %ymm1      # load 4 doubles from x
    vmovupd (%rdx), %ymm2      # load 4 doubles from y
    vmulpd %ymm2, %ymm1, %ymm1 # ymm1 = x[0..3] * y[0..3]
    vaddpd %ymm1, %ymm0, %ymm0 # accumulate
    addq $32, %rsi
    addq $32, %rdx
    decq %rcx
    jnz .Lvector_loop

.Lremainder_start:
    # horizontal sum of the 4-lane accumulator
    vextractf128 $1, %ymm0, %xmm1  # high 128 bits → xmm1
    vaddpd %xmm1, %xmm0, %xmm0     # low128 + high128 (two lanes)
    vhaddpd %xmm0, %xmm0, %xmm0    # sum both lanes -> xmm0[0]

    testq %r8, %r8
    je .Ldone

.Lremainder_loop:
    movsd (%rsi), %xmm1
    movsd (%rdx), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    addq $8, %rdx
    decq %r8
    jnz .Lremainder_loop

.Ldone:
    ret

.size dot, .-dot
