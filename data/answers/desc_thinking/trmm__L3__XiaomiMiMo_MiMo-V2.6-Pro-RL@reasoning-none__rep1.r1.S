// void trmm(long m, long n, double alpha, const double *A, double *B)
// Computes B = alpha * A^T * B, where A is unit lower triangular (m x m),
// B is m x n. B is overwritten.
//
// Need to compute A^T * B where A is unit lower triangular.
// (A^T)[i][k] = A[k][i]. The result row i is:
// result[i][j] = sum_{k=i}^{m-1} A[k][i] * B[k][j], with A[i][i] = 1.
// So result[i][j] = B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
// Then multiply by alpha.

.text
.globl trmm
.type trmm, @function

trmm:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    // Arguments
    // rdi = m
    // rsi = n
    // xmm0 = alpha
    // rdx = A
    // rcx = B

    movq %rdi, %r12      // r12 = m
    movq %rsi, %r13      // r13 = n
    movq %rdx, %r14      // r14 = A
    movq %rcx, %r15      // r15 = B

    // Broadcast alpha into ymm15 for vectorized loop
    vbroadcastsd %xmm0, %ymm15

    // Store alpha as double in memory for scalar tail if needed
    vmovsd %xmm0, -8(%rbp) // Use stack slot (8 bytes)

    // Test bounds
    testq %r12, %r12
    jle .Lreturn
    testq %r13, %r13
    jle .Lreturn

    // rowB = 8 (bytes per element)

    // We'll process row by row from i = 0 to m-1
    // B_col is column j, but we should organize loop differently for efficiency.
    // Instead, let's compute row i of result based on rows i..m-1 of B.
    // But to avoid overwriting B prematurely, we need to either:
    // 1) Compute in-place backward (i from m-1 down to 0), similar to triangular solves, OR
    // 2) Use a temporary buffer.
    //
    // Actually, since result[i] depends on B[k] for k >= i, and we are overwriting B in-place,
    // we must process i in decreasing order (from m-1 down to 0) so that when we compute row i,
    // rows k > i are already written with their results, which is NOT what we want.
    // Wait, this is A^T * B. Let's re-examine.
    //
    // result[i] = B[i] + sum_{k=i+1}^{m-1} A[k][i] * B[k]
    // result[i] depends on B[i] and B[k] for k > i.
    // If we process i = m-1 first, then result[m-1] = B[m-1]. Then when we process i = m-2,
    // we need original B[m-1], but it has been overwritten. So we must process in increasing order,
    // but then result[i] depends on original B[k] for k > i. So we would need original values.
    //
    // Actually wait - for TRMM (triangular matrix multiply) in-place is possible.
    // Let's check: For Left-Side, Lower, Non-transposed (LNN), B = A*B is done backward in i.
    // For Left-Side, Lower, Transposed (LNT), which is what we have (A^T * B), this is
    // B = A^T * B where A is lower triangular.
    // This is similar to solving L^T x = b? No, this is multiplication.
    // So (A^T * B)[i][j] = sum_k A^T[i][k] * B[k][j] = sum_k A[k][i] * B[k][j].
    // A[k][i] is nonzero only for k >= i (since A is lower triangular, rows below or on diag).
    // So (result)[i] = A[i][i]*B[i] + A[i+1][i]*B[i+1] + ... + A[m-1][i]*B[m-1]
    // This is exactly what we want: contribution from rows i..m-1 of B to row i of result.
    // To overwrite in-place: row i of result depends on rows i..m-1 of B.
    // If we process i = 0 first, we compute row 0 using rows 0..m-1 of B. Then for i = 1,
    // we need rows 1..m-1 of B, but row 0 has already been overwritten. That's a problem
    // only if i < k needed. Here for i=1 we need rows 1..m-1, and row 0 is already overwritten.
    // But row 0's result does NOT affect rows 1..m-1's computation.
    // Wait, yes! row i depends on rows >= i. So if we process i = 0 first, then for i = 1,
    // we need rows 1..m-1, and row 0 is already overwritten. That's a problem.
    // So we must process i = m-1 first (which depends only on row m-1), then m-2,
    // etc. No wait: row i depends on rows i..m-1. If we process i = m-1 first, it needs row m-1 only.
    // Then for i = m-2, we need rows m-2 and m-1. But row m-1 is already overwritten!
    // Hmm. So neither direction works directly.
    //
    // Wait, I had the dependency direction wrong. Let's re-examine.
    // (result)[i] = sum_{k=i}^{m-1} A[k][i] * B[k]
    // If A is unit lower triangular: A[i][i] = 1, A[k][i] for k > i is what's below diag.
    // So result[i] = B[i] * 1 + A[i+1][i]*B[i+1] + ... + A[m-1][i]*B[m-1].
    // Dependence: row i of result uses rows i..m-1 of B.
    // To compute in place, we need rows i..m-1 of B unmodified when computing row i.
    // So if we compute row i first and store it back, we've overwritten row i. Then row i-1 needs rows i-1..m-1,
    // which includes row i (already overwritten). Problem.
    // So we must compute rows in decreasing order? No: we need rows i..m-1 unmodified. If we compute row m-1 first,
    // it overwrites row m-1. Now for row m-2, we need rows m-2..m-1, but row m-1 is overwritten. Problem.
    //
    // Correct approach: compute rows in increasing order using a full temporary row?
    // No, actually the standard way to do in-place TRMM for A^T * B with lower triangular A
    // is to accumulate into a temporary row buffer, or to iterate differently.
    //
    // Actually, let's think again. The problem is B = alpha * A^T * B.
    // We can do this column by column: for each column j of B, compute alpha * A^T * B[:,j].
    // For a single column vector b = B[:,j], we compute x = alpha * A^T * b.
    // x[i] = alpha * (b[i] + sum_{k=i+1}^{m-1} A[k][i] * b[k]).
    // To do this in-place on b: x depends on b[i..m-1]. Same issue.
    // But we can accumulate x[i] going FORWARD and use already-updated values if the dependency allows.
    // It doesn't.
    //
    // Alternative: Do B = A^T * B column-by-column. For each column j, compute y = A^T * B[:,j].
    // We can do this column-wise: y[i] = sum_k A[k][i] * B[k][j].
    // If we do the multiplication as a standard matrix-vector operation with output written
    // to the same buffer, we have the aliasing issue.
    //
    // Solution: Use a temporary buffer OR modify the algorithm to store partially.
    // A simpler solution: Compute A^T * B but write into separate result array. But the problem
    // says we can overwrite B. So we can reorganize the computation to write row i of result
    // only after row i's dependencies are preserved.
    //
    // Alternative: Do the multiplication as B = B + (A^T - I) * B * alpha-based-adjustment?
    // Let's expand: A = I + L where L is strictly lower triangular.
    // A^T = I + L^T where L^T is strictly upper triangular.
    // A^T * B = B + L^T * B.
    // L^T * B: (L^T * B)[i] = sum_{k > i} L[k][i] * B[k] (since L is strictly lower, L[k][i] for k > i).
    // So result[i] = B[i] + sum_{k > i} A[k][i] * B[k] (using L[k][i] = A[k][i] for k > i).
    //
    // Now, if we compute result[i] = alpha * (B[i] + sum_{k>i} A[k][i]*B[k]),
    // then result[i] needs B[i] and B[k] for k > i.
    // If we compute i = 0 first and store result[0] back, row 0 is overwritten. But we don't need
    // row 0 for computing other rows (since we need row k for k > i). Wait no: for i=1, we need rows 2..m-1,
    // not row 0. OK so this actually works! Let me re-verify: for i, we need rows k > i.
    // If we compute row 0 first, write it back. Then for i = 1, we need rows 2..m-1, which are still original.
    // But wait, for i = 1, we need row 1 itself too? Yes, result[1] = alpha * (B[1] + sum_{k>1} A[k][1]*B[k]).
    // We need original B[1] and B[k] for k > 1. When we compute row 1, row 0 has been overwritten.
    // But row 0 is not needed for row 1's computation. So we're fine!
    // And this works for all rows. So the algorithm is:
    // For i = 0 to m-1:
    //     result[i] = alpha * (B[i] + sum_{k=i+1}^{m-1} A[k][i] * B[k])
    // Store back to B[i].
    //
    // Yes! This works because the dependency is only on rows >= i, and those rows have not been
    // Modified yet (we go in increasing order). Great!

    // Register plan:
    // r12 = m
    // r13 = n
    // r14 = A
    // r15 = B
    // ymm15 = alpha broadcast

    // We'll iterate i = 0 to m-1
    xorq %rbx, %rbx      // rbx = i

