.globl prefix_sum
.type prefix_sum, @function
.section .text
.align 16
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    testq   %rdi, %rdi
    jle     .Lreturn          # n <= 0 (should not happen per spec, but safe)

    # Vectorized loop: process 4 elements per iteration (256-bit YMM)
    # We need at least 4 elements to enter the vector loop.
    cmpq    $3, %rdi
    jle     .Lscalar_loop     # n <= 3 -> scalar

    xorl    %eax, %eax        # i = 0
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = running sums (broadcasted scalar)
    vxorpd  %ymm1, %ymm1, %ymm1   # ymm1 = prefix sums inside the vector (will be overwritten)

.Lvec_loop:
    # Load 4 elements from a
    vmovdqu (%rsi,%rax,8), %ymm1
    # Add running sum (broadcast in ymm0) to the loaded values
    vpaddq  %ymm0, %ymm1, %ymm1
    # Compute inclusive scan (prefix sum) inside ymm1
    # Step 1: add adjacent pairs (lane + lane<<1)
    vpslldq $8, %ymm1, %ymm2
    vpaddq  %ymm1, %ymm2, %ymm1
    # Step 2: add groups of 4 (lane + lane<<2) -> effectively adds 2nd element to 4th
    vpslldq $16, %ymm1, %ymm2
    vpaddq  %ymm1, %ymm2, %ymm1
    # Now ymm1 holds [a0+s, a0+a1+s, a0+a1+a2+s, a0+a1+a2+a3+s]
    # Store to out
    vmovdqu %ymm1, (%rdx,%rax,8)

    # Update running sum for next iteration: last element of ymm1
    # Extract high 64 bits of high 128-bit lane (element 3)
    vextracti128 $1, %ymm1, %xmm2
    vpextrq    $1, %xmm2, %r8
    vmovq      %r8, %xmm0        # broadcast new running sum to ymm0
    vpbroadcastq %xmm0, %ymm0

    addq    $4, %rax
    cmpq    %rdi, %rax
    jl      .Lvec_loop

    # Scalar cleanup for remaining elements (n % 4)
    movq    %r8, %rcx            # rcx = running sum s
.Lscalar_loop:
    cmpq    %rdi, %rax
    jge     .Lreturn
    movq    (%rsi,%rax,8), %r8
    addq    %rcx, %r8
    movq    %r8, (%rdx,%rax,8)
    movq    %r8, %rcx
    incq    %rax
    jmp     .Lscalar_loop

.Lreturn:
    vzeroupper
    ret
.size prefix_sum, .-prefix_sum
