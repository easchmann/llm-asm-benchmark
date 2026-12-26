.globl atax
.text

atax:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # %rdi = m, %rsi = n, %rdx = A, %rcx = x, %r8 = y, %r9 = tmp
    movq %rdi, %r12          # m
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # x
    movq %r8, %rbx           # y
    movq %r9, %rbp           # tmp

    # Compute n*8 in %r10, m*8 in %r11
    movq %r13, %r10
    shlq $3, %r10            # r10 = n * 8
    movq %r12, %r11
    shlq $3, %r11            # r11 = m * 8

    # ------------------------------------------------------------
    # First pass: compute tmp[i] = sum_j A[i*n+j] * x[j]
    # ------------------------------------------------------------
    xorq %r8, %r8            # i = 0
.L_outer1:
    cmpq %r12, %r8
    jge .L_end_outer1

    # row_start = A + i*n*8
    movq %r8, %rax
    imulq %r10, %rax
    addq %r14, %rax          # rax = row_start

    # Initialize accumulator: xmm0 = 0.0
    vxorpd %xmm0, %xmm0, %xmm0

    xorq %r9, %r9            # j = 0

    # Vectorized loop: process 4 double per iteration (if n >= 4)
    movq %r13, %rcx          # remaining = n
    shrq $2, %rcx            # vector_count = n / 4
    jz .L_scalar1            # if zero, skip vector loop

    vxorpd %ymm1, %ymm1, %ymm1   # accumulator 1
    vxorpd %ymm2, %ymm2, %ymm2   # accumulator 2
    vxorpd %ymm3, %ymm3, %ymm3   # accumulator 3
    vxorpd %ymm4, %ymm4, %ymm4   # accumulator 4

.L_vector1:
    # Load 4 x[j] values
    vmovupd (%r15,%r9,8), %ymm5
    # Load 4 A[i*n+j] values
    vmovupd (%rax,%r9,8), %ymm6

    vmulpd %ymm5, %ymm6, %ymm7
    vaddpd %ymm7, %ymm1, %ymm1

    # Next 4 (skip, using same pattern – but for simplicity we do one at a time)
    # Actually we can process all 4 accumulators in parallel, but to keep it simple we use one.
    # For correctness we just accumulate one ymm register and then horizontal add at end.
    # To reduce complexity, we’ll use a single accumulator and loop over 4 at a time.

    vmovupd 32(%r15,%r9,8), %ymm5
    vmovupd 32(%rax,%r9,8), %ymm6
    vmulpd %ymm5, %ymm6, %ymm7
    vaddpd %ymm7, %ymm1, %ymm1

    vmovupd 64(%r15,%r9,8), %ymm5
    vmovupd 64(%rax,%r9,8), %ymm6
    vmulpd %ymm5, %ymm6, %ymm7
    vaddpd %ymm7, %ymm1, %ymm1

    vmovupd 96(%r15,%r9,8), %ymm5
    vmovupd 96(%rax,%r9,8), %ymm6
    vmulpd %ymm5, %ymm6, %ymm7
    vaddpd %ymm7, %ymm1, %ymm1

    addq $4, %r9
    addq $32, %rax           # advance row pointer by 4*8
    decq %rcx
    jnz .L_vector1

    # Horizontal add of ymm1 to get scalar sum
    vextractf128 $1, %ymm1, %xmm5
    vaddpd %xmm5, %xmm1, %xmm1
    vpermilpd $1, %xmm1, %xmm5
    vaddpd %xmm5, %xmm1, %xmm1
    vxorpd %xmm6, %xmm6, %xmm6
    vaddsd %xmm1, %xmm6, %xmm0     # scalar sum now in xmm0

    jmp .L_after_vector1

.L_scalar1:
    vxorpd %xmm0, %xmm0, %xmm0

.L_after_vector1:
    # Scalar tail loop for remaining j not covered by vector
    movq %r9, %r9
    cmpq %r13, %r9
    jge .L_done_inner1

.L_scalar_loop1:
    movsd (%r15,%r9,8), %xmm1     # x[j]
    movsd (%rax), %xmm2           # A[row_start + j*8] (but rax already advanced)
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    addq $1, %r9
    addq $8, %rax
    cmpq %r13, %r9
    jl .L_scalar_loop1

.L_done_inner1:
    # store tmp[i] = xmm0
    movsd %xmm0, (%rbp,%r8,8)

    incq %r8
    jmp .L_outer1

.L_end_outer1:

    # ------------------------------------------------------------
    # Second pass: y[j] = sum_i A[i*n+j] * tmp[i]
    # ------------------------------------------------------------
    xorq %r8, %r8            # j = 0
.L_outer2:
    cmpq %r13, %r8
    jge .L_end_outer2

    # y[j] = 0.0
    vxorpd %xmm0, %xmm0, %xmm0

    # col_start = A + j*8
    movq %r8, %rax
    shlq $3, %rax
    addq %r14, %rax          # rax = column pointer

    xorq %r9, %r9            # i = 0

.L_inner2:
    cmpq %r12, %r9
    jge .L_done_inner2

    movsd (%rbp,%r9,8), %xmm1   # tmp[i]
    movsd (%rax), %xmm2         # A[i*n+j] (since rax points to current row start)
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    # move to next row: rax += n*8
    addq %r10, %rax
    incq %r9
    jmp .L_inner2

.L_done_inner2:
    movsd %xmm0, (%rbx,%r8,8)   # y[j] = sum

    incq %r8
    jmp .L_outer2

.L_end_outer2:

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