.Lrow_loop:
    cmpq %r12, %rbx
    jge .Ltrmm_done

    // r10 = pointer to B[i] (i.e., B + i*n*8)
    movq %rbx, %rax
    imulq %r13, %rax      // rax = i * n
    leaq (%r15, %rax, 8), %r10  // r10 = &B[i][0]

    // r11 = pointer to A[i][i] (start of strict lower part: i.e., A[i][i+1])
    // Actually we need A[k][i] for k > i. The address of A[k][i] is A + k*m*8 + i*8.
    // Let's precompute A_col_base = A + i*8 (column i base).
    leaq (%r14, %rbx, 8), %r11  // r11 = &A[0][i] (base of column i)

    // Now iterate over columns j = 0 to n-1
    // For vectorized processing, we want to load contiguous elements from B[i][j..j+3].
    // But the accumulation is over k (rows). For fixed j, we sum over k.
    // Alternatively, for fixed k, we accumulate into multiple j's.

    // Efficient approach: For each i, we compute row i of result.
    // result[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
    // Let's first copy B[i] into a working buffer? Or compute in place but read B[k] rows first.

    // To support SIMD over j (columns), we can:
    //   Initialize ymm_acc[j..j+3] = B[i][j..j+3]
    //   For k = i+1 to m-1:
    //       broadcast A[k][i]
    //       acc += broadcast * B[k][j..j+3]
    //   Finally multiply by alpha and store back.

    // This requires B[k] rows to be unmodified. Since we process i in increasing order and
    // k > i, rows k > i are unmodified. 

    // Initialize: load B[i][j..j+3] into accumulator
    // Vectorize over j: process n/4 chunks.

    // Let's set up loop control for j.
    movq %r13, %r8
    shrq $2, %r8            // r8 = n / 4
    testq %r8, %r8
    jz .Lscalar_tail_j

    xorq %rcx, %rcx         // rcx = j (as multiple of 4)

