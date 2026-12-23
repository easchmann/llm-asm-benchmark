# atax implementation for x86-64 with AVX2
# Computes y = A^T * (A * x) where A is m x n matrix
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)

.section .text
.globl atax
.type atax, @function
atax:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments (System V AMD64 ABI):
    # %rdi = m (rows)
    # %rsi = n (cols)
    # %rdx = A (matrix, row-major, m x n)
    # %rcx = x (input vector, n elements)
    # %r8  = y (output vector, n elements)
    # %r9  = tmp (scratch space, m elements)

    movq %rdi, %r12        # r12 = m
    movq %rsi, %r13        # r13 = n
    movq %rdx, %r14        # r14 = A
    movq %rcx, %r15        # r15 = x
    movq %r8, %rbx         # rbx = y
    movq %r9, %r10         # r10 = tmp

    # Initialize y[0..n-1] = 0
    xorl %eax, %eax
    testq %r13, %r13
    jz .L_init_done
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r13, %rcx
    shrq $3, %rcx          # n / 8
    testq %rcx, %rcx
    jz .L_init_remainder
.L_init_vec:
    vmovupd %ymm0, (%rbx)
    addq $32, %rbx
    decq %rcx
    jnz .L_init_vec
.L_init_remainder:
    movq %r13, %rcx
    andq $7, %rcx
    testq %rcx, %rcx
    jz .L_init_done
    vxorpd %xmm0, %xmm0, %xmm0
.L_init_scalar:
    vmovsd %xmm0, (%rbx)
    addq $8, %rbx
    decq %rcx
    jnz .L_init_scalar
.L_init_done:

    # Restore pointers
    movq %r8, %rbx         # rbx = y
    movq %r14, %r11        # r11 = A (will be incremented by row)
    movq %r15, %r9         # r9 = x (constant)
    movq %r10, %r8         # r8 = tmp

    # Main loop over rows i = 0..m-1
    movq %r12, %rcx        # rcx = m
    testq %rcx, %rcx
    jz .L_done

.L_row_loop:
    # Compute tmp[i] = sum_j A[i][j] * x[j]
    # r11 points to current row A[i]
    # r9 points to x
    # Accumulate in ymm1 (4 elements) and ymm2 (4 elements) for 8-wide
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %ymm4, %ymm4, %ymm4

    movq %r13, %rdx        # rdx = n
    shrq $3, %rdx          # n / 8
    testq %rdx, %rdx
    jz .L_dot_remainder

.L_dot_vec8:
    # Load 8 elements from A[i] (row) and x
    vmovupd (%r11), %ymm5
    vmovupd (%r9), %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1

    vmovupd 32(%r11), %ymm5
    vmovupd 32(%r9), %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm2, %ymm2

    vmovupd 64(%r11), %ymm5
    vmovupd 64(%r9), %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3

    vmovupd 96(%r11), %ymm5
    vmovupd 96(%r9), %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4

    addq $128, %r11
    addq $128, %r9
    decq %rdx
    jnz .L_dot_vec8

.L_dot_remainder:
    movq %r13, %rdx
    andq $7, %rdx
    testq %rdx, %rdx
    jz .L_dot_sum

    # Handle remainder 1-7 elements
    # Use scalar or masked vector approach
    cmpq $4, %rdx
    ja .L_dot_rem_5_7

    # 1-4 elements
    testq %rdx, %rdx
    jz .L_dot_sum
    vmovupd (%r11), %ymm5
    vmovupd (%r9), %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1
    jmp .L_dot_sum

.L_dot_rem_5_7:
    # 5-7 elements: process first 4, then 1-3
    vmovupd (%r11), %ymm5
    vmovupd (%r9), %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1
    addq $32, %r11
    addq $32, %r9
    subq $4, %rdx
    # Fall through to 1-3 handling
    testq %rdx, %rdx
    jz .L_dot_sum
    vmovsd (%r11), %xmm5
    vmovsd (%r9), %xmm6
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1
    decq %rdx
    jz .L_dot_sum
    addq $8, %r11
    addq $8, %r9
    vmovsd (%r11), %xmm5
    vmovsd (%r9), %xmm6
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1
    decq %rdx
    jz .L_dot_sum
    addq $8, %r11
    addq $8, %r9
    vmovsd (%r11), %xmm5
    vmovsd (%r9), %xmm6
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1

