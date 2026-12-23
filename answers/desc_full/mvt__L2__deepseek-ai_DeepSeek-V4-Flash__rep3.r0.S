    .text
    .globl mvt
    .type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r10 = n (preserve)
    movq    %rdi, %r10

    # If n == 0, return (but n is guaranteed >= 1, still safe)
    testq   %r10, %r10
    jle     .Ldone

    # r11 = n * 8  (bytes per row)
    shlq    $3, %r11
    movq    %r10, %r13           # r13 = n (loop counters)
    xorl    %r14d, %r14d         # i = 0

.Louter_i:
    # r15 = row_ptr = A + i*n
    movq    %r9, %r15
    imulq   %r10, %r14, %r12     # r12 = i * n
    addq    %r12, %r15

    # Initialize dot products for this i: sum1 = 0, sum2 = 0
    vxorpd  %ymm0, %ymm0, %ymm0  # sum1 (using ymm0)
    vxorpd  %ymm1, %ymm1, %ymm1  # sum2 (using ymm1)

    xorl    %ebx, %ebx           # j = 0

.Linner_j:
    # Load A[i*n + j] from row_ptr + (j*8)
    movq    %r15, %rax
    addq    %rbx, %rax           # address of A[i,j]
    vmovapd (%rax), %ymm2        # ymm2 = A[i,j], but need scalar; use movsd
    # Rework: scalar load for A[i,j]
    movsd   (%r15,%rbx,8), %xmm2
    # Load y_1[j] and multiply
    movsd   (%rcx,%rbx,8), %xmm3
    mulsd   %xmm2, %xmm3         # xmm3 = A[i,j] * y_1[j]
    vaddsd  %xmm3, %xmm0, %xmm0  # sum1 +=

    # Load y_2[j] and multiply for A^T: need A[j,i] 
    # We can compute address of A[j,i] = A + j*n + i
    movq    %r9, %rax
    imulq   %r10, %rbx, %r12     # j*n
    addq    %r12, %rax
    movq    %r14, %r12           # i
    shlq    $3, %r12             # i*8
    addq    %r12, %rax           # address of A[j,i]
    movsd   (%rax), %xmm4
    movsd   (%r8,%rbx,8), %xmm5
    mulsd   %xmm4, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1  # sum2 +=

    incq    %rbx
    cmpq    %r10, %rbx
    jl      .Linner_j

    # After loop, sum1 in xmm0, sum2 in xmm1
    # Add to x1[i] and x2[i]
    movsd   (%rsi,%r14,8), %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    movsd   %xmm0, (%rsi,%r14,8)

    movsd   (%rdx,%r14,8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    movsd   %xmm1, (%rdx,%r14,8)

    incq    %r14
    cmpq    %r10, %r14
    jl      .Louter_i

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mvt, .-mvt
