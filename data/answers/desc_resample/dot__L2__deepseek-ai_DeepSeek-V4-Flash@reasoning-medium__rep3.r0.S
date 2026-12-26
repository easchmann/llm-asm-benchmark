    .text
    .globl dot
    .type dot, @function
dot:
    # Zero the accumulator (ymm0)
    vxorpd %ymm0, %ymm0, %ymm0

    # Number of 4-element blocks
    movq %rdi, %rcx
    shrq $2, %rcx
    testq %rcx, %rcx
    jz .Lrem

    # Vector loop: process 4 doubles at a time
    xorl %eax, %eax          # i = 0
.Lloop:
    vmovupd (%rsi,%rax,8), %ymm1   # load 4 doubles from x
    vmovupd (%rdx,%rax,8), %ymm2   # load 4 doubles from y
    vmulpd %ymm2, %ymm1, %ymm1     # multiply elementwise
    vaddpd %ymm1, %ymm0, %ymm0     # accumulate
    addq $4, %rax
    decq %rcx
    jnz .Lloop

    # Horizontal sum of ymm0 (4 doubles → 1)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0     # low + high pairs
    vhaddpd %xmm0, %xmm0, %xmm0    # total sum in low double

.Lrem:
    # Handle remaining elements (n % 4)
    movq %rdi, %rax
    andq $3, %rax
    testq %rax, %rax
    jz .Ldone

    # Start index for remainder = n & ~3
    movq %rdi, %r8
    andq $-4, %r8
    movq %rax, %r9                 # number of remaining elements
    xorl %ecx, %ecx
.Lremloop:
    movsd (%rsi,%r8,8), %xmm1
    mulsd (%rdx,%r8,8), %xmm1
    addsd %xmm1, %xmm0
    incq %r8
    incq %rcx
    cmpq %r9, %rcx
    jl .Lremloop

.Ldone:
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
