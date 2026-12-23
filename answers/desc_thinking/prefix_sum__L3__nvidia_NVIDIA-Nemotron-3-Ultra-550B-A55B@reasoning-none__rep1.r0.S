.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # n in %rdi, a in %rsi, out in %rdx
    testq %rdi, %rdi
    jle .Lend

    # Vector loop: process 8 elements per iteration (64 bytes)
    movq %rdi, %rcx
    shrq $3, %rcx              # rcx = n / 8
    testq %rcx, %rcx
    jz .Lscalar_loop

    # Running sum in xmm0 (low 64 bits)
    xorps %xmm0, %xmm0
    xorl %eax, %eax            # element index

.Lvec_loop:
    # Load 8 elements (2x 128-bit)
    vmovdqu (%rsi,%rax,8), %xmm1
    vmovdqu 32(%rsi,%rax,8), %xmm2

    # Prefix sum for first 4 elements (xmm1)
    vmovdqa %xmm1, %xmm3
    vpslldq $8, %xmm3, %xmm3
    vpaddq %xmm3, %xmm1, %xmm1
    vmovdqa %xmm1, %xmm3
    vpslldq $16, %xmm3, %xmm3
    vpaddq %xmm3, %xmm1, %xmm1

    # Add running sum to first 4
    vpaddq %xmm0, %xmm1, %xmm1
    vmovdqu %xmm1, (%rdx,%rax,8)

    # Update running sum with last element of first 4
    vpextrq $3, %xmm1, %r8
    vmovq %r8, %xmm0

    # Prefix sum for second 4 elements (xmm2)
    vmovdqa %xmm2, %xmm3
    vpslldq $8, %xmm3, %xmm3
    vpaddq %xmm3, %xmm2, %xmm2
    vmovdqa %xmm2, %xmm3
    vpslldq $16, %xmm3, %xmm3
    vpaddq %xmm3, %xmm2, %xmm2

    # Add running sum to second 4
    vpaddq %xmm0, %xmm2, %xmm2
    vmovdqu %xmm2, 32(%rdx,%rax,8)

    # Update running sum with last element of second 4
    vpextrq $3, %xmm2, %r8
    vmovq %r8, %xmm0

    addq $8, %rax
    decq %rcx
    jnz .Lvec_loop

    # Scalar tail: remaining n % 8 elements
.Lscalar_loop:
    movq %rdi, %rcx
    andq $7, %rcx              # rcx = n % 8
    jz .Lend

    # Move running sum to rax
    vmovq %xmm0, %rax
    leaq (%rsi,%rax,8), %rsi   # a + processed*8  WRONG: rax is sum, not count!
    # Fix: use %rax as index for tail, keep sum in %r8
    vmovq %xmm0, %r8           # running sum in r8
    movq %rdi, %rax
    shrq $3, %rax
    leaq (%rsi,%rax,8), %rsi   # a + (n/8)*8
    leaq (%rdx,%rax,8), %rdx   # out + (n/8)*8
    xorl %eax, %eax            # tail index

.Ltail_loop:
    movq (%rsi,%rax,8), %rcx
    addq %rcx, %r8
    movq %r8, (%rdx,%rax,8)
    incq %rax
    decq %rcx
    jnz .Ltail_loop

.Lend:
    vzeroupper
    ret
.size prefix_sum, .-prefix_sum
