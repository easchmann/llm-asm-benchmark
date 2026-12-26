.text
.globl nrm2
.type nrm2, @function

nrm2:
    # nrm2(long n, const double *x)
    # rdi = n, rsi = x
    # Return in xmm0: sqrt(sum(x[i]^2))

    pushq %rbx
    pushq %r12
    pushq %r13

    movq %rdi, %r12      # n
    movq %rsi, %r13      # x pointer

    # Handle n == 0 case
    cmpq $0, %r12
    je .nrm2_zero

    # Initialize sum = 0.0
    xorpd %xmm0, %xmm0

    # Loop counter
    movq %r12, %rcx

.nrm2_loop:
    # Load x[i]
    movsd (%r13), %xmm1
    
    # Compute x[i]^2
    mulsd %xmm1, %xmm1
    
    # Add to sum
    addsd %xmm1, %xmm0
    
    # Increment pointer and decrement counter
    addq $8, %r13
    decq %rcx
    jne .nrm2_loop

    # Compute sqrt(sum)
    sqrtsd %xmm0, %xmm0

    popq %r13
    popq %r12
    popq %rbx
    ret

.nrm2_zero:
    popq %r13
    popq %r12
    popq %rbx
    xorpd %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
