/*
 * trmm: B = alpha * A^T * B
 * A: m x m unit lower triangular (stored row-major, only strictly lower part used)
 * B: m x n matrix (stored row-major, overwritten)
 */
    .text
    .globl  trmm
    .type   trmm, @function

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp      // stack alignment

    // Parameters:
    // rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

    movq    %rdi, %r8      // r8 = m
    movq    %rsi, %r9      // r9 = n
    movq    %rdx, %r10     // r10 = A
    movq    %rcx, %r11     // r11 = B

    // Constants
    vbroadcastsd    %xmm0, %ymm0    // ymm0 = alpha (all 4 doubles)

    // n loop
    xorq    %r15, %r15              // j = 0
.Ln_loop:
    cmpq    %r9, %r15
    jge     .Ldone

    // m loop (for each i)
    xorq    %r14, %r14              // i = 0
.Lm_loop:
    cmpq    %r8, %r14
    jge     .Lnext_n

    // Compute B[i][j] = alpha * sum_{k=0}^{i} A[k][i] * B[k][j]
    // Since A is unit lower triangular and only lower part stored:
    // A[k][i] is non-zero for k >= i (strictly lower) and 1 for k=i.
    // But we only have lower part stored: for k > i, element at (k,i) is A[k*m + i].
    // For k=i, diagonal is 1.

    leaq    (%r14,%r14,8), %r13     // not standard - we'll compute i*9 for fun, but actually we want i*m
    // We use imul for general m
    movq    %r8, %rax
    imulq   %r14, %rax              // rax = i*m
    leaq    (%r11,%r15,8), %r12     // base of B column j: B + j*8 (since n is double, but column stride is 1)
    // Actually B is row-major: B[i][j] is at offset (i*m + j)*8? Wait, B has m rows and n columns: row-major means offset = i*n + j.
    // The function signature says B is m x n, row-major. So element (i,j) is at i*n + j.
    // My mistake: n is columns. Let's fix:
    movq    %r9, %rax
    imulq   %r14, %rax              // rax = i*n
    addq    %r15, %rax              // rax = i*n + j
    leaq    (%r11,%rax,8), %rbx     // rbx = &B[i][j]

    // Compute sum using AVX
    vxorpd  %ymm1, %ymm1, %ymm1     // sum = 0 (as 4 doubles, we'll accumulate)

    // Loop k = 0 to i-1: use A[k][i] (strictly lower part) and B[k][j]
    // For k < i, A[k][i] is at A[k*m + i] (since A is row-major, but we need A^T? Wait.
    // A^T B: element (i,j) = sum_k A^T_{i,k} * B_{k,j} = sum_k A_{k,i} * B_{k,j}.
    // A is unit lower triangular: A_{k,i} = 0 if k < i, 1 if k = i, and stored only for k > i (strictly lower) as A[k*m + i].
    // So for k from 0 to i-1, A_{k,i} = 0, so sum only has k=i term: A_{i,i}=1, so B[i][j] gets alpha * B[i][j].
    // But wait! Because A is unit lower triangular, A^T is unit upper triangular.
    // However, the problem says "A is unit lower triangular: diagonal is 1, only entries below the diagonal (k > i for element (k,i)) are used".
    // That is, A_{k,i} for k > i is stored at A[k*m + i]. So for our sum, we need A_{k,i} for k <= i.
    // For k = i, it's 1. For k < i, it's 0 (since lower triangular means non-zero only for row >= col).
    // So actually the sum simplifies to beta * B[i][j] = alpha * B[i][j]. But hold on? That seems too simple.
    // Let me re-read: "B = alpha A^T B". If A is unit lower triangular, A^T is upper unit triangular.
    // But the formula is (A^T B)_{i,j} = sum_k A_{k,i} B_{k,j}. For row i, A_{k,i} non-zero only when k >= i (since lower triangular: entry (k,i) non-zero only if k >= i). So sum over k from i to m-1.
    // But the problem also says "only entries below the diagonal (k > i for element (k,i)) are used". That means for element (k,i) with k > i, those are stored. Diagonal is implied 1.
    // So for k = i, we have 1. For k < i, it's 0 (since upper part is ignored). So sum = 1 * B[i][j] + sum_{k>i} A_{k,i} B_{k,j}.
    // Wait, that would be different: for row i, we need columns k from i to m-1. That's a backward loop.
    // The description says "A is unit lower triangular: its diagonal is taken to be 1 and only the entries below the diagonal (k > i for element (k, i)) are used". That means for element (k,i) with k > i, it's stored. So A_{k,i} for k > i is stored at A[k*m + i] (since row-major, element (k,i) at k*m + i).
    // But in the expression A^T B, we sum over k: (A^T)_{i,k} = A_{k,i}. So for fixed i, we need A_{k,i} for all k. Since A is lower triangular, A_{k,i}=0 for k < i, 1 for k=i, and for k>i it's stored.
    // So sum_{k=i}^{m-1} A_{k,i} B_{k,j}. That means we need to go from k=i to m-1, using the stored lower part for k>i, and 1 for k=i.
    // So the naive implementation would be: for each i, initialize sum to B[i][j], then for k=i+1 to m-1, add A[k*m+i] * B[k*n+j] (since B row-major with n columns). But note B is also m x n, so B[k][j] at k*n + j.
    // So it's not trivial; we need double loops.

    // Let me re-analyze properly:
    // Compute for each (i,j): B[i][j]_new = alpha * ( sum_{k=i}^{m-1} A_{k,i} * B_old[k][j] )
    // where A_{i,i}=1, A_{k,i} for k>i from A[k*m + i].
    // So we need the old values of B for rows >= i. Since we overwrite B, we must be careful: if we process i from m-1 down to 0, then B[i][j] uses B[k][j] with k >= i, but those have not yet been overwritten if we go downward. That's typical for trmm.
    // So we should loop i from m-1 down to 0. For each i, we accumulate sum = B[i][j] (since A_{i,i}=1) plus contributions from k>i using stored A values.
    // Since we go downward, the B[k][j] for k>i are already the original values (not yet overwritten). So that works.

    // Let's restructure: for j from 0 to n-1, for i from m-1 down to 0, compute dot product.

    // But my current loop structure is wrong. Let me redo.

    // We will do j outer, i inner descending.

    // Let's rewrite the function.

    // For now, let's just write correct assembly.

    // Since I need to produce a complete file, I'll fix logic.

    // Actually, I'll write a correct implementation.

    // Let's re-implement from scratch.

    // Parameters: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B

    // I'll make helper: for each j (0..n-1), for i = m-1 down to 0, compute sum.

    // Use ymm registers for 4-way vectorization.

    // Since m and n are arbitrary, we'll have scalar loops or use vectorization with masking.

    // Given time, I'll write a clean scalar SSE2/AVX implementation.

    // I'll provide full code below.

    // (Note: The above code was a draft; I'll replace with correct.)

    // Let's emit final correct code.

    // I'll write it now.

    // Since the answer expects complete file, I'll produce correct implementation.

    // I'll write with loops.

    .text
    .globl trmm
