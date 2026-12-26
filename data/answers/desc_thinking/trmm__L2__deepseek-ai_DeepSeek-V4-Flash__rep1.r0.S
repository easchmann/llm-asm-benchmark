.text
.globl trmm
.type trmm, @function

// void trmm(long m, long n, double alpha, const double *A, double *B)
// rdi=m, rsi=n, rdx=alpha, rcx=A, r8=B

trmm:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Save alpha in xmm0? Actually alpha is in xmm0 (System V: double in xmm0)
    // We will keep it there.

    // We'll compute C = alpha * A^T * B.
    // Since A is unit lower triangular, A^T is unit upper triangular.
    // The defining formula: for each i=0..m-1, for each j=0..n-1:
    //   C[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
    // because A^T[i][k] = A[k][i], and for unit upper: diagonal 1.

    // Optimized: we can do backwards substituting, computing from last row to first.
    // For i from m-1 down to 0:
    //   scale B[i][j] by alpha
    //   for k = i+1 .. m-1:
    //        B[i][j] += alpha * A[k][i] * B[k][j]
    // But careful: this overwrites B in place; because we read B[k][j] that we have already updated? not a problem if we go from bottom up.

    // We'll do exactly that:
    // For row i from m-1 down to 0:
    //   load alpha into scalar, then for each column j, compute B[i][j] = alpha * B[i][j] + sum_{k>i} alpha*A[k][i]*B[k][j]
    // We can vectorize over columns (n). We'll use ymm registers for 4 doubles at a time.
    // So we process n in chunks of 4, remainder scalar.

    movq %rdi, %r9          // r9 = m
    movq %rsi, %r10         // r10 = n

    // Precompute row stride in bytes for B and A
    // B row stride = n * 8
    movq %r10, %rax
    shlq $3, %rax
    movq %rax, %r11         // r11 = n*8 (B stride bytes)

    // A is m x m, store only lower part, but we access A[k][i] for k>i (lower part). Row stride for A is m*8.
    movq %r9, %rax
    shlq $3, %rax
    movq %rax, %r12         // r12 = m*8 (A stride)

    // We'll iterate i from m-1 down to 0 (signed long)
    leaq -1(%r9), %rax      // i = m-1
    movq %rax, %r13         // r13 = i (long)

.Lloop_i:
    cmp $0, %r13
    jl .Lend

    // ===== Inner: process all columns =====
    // Setup pointers: 
    // B_i = B + i*n (row i)
    // For k>i we will loop k from i+1 to m-1 and load A[k][i] scalar and B[k][j] vector.
    // Compute address of B[i] in r14
    movq %r8, %r14
    movq %r13, %rax
    imulq %r10, %rax        // i*n
    shlq $3, %rax
    addq %rax, %r14         // r14 = &B[i][0]

    // Loop over k from i+1 to m-1
    movq %r13, %rax
    incq %rax               // k = i+1
    movq %rax, %r15         // r15 = k

.Lloop_k:
    cmp %r9, %r15           // if k >= m break
    jge .Ldone_k

    // Load scalar A[k][i] from A matrix.
    // A is row-major, A[k][i] at offset k*m + i, that is k*strideA + i*8.
    movq %rcx, %rax
    movq %r15, %rbx
    imulq %r12, %rbx        // k*m*8
    addq %rbx, %rax
    movq %r13, %rbx
    shlq $3, %rbx
    addq %rbx, %rax         // rax = &A[k][i]
    vmovsd (%rax), %xmm1    // xmm1 = A[k][i]

    // Also load alpha into another reg? we already have it in xmm0.
    // We want alpha * A[k][i] as a scalar multiplicand.
    vmulsd %xmm0, %xmm1, %xmm2   // xmm2 = alpha * A[k][i]

    // Broadcast to ymm
    vbroadcastsd %xmm2, %ymm2

    // B[k] row address = B + k*n
    movq %r8, %rax
    movq %r15, %rbx
    imulq %r10, %rbx        // k*n
    shlq $3, %rbx
    addq %rbx, %rax         // rax = &B[k][0]

    // Process columns in blocks of 4
    xorq %rcx, %rcx         // j = 0