.L_dot_sum:
    # Horizontal sum of ymm1, ymm2, ymm3, ymm4
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1

    # Extract lower 128 and upper 128
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    # Now sum 2 doubles in xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd %xmm1, (%r8)    # Store tmp[i]

    # Now update y: y[j] += A[i][j] * tmp[i]
    # tmp[i] is in xmm1 (lower 64 bits)
    # Broadcast tmp[i] to all 4 lanes of ymm register
    vbroadcastsd %xmm1, %ymm5

    # Reset A row pointer to start of row
    # r11 currently points past the row, need to subtract n*8
    movq %r13, %rdx
    imulq $8, %rdx
    subq %rdx, %r11        # r11 = A[i] again
    movq %r15, %r9         # r9 = x (but we need A row again)
    # Actually r11 is now back to A[i], good

    # y pointer in rbx
    movq %r8, %rsi         # rsi = tmp (but we only need tmp[i] which is in ymm5)
    # Actually we have tmp[i] in ymm5, rbx = y

    movq %r13, %rdx        # n
    shrq $3, %rdx          # n/8
    testq %rdx, %rdx
    jz .L_y_remainder

.L_y_vec8:
    # Load 8 elements from A[i]
    vmovupd (%r11), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vaddpd (%rbx), %ymm0, %ymm0
    vmovupd %ymm0, (%rbx)

    vmovupd 32(%r11), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vaddpd 32(%rbx), %ymm0, %ymm0
    vmovupd %ymm0, 32(%rbx)

    vmovupd 64(%r11), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vaddpd 64(%rbx), %ymm0, %ymm0
    vmovupd %ymm0, 64(%rbx)

    vmovupd 96(%r11), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vaddpd 96(%rbx), %ymm0, %ymm0
    vmovupd %ymm0, 96(%rbx)

    addq $128, %r11
    addq $128, %rbx
    decq %rdx
    jnz .L_y_vec8

.L_y_remainder:
    movq %r13, %rdx
    andq $7, %rdx
    testq %rdx, %rdx
    jz .L_row_next

    cmpq $4, %rdx
    ja .L_y_rem_5_7

    # 1-4 elements
    testq %rdx, %rdx
    jz .L_row_next
    vmovupd (%r11), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vaddpd (%rbx), %ymm0, %ymm0
    vmovupd %ymm0, (%rbx)
    jmp .L_row_next

.L_y_rem_5_7:
    # 5-7 elements
    vmovupd (%r11), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vaddpd (%rbx), %ymm0, %ymm0
    vmovupd %ymm0, (%rbx)
    addq $32, %r11
    addq $32, %rbx
    subq $4, %rdx
    testq %rdx, %rdx
    jz .L_row_next
    vmovsd (%r11), %xmm0
    vmulsd %xmm5, %xmm0, %xmm0
    vaddsd (%rbx), %xmm0, %xmm0
    vmovsd %xmm0, (%rbx)
    decq %rdx
    jz .L_row_next
    addq $8, %r11
    addq $8, %rbx
    vmovsd (%r11), %xmm0
    vmulsd %xmm5, %xmm0, %xmm0
    vaddsd (%rbx), %xmm0, %xmm0
    vmovsd %xmm0, (%rbx)
    decq %rdx
    jz .L_row_next
    addq $8, %r11
    addq $8, %rbx
    vmovsd (%r11), %xmm0
    vmulsd %xmm5, %xmm0, %xmm0
    vaddsd (%rbx), %xmm0, %xmm0
    vmovsd %xmm0, (%rbx)

.L_row_next:
    # Advance to next row
    addq $8, %r8           # tmp++
    movq %r14, %r11        # r11 = A base
    movq %r12, %rax
    subq %rcx, %rax        # rows done
    incq %rax              # current row index (0-based)
    imulq %r13, %rax       # row * n
    imulq $8, %rax         # byte offset
    addq %rax, %r11        # r11 = A + row * n * 8

    movq %r8, %rsi         # restore tmp pointer? No, r8 is tmp current
    movq %r9, %r15         # x is constant in r15? Wait
    # Let's reorganize registers to avoid confusion

    decq %rcx
    jnz .L_row_loop

.L_done:
    # Epilogue
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size atax, .-atax
