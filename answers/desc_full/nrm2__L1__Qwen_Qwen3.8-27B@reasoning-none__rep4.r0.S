# x86-64 Linux, System V calling convention
# double nrm2(long n, const double *x)
# Compute sqrt(sum_{i=0}^{n-1} x[i] * x[i])

.text
.globl nrm2
.type nrm2, @function

nrm2:
    # %rdi = n, %rsi = x
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12      # r12 = n
    movq %rsi, %r13      # r13 = x

    # If n == 0, return 0
    cmpq $0, %r12
    je .Lreturn_zero

    # Accumulate sum of squares in xmm0 (lower double, upper zero)
    xorps %xmm0, %xmm0   # xmm0 = 0.0
    xorps %xmm1, %xmm1   # xmm1 = 0.0 (will use as accumulator)

    # Use xmm1 as accumulator, xmm0 as temp
    movq $0, %r14        # r14 = index

.Lloop:
    # Load x[r14]
    leaq (%r13, %r14, 8), %rax
    movsd (%rax), %xmm0  # xmm0 = x[r14]

    # Square it
    mulsd %xmm0, %xmm0   # xmm0 = x[r14] * x[r14]

    # Add to accumulator
    addsd %xmm0, %xmm1   # xmm1 += x[r14] * x[r14]

    incq %r14
    cmpq %r12, %r14
    jl .Lloop

    # Compute sqrt
    sqrtsd %xmm1, %xmm0  # xmm0 = sqrt(xmm1)

    movq %r14, %rax
    # Clean up and return in xmm0
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret

.Lreturn_zero:
    xorps %xmm0, %xmm0
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret

.size nrm2, .-nrm2