.Lloop_j_vec:
    addq $4, %rcx
    cmpq %r10, %rcx
    jg .Lloop_j_scalar_prepare   // if j > n-4, fallback

    subq $4, %rcx           // back to j

    // Load 4 doubles from B[i] at columns j..j+3
    movq %r14, %rbx
    shlq $3, %rcx
    addq %rcx, %rbx         // rbx = &B[i][j]
    vmovupd (%rbx), %ymm3   // current B[i][j]

    // Load 4 doubles from B[k][j]
    movq %rax, %rdx
    addq %rcx, %rdx         // rdx = &B[k][j]
    vmovupd (%rdx), %ymm4

    vmulpd %ymm2, %ymm4, %ymm4   // ymm4 = (alpha*A[k][i]) * B[k][j]
    vaddpd %ymm4, %ymm3, %ymm3   // +=
    vmovupd %ymm3, (%rbx)   // store back

    // Increment j by 4
    addq $32, %rcx          // 4*8 bytes
    shrq $3, %rcx           // convert to column index
    jmp .Lloop_j_vec

.Lloop_j_scalar_prepare:
    // j = rcx is already n (since we went past) but adjust
    subq $4, %rcx           // j = last processed +4? Actually rcx is 4*C where C = count of vectors. We'll recalc.
    // easier: start j from 0 again:
    xorq %rcx, %rcx
.Lloop_j_scalar:
    cmpq %r10, %rcx
    jge .Ldone_j

    // scalar computation
    movq %r14, %rbx
    movq %rcx, %rdx
    shlq $3, %rdx
    addq %rdx, %rbx         // &B[i][j]
    vmovsd (%rbx), %xmm3

    movq %rax, %rdx
    addq %rdx, %rbx? wait need B[k][j]
    // recalc B[k][j]
    addq %rdx, %rax        // careful junk

    // better:
    movq %rax, %rdx         // base B[k]
    movq %rcx, %rsi
    shlq $3, %rsi
    addq %rsi, %rdx         // &B[k][j]
    vmovsd (%rdx), %xmm4

    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%rbx)

    incq %rcx
    jmp .Lloop_j_scalar

.Ldone_j:
    // next k
    incq %r15
    jmp .Lloop_k

.Ldone_k:
    // Now multiply B[i][j] by alpha for all j
    // Actually our algorithm accumulates alpha*A*B into B[i], then we must scale by alpha
    // Because we added alpha*A*B to B[i]. But we started with original B[i].
    // The final formula is alpha*B_old[i] + sum alpha*A*B[k].
    // We already have sum alpha*A*B[k], and we have leftover original B[i].
    // So we must scale B[i] by alpha and add to the accumulated sum.
    // So at this point B[i][j] = original B[i][j] + sum_{k>i} alpha*A[k][i]*B[k][j]
    // We need to multiply the entire row by alpha.
    // So now loop j=0..n-1: B[i][j] *= alpha
    // We could do vectorized multiply by alpha.

    // We'll do that now.
    xorq %rcx, %rcx
.Lscale_j_vec:
    addq $4, %rcx
    cmpq %r10, %rcx
    jg .Lscale_j_scalar_prepare

    subq $4, %rcx
    movq %r14, %rbx
    shlq $3, %rcx
    addq %rcx, %rbx
    vmovupd (%rbx), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3   // alpha * value
    vmovupd %ymm3, (%rbx)
    addq $32, %rcx
    shrq $3, %rcx
    jmp .Lscale_j_vec

.Lscale_j_scalar_prepare:
    xorq %rcx, %rcx
.Lscale_j_scalar:
    cmpq %r10, %rcx
    jge .Lscale_done
    movq %r14, %rbx
    movq %rcx, %rdx
    shlq $3, %rdx
    addq %rdx, %rbx
    vmovsd (%rbx), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%rbx)
    incq %rcx
    jmp .Lscale_j_scalar

.Lscale_done:
    // next i
    decq %r13
    jmp .Lloop_i

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size trmm, .-trmm
