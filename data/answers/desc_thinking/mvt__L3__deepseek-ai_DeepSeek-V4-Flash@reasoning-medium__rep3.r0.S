    .text
    .globl mvt
# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

mvt:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = x1
    movq %rdx, %r14        # r14 = x2
    movq %rcx, %r15        # r15 = y_1
    movq %r8, %rbp         # rbp = y_2
    movq %r9, %rbx         # rbx = A (row pointer, advances by stride)

    # Compute stride = n * 8 bytes
    movq %r12, %r10
    shlq $3, %r10          # r10 = n * 8

    # Outer loop counter i = 0
    xorl %r11d, %r11d

    # External loop over rows i = 0 .. n-1
.Louter_loop:
    cmpq %r12, %r11
    jge .Ldone

    # r8 = address of current row A[i][0]
    movq %rbx, %r8

    # Zero vector accumulator (for dot product with y_1)
    vxorpd %ymm0, %ymm0, %ymm0

    # Load y_2[i] scalar and broadcast into ymm1
    vmovsd (%rbp), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Inner loop index j = 0
    xorl %r9d, %r9d

    # Inner loop over 4 doubles at a time
.Linner_loop:
    # Check if j + 3 < n
    movq %r12, %rax
    subq $3, %rax
    cmpq %rax, %r9
    jge .Linner_done

    # Load 4 doubles: A[i][j..j+3], y_1[j..j+3], x2[j..j+3]
    vmovupd (%r8, %r9, 8), %ymm2       # ymm2 = A row chunk
    vmovupd (%r15, %r9, 8), %ymm3      # ymm3 = y_1 chunk

    # Dot product contribution: acc += A[i][j..j+3] * y_1[j..j+3]
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    # Update x2[j..j+3] += A[i][j..j+3] * y_2[i]
    vmovupd (%r14, %r9, 8), %ymm4      # load old x2 chunk
    vmulpd %ymm2, %ymm1, %ymm5         # ymm5 = A * y_2[i]
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14, %r9, 8)

    # j += 4
    addq $4, %r9
    jmp .Linner_loop

.Linner_done:
    # Reduce horizontal sum of ymm0 to a scalar in xmm0
    vextractf128 $1, %ymm0, %xmm2      # xmm2 = high 128 bits of ymm0
    vaddpd %xmm0, %xmm2, %xmm0         # xmm0 = [acc0+acc2, acc1+acc3]
    vhaddpd %xmm0, %xmm0, %xmm0        # xmm0 = [total sum, total sum]

    # Scalar remainder loop for j = r9 while j < n
    cmpq %r12, %r9
    jge .Lremainder_done

.Lremainder_loop:
    # Load A[i][j]
    vmovsd (%r8, %r9, 8), %xmm2
    # Load y_1[j]
    vmovsd (%r15, %r9, 8), %xmm3
    # sum += A[i][j] * y_1[j]
    vmulsd %xmm2, %xmm3, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0

    # x2[j] += A[i][j] * y_2[i]
    vmovsd (%r14, %r9, 8), %xmm4
    vmulsd %xmm2, %xmm1, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r14, %r9, 8)

    incq %r9
    cmpq %r12, %r9
    jl .Lremainder_loop

.Lremainder_done:
    # Add dot product to x1[i]
    vmovsd (%r13), %xmm1               # load old x1[i]
    vaddsd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, (%r13)

    # Advance pointers for next row
    addq $8, %r13                      # x1++ (next element)
    addq $8, %rbp                      # y_2++ (next y_2 value)
    addq %r10, %rbx                    # A += stride (next row)

    # i++
    incq %r11
    jmp .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