.Lvec_j_loop:
    cmpq %r13, %rcx
    jge .Lscalar_tail_j

    // Load B[i][j..j+3]
    vmovupd (%r10, %rcx, 8), %ymm0

    // Loop over k = i+1 to m-1
    movq %rbx, %rdx
    incq %rdx               // rdx = k = i+1

    // r11 points to &A[0][i]. Row k is at A + k*m*8 + i*8.
    // So offset from r11 is k * m * 8.
    movq %r12, %rsi
    shlq $3, %rsi           // rsi = m * 8 (bytes per row of A)

.Lvec_k_loop:
    cmpq %r12, %rdx
    jge .Lvec_k_end

    // Address of A[k][i] = A + k*m*8 + i*8 = r11 + k * (m*8)
    // Actually r11 = A + i*8. So A[k][i] = A + k*m*8 + i*8 = r11 + k*m*8.
    movq %rdx, %rax
    imulq %rsi, %rax
    vmovsd (%r11, %rax), %xmm1
    vbroadcastsd %xmm1, %ymm2

    // Address of B[k][j..j+3] = B + k*n*8 + j*8
    movq %rdx, %rax
    imulq %r13, %rax        // rax = k * n
    vmovupd (%r15, %rax, 8), %ymm3
    // B[k][j..j+3] is at B[k] + j*8 = r15 + (k*n + j)*8
    
    vfmadd231pd %ymm2, %ymm3, %ymm0

    incq %rdx
    jmp .Lvec_k_loop

.Lvec_k_end:
    // Multiply by alpha
    vmulpd %ymm15, %ymm0, %ymm0

    // Store back
    vmovupd %ymm0, (%r10, %rcx, 8)

    addq $4, %rcx
    jmp .Lvec_j_loop

.Lscalar_tail_j:
    // Scalar loop for remaining columns j
    // Compute j starting from last multiple of 4 or 0
    movq %r13, %rax
    shrq $2, %rax
    shlq $2, %rax           // rax = n - (n%4)
    movq %rax, %rcx         // rcx = starting j

.Lscalar_j_loop:
    cmpq %r13, %rcx
    jge .Lnext_i

    // Load B[i][j]
    vmovsd (%r10, %rcx, 8), %xmm0

    // Loop over k = i+1 to m-1
    movq %rbx, %rdx
    incq %rdx

    movq %r12, %rsi
    shlq $3, %rsi

.Lscalar_k_loop:
    cmpq %r12, %rdx
    jge .Lscalar_k_end

    movq %rdx, %rax
    imulq %rsi, %rax
    vmovsd (%r11, %rax), %xmm1  // A[k][i]

    movq %rdx, %rax
    imulq %r13, %rax
    vmovsd (%r15, %rax, 8), %xmm2
    // B[k][j]
    addq %rcx, %rax         // rax = k*n + j
    vmovsd (%r15, %rax, 8), %xmm2

    vfmadd231sd %xmm1, %xmm2, %xmm0

    incq %rdx
    jmp .Lscalar_k_loop

.Lscalar_k_end:
    // Multiply by alpha
    vmulsd -8(%rbp), %xmm0, %xmm0  // alpha from stack

    vmovsd %xmm0, (%r10, %rcx, 8)

    incq %rcx
    jmp .Lscalar_j_loop

.Lnext_i:
    incq %rbx
    jmp .Lrow_loop

.Ltrmm_done:
.Lreturn:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp

    // Zero out upper YMM bits
    vzeroupper

    ret

.size trmm, .-trmm
.section .note.GNU-stack,"",@progbits
