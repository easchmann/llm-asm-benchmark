    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8  = y_2
    # r9  = A

    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = x1
    movq    %rdx, %r14          # r14 = x2
    movq    %rcx, %r15          # r15 = y_1
    # r8 = y_2
    movq    %r9, %rbx           # rbx = A

    # Check if n is 0 (though spec says n >= 1)
    testq   %r12, %r12
    jle     .Ldone

    # ---------------------------------------------------------
    # Part 1: Row-major update x1[i] += sum_j A[i][j] * y_1[j]
    # ---------------------------------------------------------

    # Inner loop width = 4 (AVX) or 2 (SSE2). Let's use 4 to handle large n faster.
    # Loop over rows i = 0 to n-1
    xorq    %rax, %rax          # i = 0
.Lrow_loop:
    cmpq    %r12, %rax
    jge     .Lrow_loop_end

    # Calculate pointer to A[i][0] = A + i * n * 8
    movq    %rax, %rcx
    imulq   %r12, %rcx          # rcx = i * n
    leaq    (%rbx, %rcx, 8), %rdi  # rdi = &A[i][0]

    # Accumulators (start with 0 or a few elements)
    vzeroupper
    vxorpd  %ymm0, %ymm0, %ymm0  # acc_ymm (4 doubles)
    # vmovddup for broadcast? No, just sum columns.

    # Inner loop over j = 0 to n-1
    xorq    %rcx, %rcx          # j = 0
    movq    %r12, %rsi          # loop limit
.Lcol_loop:
    # Check if 4 elements can be processed
    movq    %rsi, %rdx
    subq    %rcx, %rdx
    cmpq    $4, %rdx
    jl      .Lcol_loop_scalar

    # Load 4 doubles from A and 4 from y_1
    vmovupd (%rdi, %rcx, 8), %ymm1  # A[i][j..j+3]
    vmovupd (%r15, %rcx, 8), %ymm2  # y_1[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     .Lcol_loop

.Lcol_loop_scalar:
    cmpq    %rcx, %rsi
    jle     .Lcol_loop_end

    vmovsd  (%rdi, %rcx, 8), %xmm1
    vmulsd  (%r15, %rcx, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $1, %rcx
    jmp     .Lcol_loop

.Lcol_loop_end:
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vmovhlps %xmm0, %xmm0, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0

    # Add to x1[i]
    vaddsd  (%r13, %rax, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13, %rax, 8)

    addq    $1, %rax
    jmp     .Lrow_loop

.Lrow_loop_end:

    # ---------------------------------------------------------
    # Part 2: Column-major update x2[i] += sum_j A[j][i] * y_2[j]
    # Memory access pattern for A is strided (stride = n*8).
    # Element (j, i) is at A + (j*n + i)*8.
    # ---------------------------------------------------------

    # Adjust pointers
    # r8 = y_2, r14 = x2, rbx = A, r12 = n

    xorq    %rax, %rax          # i = 0
.Lcol_outer_loop:
    cmpq    %r12, %rax
    jge     .Ldone

    # We need to sum A[j][i] * y_2[j] for j=0..n-1
    # Address of A[j][i] = rbx + (j*n + i)*8 = rbx + i*8 + j*n*8
    # Pointer to A[0][i] = rbx + i*8
    # Stride = n*8

    vmovddup (%r8), %ymm2      # This broadcasts y2[0]... wait, we need y2[j] varying.
    # Let's use scalar or strided loads. Strided is slow.
    # A[j][i] is contiguous in j if we view the matrix as columns? No, row-major.
    # A is row-major. A[j][i] is in row j, at offset i.
    # So for fixed i, as j varies, we jump by n*8.
    # y_2[j] is contiguous.

    # Since access to A is strided, vectorization is mostly useless unless we prefetch.
    # We will just use scalar FMA for simplicity here, or load one value.
    # However, we can vectorize y_2[j] and strided-load A[j][i].
    # Or just loop scalar.

    # Let's try unrolled scalar or simple vector using gathers? Gather is slow (AVX2).
    # Let's stick to scalar for correctness and reasonable performance on strided access.

    vpxor   %ymm0, %ymm0, %ymm0 # Not useful for scalar
    vpxor   %xmm0, %xmm0, %xmm0 # acc
    xorq    %rcx, %rcx          # j = 0
    movq    %r12, %rsi

    # Base address for this column i
    leaq    (%rbx, %rax, 8), %rdi # rdi = &A[0][i]
    # Stride is r12 * 8

.Lrow_inner_loop: # summing down the column
    cmpq    %rcx, %rsi
    jle     .Lrow_inner_end

    vmovsd  (%rdi), %xmm1       # A[j][i]
    vmulsd  (%r8, %rcx, 8), %xmm1, %xmm1 # A[j][i] * y_2[j]
    vaddsd  %xmm1, %xmm0, %xmm0

    # Move to next row j+1
    leaq    (%rdi, %r12, 8), %rdi # rdi += n*8

    addq    $1, %rcx
    jmp     .Lrow_inner_loop

.Lrow_inner_end:
    # Add to x2[i]
    vaddsd  (%r14, %rax, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14, %rax, 8)

    addq    $1, %rax
    jmp     .Lcol_outer_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