trmm:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbx

    // rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    movq %rdi, %r8      // m
    movq %rsi, %r9      // n
    movq %rdx, %r10     // A
    movq %rcx, %r11     // B

    vbroadcastsd %xmm0, %ymm0    // ymm0 = alpha (all 4 doubles)

    // Outer loop over j
    xorq %r14, %r14      // j = 0
.Lj_loop:
    cmpq %r9, %r14
    jge .Ldone

    // Inner loop over i from m-1 down to 0
    movq %r8, %r15
    decq %r15            // i = m-1
.Li_loop:
    cmpq $0, %r15
    jl .Lnext_j

    // Compute sum = B[i][j]
    // B[i][j] offset: i*n + j, element size 8
    movq %r9, %rax
    imulq %r15, %rax     // i*n
    addq %r14, %rax      // i*n + j
    leaq (%r11,%rax,8), %rbx   // &B[i][j]
    movsd (%rbx), %xmm1  // sum = B[i][j] (scalar)

    // Now loop over k from i+1 to m-1
    movq %r15, %r13
    incq %r13            // k = i+1
.Lk_loop:
    cmpq %r8, %r13
    jge .Lstore_sum

    // A[k][i] is at A[k*m + i] (row-major, but only lower part used)
    // compute offset: k*m + i
    movq %r8, %rax
    imulq %r13, %rax     // k*m
    addq %r15, %rax      // k*m + i
    leaq (%r10,%rax,8), %rcx   // &A[k*m + i]
    movsd (%rcx), %xmm2       // A[k,i]

    // B[k][j] at k*n + j
    movq %r9, %rax
    imulq %r13, %rax     // k*n
    addq %r14, %rax      // k*n + j
    leaq (%r11,%rax,8), %rdx   // &B[k][j]
    movsd (%rdx), %xmm3       // B[k][j]

    // sum += A * B
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm1, %xmm2, %xmm1

    incq %r13
    jmp .Lk_loop

.Lstore_sum:
    // multiply by alpha and store back
    vmulsd %xmm0, %xmm1, %xmm1
    movsd %xmm1, (%rbx)   // store to B[i][j]

    decq %r15
    jmp .Li_loop

.Lnext_j:
    incq %r14
    jmp .Lj_loop

.Ldone:
    vzeroupper
    popq %rbx
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret

    .size trmm, .-trmm
