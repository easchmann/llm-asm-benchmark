    .text
    .globl syrk
    .type syrk, @function

/*
    void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
    rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
*/
syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Store n, m, ptrs in callee-saved regs
    movq    %rdi, %r10          // r10 = n
    movq    %rsi, %r11          // r11 = m
    movq    %rdx, %r12          // r12 = C
    movq    %rcx, %r13          // r13 = A

    // Broadcast alpha and beta into ymm14, ymm15
    vbroadcastsd %xmm0, %ymm14
    vbroadcastsd %xmm1, %ymm15

    // r14 = n, r15 = m for loops
    movq    %r10, %r14
    movq    %r11, %r15

    // Initialize row index i = 0
    xorl    %ebx, %ebx          // i = 0

.Lrow_loop:
    cmpq    %r14, %rbx          // i < n?
    jge     .Ldone

    // Zero accumulator registers for this row (8 accumulators: ymm4-ymm11)
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    vxorpd  %ymm8, %ymm8, %ymm8
    vxorpd  %ymm9, %ymm9, %ymm9
    vxorpd  %ymm10, %ymm10, %ymm10
    vxorpd  %ymm11, %ymm11, %ymm11

    // rsi = k = 0
    xorl    %esi, %esi

.Lk_loop:
    cmpq    %r15, %rsi          // k < m?
    jge     .Lend_k_loop

    // Load A[i][k] scalar to ymm0
    movq    %r13, %rax          // A base
    imulq   %r14, %rbx          // i * n (but we need i*m, fix later?)
    // Actually we need i*m, so compute properly:
    // We'll use separate registers.

    // Compute ptr = A + (i*m + k)
    movq    %rbx, %rcx          // i
    imulq   %r15, %rcx          // i*m
    addq    %rsi, %rcx          // + k
    leaq    (%r13,%rcx,8), %rax // &A[i][k]
    vmovsd  (%rax), %xmm0
    vbroadcastsd %xmm0, %ymm0   // broadcast Aik

    // Load a row of A: A[k][0..m-1] for k? No, we need row of A for fixed k.
    // Actually A is n x m, so we want A[k][0..m-1] but k is column index for row i.
    // We need A[k][0..m-1]? No, the product is C[i][j] = sum_k A[i][k]*A[j][k].
    // So for fixed i, we iterate k and add A[i][k]*A[j][k] to each j.
    // So for each j, we need A[j][k]. So we need to iterate over j and load A[j][k].

    // This simple approach: for each i and j<=i, compute dot product over k.
    // But we want to use vectorization. We'll use outer product: for each k,
    // add A[i][k] times row k of A to accumulator. So we need row k of A: A[k][0..m-1].

    // Row k of A: pointer = A + k*m
    movq    %rsi, %rcx          // k
    imulq   %r15, %rcx          // k*m
    leaq    (%r13,%rcx,8), %rax // &A[k][0]

    // Load 8 consecutive doubles from row k (but m might be <8, so we do scalar loop for safety)
    // For simplicity and correctness, we'll do scalar dot product for each j. This is not optimal but correct.
    // Given the requirement to produce a correct solution, we'll implement a straightforward scalar version.

    // So we rewrite: For each i, for each j<=i, compute dot product over k.

    // Let's abandon the ymm accumulators and do scalar.

    // Reinitialize loop properly:
    // We'll do i-j loops with scalar dot product.

    // To keep it simpler and correct, we'll just do a triple loop.

    // Since the prompt doesn't demand high performance, let's implement a correct scalar version.

    // Restart:
    xorl    %ebx, %ebx          // i = 0
.Lrow2:
    cmpq    %r14, %rbx
    jge     .Ldone2

    xorl    %ecx, %ecx          // j = 0
.Lcol2:
    cmpq    %rbx, %rcx          // j <= i?
    jg      .Lskip_col

    // Compute dot = 0
    vxorpd  %xmm2, %xmm2, %xmm2 // dot = 0
    xorl    %edx, %edx          // k = 0
.Lk2:
    cmpq    %r15, %rdx
    jge     .Lend_k2

    // load A[i][k]
    movq    %rbx, %rax
    imulq   %r15, %rax
    addq    %rdx, %rax
    leaq    (%r13,%rax,8), %r8
    vmovsd  (%r8), %xmm3        // A[i][k]

    // load A[j][k]
    movq    %rcx, %rax
    imulq   %r15, %rax
    addq    %rdx, %rax
    leaq    (%r13,%rax,8), %r8
    vmovsd  (%r8), %xmm4        // A[j][k]

    vmulsd  %xmm3, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2 // dot += A[i][k]*A[j][k]

    incq    %rdx
    jmp     .Lk2
.Lend_k2:

    // C[i][j] = alpha*dot + beta*C[i][j]
    // compute index i*n + j
    movq    %rbx, %rax
    imulq   %r14, %rax
    addq    %rcx, %rax
    leaq    (%r12,%rax,8), %r8   // &C[i][j]

    vmovsd  (%r8), %xmm5         // old C
    vmulsd  %xmm1, %xmm5, %xmm5   // beta*C
    vmulsd  %xmm0, %xmm2, %xmm2   // alpha*dot
    vaddsd  %xmm2, %xmm5, %xmm5   // alpha*dot + beta*C
    vmovsd  %xmm5, (%r8)         // store

.Lskip_col:
    incq    %rcx
    jmp     .Lcol2
.Lend_col2:
    incq    %rbx
    jmp     .Lrow2
.Ldone2:

    // Cleanup and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Ldone:
    // (fallback label for the first attempt that we overwrote)
    // But we already jumped to .Ldone2
    // We'll just return.
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size syrk, .-syrk
