    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y

    # Initialize vector accumulator to 0
    vxorpd %ymm0, %ymm0, %ymm0

    # Initialize element index to 0 (used by both paths)
    xorl %eax, %eax

    # Check if we have at least 4 elements
    movq %rdi, %rcx
    shrq $2, %rcx              # rcx = n / 4 (vector count)
    jz .Lscalar_remainder

    # Main vector loop: process 4 doubles per iteration
.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq $4, %rax              # advance by 4 elements
    decq %rcx
    jnz .Lvector_loop

    # Reduce the 4 lanes in ymm0 to a single value in xmm0
    vextractf128 $1, %ymm0, %xmm1   # upper 128 bits
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = lower2 + upper2
    vshufpd $0b01, %xmm0, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 now has total in both lanes

    # Handle remainder (n % 4)
    movq %rdi, %rcx
    andq $3, %rcx                # remainder = n & 3
    jz .Ldone

.Lscalar_remainder:
    # Scalar loop for remainder elements, starting at element index rax
    # rax already set correctly (either 0 if skipped vector loop, or 4*vector_count)
    vxorpd %xmm3, %xmm3, %xmm3   # scalar accumulator
.Lscalar_loop:
    vmovsd (%rsi,%rax,8), %xmm1
    vmovsd (%rdx,%rax,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    incq %rax
    decq %rcx
    jnz .Lscalar_loop

    # Add scalar remainder sum to vector total (both in low 64 bits)
    vaddsd %xmm3, %xmm0, %xmm0

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot
