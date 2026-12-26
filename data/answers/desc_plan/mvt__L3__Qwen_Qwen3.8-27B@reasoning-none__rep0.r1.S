    .text
    .globl mvt
    .p2align 4

mvt:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r10
    push   %r11
    sub    $16, %rsp

    mov    %rdi, %r10
    mov    %rsi, %r12
    mov    %rdx, %r13
    mov    %rcx, %r14
    mov    %r8,  %r15
    mov    %r9,  %rbx

    test   %r10, %r10
    jle    .Lmvt_done

    # Part 1: x1 += A * y_1
    # For each row i of A, compute dot product with y_1 and add to x1[i]
    xor    %r11d, %r11d        # r11 = i (row index)

.Lmvt_p1_outer:
    cmp    %r10, %r11
    jge    .Lmvt_p1_done

    # Initialize accumulator for this row
    vxorpd %ymm0, %ymm0, %ymm0

    # Inner loop over j
    xor    %edx, %edx          # rdx = j (column index)

.Lmvt_p1_inner:
    cmp    %r10, %rdx
    jge    .Lmvt_p1_reduce

    # Check if we can do 4 elements at once
    mov    %r10, %rcx
    sub    %rdx, %rcx
    cmp    $4, %rcx
    jl     .Lmvt_p1_scalar

    # Vectorized: process 4 elements
    # Address: A[i*n + j] = A + (r11 * n + rdx) * 8
    mov    %r11, %r8
    imul   %r10, %r8, %r8
    add    %rdx, %r8
    lea    (%rbx, %r8, 8), %rcx
    lea    (%r14, %rdx, 8), %rdi

    vmovupd (%rcx), %ymm1
    vmovupd (%rdi), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0

    add    $4, %edx
    jmp    .Lmvt_p1_inner

.Lmvt_p1_scalar:
    # Scalar: process one element
    mov    %r11, %r8
    imul   %r10, %r8, %r8
    add    %rdx, %r8
    movsd  (%rbx, %r8, 8), %xmm1
    movsd  (%r14, %rdx, 8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0

    inc    %edx
    jmp    .Lmvt_p1_inner

.Lmvt_p1_reduce:
    # Reduce ymm0 to scalar and add to x1[i]
    # ymm0 has 4 doubles: [a0, a1, a2, a3]
    movdqa %ymm0, 48(%rsp)     # Store to stack for reduction

    movsd  48(%rsp), %xmm0
    addsd  56(%rsp), %xmm0
    addsd  64(%rsp), %xmm0
    addsd  72(%rsp), %xmm0

    addsd  (%r12, %r11, 8), %xmm0
    movsd  %xmm0, (%r12, %r11, 8)

    inc    %r11
    jmp    .Lmvt_p1_outer

.Lmvt_p1_done:
    # Part 2: x2 += A^T * y_2
    # For each column i of A (which is row i of A^T), compute dot product with y_2
    # Equivalently: for each row j of A, for each column i, x2[i] += A[j][i] * y_2[j]
    # Better approach: for each j, broadcast y_2[j], and for each i chunk,
    #   x2[i:i+4] += A[j, i:i+4] * y_2[j]

    xor    %r11d, %r11d        # r11 = j (row index of A)

.Lmvt_p2_outer:
    cmp    %r10, %r11
    jge    .Lmvt_p2_done

    # Load and broadcast y_2[j]
    vmovsd (%r15, %r11, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Inner loop over i in chunks of 4
    xor    %edx, %edx          # rdx = i (column index)

.Lmvt_p2_inner:
    cmp    %r10, %rdx
    jge    .Lmvt_p2_next_row

    # Check if we can do 4 elements at once
    mov    %r10, %rcx
    sub    %rdx, %rcx
    cmp    $4, %rcx
    jl     .Lmvt_p2_scalar

    # Vectorized: process 4 elements
    # Address: A[j*n + i] = A + (r11 * n + rdx) * 8
    mov    %r11, %r8
    imul   %r10, %r8, %r8
    add    %rdx, %r8
    lea    (%rbx, %r8, 8), %rcx
    lea    (%r13, %rdx, 8), %rdi

    vmovupd (%rcx), %ymm1       # A[j, i:i+4]
    vmul   %ymm1, %ymm0, %ymm1  # A[j, i:i+4] * y_2[j]
    vmovupd (%rdi), %ymm2       # x2[i:i+4]
    vaddpd %ymm1, %ymm2, %ymm2  # x2[i:i+4] += A[j, i:i+4] * y_2[j]
    vmovupd %ymm2, (%rdi)

    add    $4, %edx
    jmp    .Lmvt_p2_inner

.Lmvt_p2_scalar:
    # Scalar: process one element
    mov    %r11, %r8
    imul   %r10, %r8, %r8
    add    %rdx, %r8
    movsd  (%rbx, %r8, 8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    addsd  (%r13, %rdx, 8), %xmm1
    movsd  %xmm1, (%r13, %rdx, 8)

    inc    %edx
    jmp    .Lmvt_p2_inner

.Lmvt_p2_next_row:
    inc    %r11
    jmp    .Lmvt_p2_outer

.Lmvt_p2_done:
.Lmvt_done:
    add    $16, %rsp
    pop    %r11
    pop    %r10
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret
