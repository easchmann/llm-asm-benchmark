# nrm2: compute sqrt(sum(x[i]^2)) for i in [0, n)
# double nrm2(long n, const double *x)
# System V ABI: rdi = n, rsi = x, return in xmm0

.section .text
.globl nrm2
.type nrm2, @function

nrm2:
    # rdi = n (count), rsi = pointer to x
    movq    %rdi, %rax          # rax = n (scratch for loop)
    testq   %rax, %rax
    je      .Ldone_nrm2         # n == 0 shouldn't happen per spec, but be safe

    # Initialize s = 0.0 in xmm0
    xorps   %xmm0, %xmm0       # s = 0.0

    # We will loop over elements, accumulating x[i]*x[i]
    # Use a simple scalar loop for clarity and correctness.
    
    # We'll use %rcx as the index counter
    movq    $0, %rcx           # index = 0

.Lloop_nrm2:
    # Load x[index]
    movsd   (%rsi, %rcx, 8), %xmm1   # xmm1 = x[index]
    # Compute x[index] * x[index]
    mulsd   %xmm1, %xmm1             # xmm1 = x[index]^2
    # Add to s
    addsd   %xmm1, %xmm0             # s += x[index]^2
    
    # Increment index
    incq    %rcx
    # Check if we're done
    cmpq    %rax, %rcx
    jl      .Lloop_nrm2              # loop while index < n

.Ldone_nrm2:
    # Compute square root of s
    sqrtsd  %xmm0, %xmm0            # xmm0 = sqrt(s)
    
    ret

.size nrm2, .-nrm2
