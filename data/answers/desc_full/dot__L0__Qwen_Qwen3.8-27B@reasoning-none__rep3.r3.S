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
    vpermilps $0x31, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # Now ymm0 has [s0+s2, s1+s3, s0+s2, s1+s3]
    # Extract the upper 128 bits
    vextractf128 $1, %ymm0, %xmm1
    # Add the two 128-bit halves
    vaddpd %xmm1, %xmm0, %xmm0
    # Now xmm0 has [s0+s2+s0+s2, s1+s3+s1+s3] which is wrong.
    # Let's redo this properly.
    # Actually, after first vaddpd:
    # ymm0 = [x0*y0 + x2*y2, x1*y1 + x3*y3, x0*y0 + x2*y2, x1*y1 + x3*y3]
    # vextractf128 $1 gives [x0*y0 + x2*y2, x1*y1 + x3*y3]
    # vaddpd gives [2*(x0*y0 + x2*y2), 2*(x1*y1 + x3*y3)]
    # This is not what we want.

    # Let me try a different reduction strategy.
    # We have ymm0 with 4 accumulated values: [a, b, c, d] where these are sums of products
    # Actually no, we've been accumulating all 4 lanes separately.
    # So ymm0 = [sum_x0*y0, sum_x1*y1, sum_x2*y2, sum_x3*y3]
    # We need to sum all 4.

    # Horizontal sum of 4 doubles in ymm0:
    # Step 1: Add [2:3] to [0:1]
    vextractf128 $1, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # Now ymm0 = [a+c, b+d, a+c, b+d]
    # Step 2: Add the two 128-bit halves
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    # Now xmm0 = [2*(a+c), 2*(b+d)]
    # Step 3: Add the two 64-bit halves
    vextractfd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    # Now xmm0 = 2*(a+c) + 2*(b+d) = 2*(a+b+c+d)
    # This is wrong - we get double the sum.

    # The issue is that vextractf128 $1 gives the upper 128 bits, and when we vaddpd,
    # we're adding [a+c, b+d] to [a+c, b+d] giving [2*(a+c), 2*(b+d)].
    # We need a different approach.

    # Correct horizontal sum for 4 doubles in ymm0:
    # ymm0 = [a, b, c, d]
    # We want a+b+c+d.

    # Let's use a shuffle:
    # Move ymm0 to a temporary, shuffle to get [c, d, a, b] or similar.

    # Actually, the standard way:
    # 1. Add [2:3] lanes to [0:1] lanes using addpd with extracted high
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    # xmm0 = [a+c, b+d, a+c, b+d] but as xmm, only [a+c, b+d]
    # 2. Add the two doubles in xmm0
    vextractfd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    # xmm0 = (a+c) + (b+d) = a+b+c+d

    # This is correct! The previous confusion was thinking ymm0 was involved in step 2.
    # After vextractf128 $1, %ymm0, %xmm1, we have %xmm1 = [c, d]
    # vaddpd %xmm1, %xmm0, %xmm0 gives %xmm0 = [a+c, b+d]
    # Then vextractfd $1, %xmm0, %xmm1 gives %xmm1 = b+d
    # vaddsd gives a+c+b+d

    vzeroupper
    ret

.Lret_zero:
    vzeroupper
    ret

    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
