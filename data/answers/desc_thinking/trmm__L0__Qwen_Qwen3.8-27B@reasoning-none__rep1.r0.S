    .text
    .globl trmm
    .type trmm, @function

trmm:
    # System V AMD64 calling convention:
    #   rdi = m
    #   rsi = n
    #   xmm0 = alpha
    #   rdx = A
    #   r8  = B
    #   r9  = (reserved)

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha
    movapd  %xmm0, %xmm1

    # r14 = m, r13 = n, r12 = A, r15 = B
    movq    %rdi, %r14        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r12        # A
    movq    %r8,  %r15        # B

    # We'll iterate over i from 0 to m-1
    # For each i, for each j from 0 to n-1:
    #   for k from i+1 to m-1:
    #       B[i*n + j] += A[k*m + i] * B[k*n + j]
    #   B[i*n + j] *= alpha

    # To be efficient, we can process j in vectorized chunks where possible.
    # But since the inner loop accumulates into B[i*n+j] from multiple k values,
    # and each k involves a different A value times a row of B, let's think about it.
    #
    # Actually, let's restructure: for fixed i, the operation on B row i is:
    #   For j = 0..n-1:
    #       B[i,j] = alpha * (B[i,j] + sum_{k=i+1}^{m-1} A[k,i] * B[k,j])
    #
    # So for fixed i, we can view this as:
    #   B_row_i = alpha * (B_row_i + sum_{k=i+1}^{m-1} A[k,i] * B_row_k)
    #
    # This is like a linear combination of rows of B, weighted by column i of A (below diagonal).
    # We can vectorize over j (columns of B).

    # Let's use 256-bit AVX for 4 doubles at a time if n allows, but handle remainders.
    # Actually, let's use scalar or vector based on what's simpler and correct.
    # For clarity and correctness, let me write a scalar version first, then consider vectorization.

    # Scalar version:
    #   for i = 0 to m-1:
    #     for j = 0 to n-1:
    #       sum = 0
    #       for k = i+1 to m-1:
    #         sum += A[k*m + i] * B[k*n + j]
    #       B[i*n + j] = alpha * (B[i*n + j] + sum)

    # But we can do better: for fixed i, accumulate into a temporary for each j,
    # or accumulate the entire row at once.

    # Let me think about the memory access pattern. For fixed i:
    #   We need A[k*m + i] for k = i+1..m-1 (a column of A)
    #   And B[k*n + j] for k = i+1..m-1 and all j (rows k of B)
    #   We update B[i*n + j] for all j

    # Let's use a vectorized approach over j. Process 4 doubles at a time with AVX.

    # Actually, let's keep it simple and correct with scalar code first.

    # i = 0
    xorl    %ebx, %ebx        # i = 0

.Li_loop:
    cmpq    %rbx, %r14        # if i >= m, exit
    jge     .Ldone

    # j = 0
    xorl    %ecx, %ecx        # j = 0

.Lj_loop:
    cmpq    %rcx, %r13        # if j >= n, next i
    jge     .Lnext_i

    # k = i + 1
    leaq    1(%rbx), %r11     # k = i + 1

    # sum = 0.0
    xorpd   %xmm2, %xmm2      # xmm2 = 0.0 (sum)

    # For k from i+1 to m-1:
    #   sum += A[k*m + i] * B[k*n + j]
    #   k++

.Lk_loop:
    cmpq    %r11, %r14        # if k >= m, exit inner
    jge     .Lapply_alpha

    # Compute A[k*m + i]
    # A is at r12, element (k, i) is at A + k*m + i
    movq    %r11, %rax
    imulq   %r14, %rax        # rax = k * m
    addq    %rbx, %rax        # rax = k * m + i
    leaq    (%r12,%rax,8), %rax  # rax = &A[k*m + i]
    movsd   (%rax), %xmm3     # xmm3 = A[k*m + i]

    # Compute B[k*n + j]
    movq    %r11, %rax
    imulq   %r13, %rax        # rax = k * n
    addq    %rcx, %rax        # rax = k * n + j
    leaq    (%r15,%rax,8), %rax  # rax = &B[k*n + j]
    movsd   (%rax), %xmm4     # xmm4 = B[k*n + j]

    # sum += xmm3 * xmm4
    mulsd   %xmm4, %xmm3      # xmm3 = A[k*m+i] * B[k*n+j]
    addsd   %xmm3, %xmm2      # xmm2 = sum

    # k++
    incq    %r11
    jmp     .Lk_loop

.Lapply_alpha:
    # B[i*n + j] += sum
    # B[i*n + j] is at B + i*n + j
    leaq    (%r13,%rbx,8), %rax   # Wait, this is wrong. i*n should be computed.
    # Actually: B + i*n + j
    movq    %rbx, %rax
    imulq   %r13, %rax        # rax = i * n
    addq    %rcx, %rax        # rax = i * n + j
    leaq    (%r15,%rax,8), %rax  # rax = &B[i*n + j]

    movsd   (%rax), %xmm3     # xmm3 = B[i*n + j]
    addsd   %xmm2, %xmm3      # xmm3 = B[i*n + j] + sum
    # Multiply by alpha
    mulsd   %xmm1, %xmm3      # xmm3 = alpha * (B[i*n + j] + sum)
    movsd   %xmm3, (%rax)     # B[i*n + j] = xmm3

    # j++
    incq    %rcx
    jmp     .Lj_loop

.Lnext_i:
    # i++
    incq    %rbx
    jmp     .Li_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmm, .-trmm
