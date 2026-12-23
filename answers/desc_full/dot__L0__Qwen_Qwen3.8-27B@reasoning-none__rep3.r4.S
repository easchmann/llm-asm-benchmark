# x86-64 Linux, System V ABI
# double dot(long n, const double *x, const double *y)

    .text
    .globl dot
    .type dot, @function

dot:
    # Args: %rdi = n, %rsi = x, %rdx = y
    # Return: %xmm0

    # n is at least 1, so no need to check for zero
    # Initialize accumulator to 0.0
    pxor %xmm0, %xmm0

    # Process elements 4 at a time using YMM registers for vectorization
    # First, handle the remainder so n is a multiple of 4
    movq %rdi, %rcx
    andq $3, %rcx
    subq %rcx, %rdi

.Lloop4:
    cmpq $4, %rdi
    jb .Ltail

    # Load 4 doubles from x (32 bytes)
    vmovupd (%rsi), %ymm1
    # Load 4 doubles from y (32 bytes)
    vmovupd (%rdx), %ymm2
    # Element-wise multiply
    vmulpd %ymm2, %ymm1, %ymm1
    # Add to accumulator
    vaddpd %ymm1, %ymm0, %ymm0

    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rdi

    jmp .Lloop4

.Ltail:
    # Handle remaining 0-3 elements
    testq %rcx, %rcx
    je .Ldone_vec

    # Handle one at a time from the tail
.Ltail_loop:
    # Load x[i]
    movsd (%rsi), %xmm1
    # Load y[i]
    movsd (%rdx), %xmm2
    # Multiply
    vmulsd %xmm2, %xmm1, %xmm1
    # Add to accumulator
    vaddsd %xmm1, %xmm0, %xmm0

    addq $8, %rsi
    addq $8, %rdx
    decq %rcx
    jne .Ltail_loop

.Ldone_vec:
    # Reduce ymm0 (4 doubles) to a single double in xmm0
    # ymm0 = [a, b, c, d] where a=x[0]*y[0] accumulated, etc.
    # We want a+b+c+d

    # Extract upper 128 bits: [c, d]
    vextractf128 $1, %ymm0, %xmm1
    # Add upper to lower: xmm0 = [a+c, b+d]
    vaddpd %xmm1, %xmm0, %xmm0

    # Now xmm0 = [a+c, b+d], we need to add these two
    # Use movhpd to get the upper double into xmm1
    movhpd %xmm0, %xmm1
    # Add
    vaddsd %xmm1, %xmm0, %xmm0
    # xmm0 = (a+c) + (b+d) = a+b+c+d

    vzeroupper
    ret

    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
