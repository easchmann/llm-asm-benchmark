# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# Function: double dot(long n, const double *x, const double *y)
# Compute dot product: sum over i of x[i] * y[i]

.text
.globl dot
.type dot, @function

dot:
    # System V calling convention for x86-64:
    # rdi = n (long, 64-bit integer)
    # rsi = x (pointer to first vector)
    # rdx = y (pointer to second vector)
    # Return value in xmm0 (double)

    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # %rdi = n, %rsi = x, %rdx = y
    movq %rdi, %r13       # r13 = n
    movq %rsi, %r12       # r12 = x pointer
    movq %rdx, %r14       # r14 = y pointer

    # Initialize sum accumulator to 0.0
    xorpd %xmm0, %xmm0

    # Check if n is 0
    testq %r13, %r13
    je .Ldone

    # Compute number of iterations for 2-element groups
    movq %r13, %rax
    shrq $1, %rax         # rax = n / 2

    # Main loop: process 2 doubles at a time using SSE2
.Lloop:
    testq %rax, %rax
    je .Ltail

    # Load 2 doubles from x
    movupd (%r12), %xmm2
    # Load 2 doubles from y
    movupd (%r14), %xmm3

    # Multiply and add to accumulator
    mulpd %xmm3, %xmm2
    addpd %xmm2, %xmm0

    # Advance pointers by 16 bytes (2 * 8)
    addq $16, %r12
    addq $16, %r14

    # Decrement loop counter
    decq %rax
    jmp .Lloop

.Ltail:
    # Handle remaining element (0 or 1)
    movq %r13, %rax
    andq $1, %rax         # rax = n % 2
    testq %rax, %rax
    je .Lfinalize

    # Handle 1 remaining element using scalar operations
    movsd (%r12), %xmm2
    movsd (%r14), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0

    addq $8, %r12
    addq $8, %r14

.Lfinalize:
    # Reduce the 2 accumulator values to a single double
    # xmm0 contains [s0, s1]
    # We need to sum both lanes: s0 + s1

    # Extract the second double and add to the first
    # shufpd $1, %xmm0, %xmm1 creates xmm1 = [s1, s0]
    shufpd $1, %xmm0, %xmm1
    addsd %xmm1, %xmm0

    # Clean up
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    ret

.Ldone:
    # n was 0, return 0.0 (xmm0 is already 0)
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size dot, .-dot
