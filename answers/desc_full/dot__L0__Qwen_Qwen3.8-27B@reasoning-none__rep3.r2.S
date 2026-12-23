# x86-64 Linux, System V ABI
# double dot(long n, const double *x, const double *y)

    .text
    .globl dot
    .type dot, @function

dot:
    # Args: %rdi = n, %rsi = x, %rdx = y
    # Return: %xmm0

    testq %rdi, %rdi
    jle .Lret_zero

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
    # Sum the 4 doubles in ymm0 into a single double in xmm0
    # Add lower and upper halves
    vextractf128 $1, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # Now ymm0 has two copies of the sum of all 4
    # Add the two halves of the resulting ymm0 (which are the same)
    vextractf128 $1, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # Now ymm0 has the total sum in both 128-bit halves
    # Add the two 64-bit halves of the low 128 bits
    vmovhpd %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    vzeroupper
    ret

.Lret_zero:
    vzeroupper
    ret

    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
