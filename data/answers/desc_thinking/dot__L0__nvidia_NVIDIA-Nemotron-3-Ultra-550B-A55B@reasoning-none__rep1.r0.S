.globl dot
.type dot, @function
dot:
    # rdi = n (long)
    # rsi = x (const double*)
    # rdx = y (const double*)
    # Return value in xmm0

    xorl %eax, %eax          # i = 0
    xorpd %xmm0, %xmm0       # sum0 = 0.0
    xorpd %xmm1, %xmm1       # sum1 = 0.0
    xorpd %xmm2, %xmm2       # sum2 = 0.0
    xorpd %xmm3, %xmm3       # sum3 = 0.0

    testq %rdi, %rdi
    jle .Lreturn             # if n <= 0 return 0 (though n >= 1 per spec)

.Loop_vec:
    # Process 4 elements per iteration (4 * 8 = 32 bytes)
    cmpq %rdi, %rax
    jge .Lcleanup

    # Load 2 doubles from x and y
    vmovupd (%rsi,%rax,8), %xmm4
    vmovupd (%rdx,%rax,8), %xmm5
    # Multiply
    vmulpd %xmm5, %xmm4, %xmm4
    # Accumulate
    vaddpd %xmm4, %xmm0, %xmm0

    # Next 2 elements
    addq $2, %rax
    cmpq %rdi, %rax
    jge .Lcleanup

    vmovupd (%rsi,%rax,8), %xmm4
    vmovupd (%rdx,%rax,8), %xmm5
    vmulpd %xmm5, %xmm4, %xmm4
    vaddpd %xmm4, %xmm1, %xmm1

    addq $2, %rax
    jmp .Loop_vec

.Lcleanup:
    # Horizontal sum of vector accumulators
    vaddpd %xmm1, %xmm0, %xmm0
    vaddpd %xmm2, %xmm0, %xmm0
    vaddpd %xmm3, %xmm0, %xmm0

    # Extract high 64 bits and add to low 64 bits
    vhaddpd %xmm0, %xmm0, %xmm0

    # Process remaining elements (0 or 1 since we step by 4, but loop steps by 2+2=4)
    # Actually the loop above steps by 4 total (2+2).
    # Remaining: n % 4 elements.
    cmpq %rdi, %rax
    jge .Lreturn

.Lscalar_loop:
    vmovsd (%rsi,%rax,8), %xmm4
    vmulsd (%rdx,%rax,8), %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0
    addq $1, %rax
    cmpq %rdi, %rax
    jl .Lscalar_loop

.Lreturn:
    ret
.size dot, .-dot
