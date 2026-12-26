.globl nrm2
.text

nrm2:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    #   rdi = n
    #   rsi = x

    # Initialize accumulator to 0.0
    xorps %xmm0, %xmm0

    # If n == 0 (safety), return 0.0
    testq %rdi, %rdi
    jz  .Lreturn_zero

    # Compute vector_count = n >> 1
    movq %rdi, %rax
    shrq $1, %rax          # rax = n / 2
    movq %rax, %rbx        # rbx = vector_count

    # Compute remaining = n & 1
    movq %rdi, %r13
    andq $1, %r13          # r13 = n % 2

    # Set pointer to x
    movq %rsi, %r12

    # Vector loop (process 2 doubles per iteration)
    testq %rbx, %rbx
    jz  .Lskip_vector

    xorq %rcx, %rcx        # loop counter = 0
.Lvector_loop:
    movupd (%r12), %xmm1   # load 2 doubles
    mulpd %xmm1, %xmm1     # square each
    addpd %xmm1, %xmm0     # accumulate
    addq $16, %r12         # advance 16 bytes
    incq %rcx
    cmpq %rbx, %rcx
    jb  .Lvector_loop

.Lskip_vector:

    # Scalar tail (if remaining == 1)
    testq %r13, %r13
    jz  .Lskip_tail

    movsd (%r12), %xmm1    # load 1 double
    mulsd %xmm1, %xmm1     # square
    addsd %xmm1, %xmm0     # accumulate

.Lskip_tail:

    # Horizontal sum: add the two lanes of xmm0
    movhlps %xmm0, %xmm1   # xmm1[0] = xmm0[1], xmm1[1] = xmm0[0]
    addsd %xmm1, %xmm0     # xmm0[0] = xmm0[0] + xmm1[0]

    # Square root
    sqrtsd %xmm0, %xmm0

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.Lreturn_zero:
    # xmm0 is already 0.0
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
