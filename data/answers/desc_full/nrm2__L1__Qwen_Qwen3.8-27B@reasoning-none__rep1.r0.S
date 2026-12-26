.text
.globl nrm2
.type nrm2, @function

nrm2:
    # nrm2(long n, const double *x)
    # %rdi = n
    # %rsi = x
    # return in %xmm0

    # Load n into a register for counting
    movq %rdi, %rcx      # rcx = n (counter)
    movq %rsi, %rdx      # rdx = pointer to x

    # Initialize sum to 0.0
    xorpd %xmm0, %xmm0   # xmm0 = 0.0 (sum)

    # Load the current pointer and set up loop
    # We'll loop n times, each time loading x[i], squaring, and adding

    # Use a simple scalar loop with SSE2
.Lloop_start:
    testq %rcx, %rcx
    jz .Lloop_end

    # Load x[i]
    movsd (%rdx), %xmm1   # xmm1 = x[i]

    # Multiply by itself
    mulpd %xmm1, %xmm1    # xmm1 = x[i] * x[i]

    # Add to sum
    addsd %xmm1, %xmm0    # xmm0 = s + x[i]*x[i]

    # Increment pointer and decrement counter
    addq $8, %rdx
    decq %rcx

    jmp .Lloop_start

.Lloop_end:
    # Compute square root of sum
    sqrtsd %xmm0, %xmm0   # xmm0 = sqrt(s)

    ret

.size nrm2, .-nrm2
