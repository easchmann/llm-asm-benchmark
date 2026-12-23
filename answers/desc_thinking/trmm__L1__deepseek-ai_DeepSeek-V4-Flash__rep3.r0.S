/*
 * trmm: Compute B = alpha * (B + A^T * B) for unit lower triangular A
 * A is m x m unit lower triangular (diagonal = 1, only below-diagonal used)
 * B is m x n, row-major, overwritten with result.
 * A and B do not overlap.
 *
 * Requirements: SSE2, AVX, AVX2 allowed. No AVX-512.
 * System V calling convention: 
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 */
    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp          // local storage for vectors and loop counters

    // Save parameters into locals (since we'll clobber some)
    movq    %rdi, -8(%rbp)     // m
    movq    %rsi, -16(%rbp)    // n
    movsd   %xmm0, -24(%rbp)   // alpha
    movq    %rdx, -32(%rbp)    // A
    movq    %rcx, -40(%rbp)    // B

    // Precompute m, n for indexing
    movq    -8(%rbp), %r12     // m
    movq    -16(%rbp), %r13    // n

    // If m <= 1, nothing to do (no below-diagonal entries)
    cmpq    $1, %r12
    jle     .done

    // Main loop over rows i = 0 .. m-1 (in increasing order as required)
    // For each row i, we process all columns j.
    // We'll use a vectorized approach for columns 0..n-1.

    xorq    %r14, %r14         // i = 0
.Lrow_loop:
    // Row index i = r14
    // Compute base offset for B row i: i*n
    imulq   %r13, %r14, %r8    // r8 = i*n
    // Base pointer to B[i][j] = B + r8
    leaq    (%rcx,%r8,8), %r9  // B_row_i = B + i*n*8 (double bytes)

    // For each k from i+1 to m-1:
    //   B[i][j] += alpha * A[k][i] * B[k][j]
    // Because alpha is applied once outside the sum, but we can fold it inside.

    // We'll accumulate sums in vector registers per column group.
    // Process n columns in blocks of 4 (double) using AVX2 (256-bit) or 2 (128-bit)
    // We'll use 128-bit SSE for simplicity and portability, but can unroll.

    // We'll maintain a vector sum for each column group.
    // For simplicity, we'll process all columns for a fixed i, by looping over k.

    // Save i for later, use r14 as i
    movq    %r14, %r15         // temp store i

    // For each k = i+1 to m-1:
    movq    %r14, %r10         // k = i+1
    incq    %r10
.Lk_loop:
    cmpq    %r12, %r10
    jge     .Ldone_k_loop

    // A[k][i] = A + k*m + i  (row-major, col=i)
    // Compute ptr_A = A + (k*m + i)*8
    movq    %r10, %rax
    imulq   %r12, %rax         // k*m
    addq    %r14, %rax         // + i
    leaq    (%rdx,%rax,8), %r11 // ptr_A_ki

    // Load scalar A[k][i]
    movsd   (%r11), %xmm1      // xmm1 = A[k][i]

    // Since alpha is common, we can multiply by alpha later.
    // But we can also accumulate alpha*A[k][i] * B[k][j] into sum[j].
    // We'll process columns in blocks of 4 (double) using AVX2.

    // Determine number of full 4-vector blocks: n/4, remainder
    movq    %r13, %rax
    movq    %rax, %r9          // n
    shrq    $2, %r9            // blocks of 4 = n/4
    shlq    $2, %r9            // bytes offset for full blocks

    // For each block index b = 0 .. n/4-1
    xorq    %rbx, %rbx         // b = 0
.Lblock_loop:
    cmpq    %r9, %rbx
    jge     .Lblock_done

    // Load 4 doubles from B[k][j4..j4+3] where j4 = 4*b
    // Compute B[k][j] = B + k*n + j
    movq    %r10, %rax
    imulq   %r13, %rax         // k*n
    addq    %rbx, %rax         // + j (j = 4*b, but need 4*b, so compute offset)
    // Actually we need j = 4*b, so B_k_offset = (k*n + 4*b)*8
    imulq   $8, %r13, %rcx     // n*8 (for later)
    // easier: compute byte offset = (k*n + 4*b)*8
    movq    %r10, %rax
    imulq   %r13, %rax         // k*n
    shlq    $2, %rbx           // 4*b
    addq    %rbx, %rax         // k*n + 4*b
    shlq    $3, %rax           // *8
    leaq    (%rcx,%rax), %rdi  // rdi = B + (k*n+4*b)*8 (but rcx is n*8, so we add)
    // Actually let's recompute cleanly below.

    // Cleaner: we'll use pointer arithmetic.
    // B_row_k = B + k*n*8
    movq    %r10, %rax
    imulq   %r13, %rax         // k*n
    shlq    $3, %rax           // *8
    addq    %rcx, %rax         // + B (but we need original B, not rcx)
    // We clobbered rcx earlier, better save B pointer.

    // Let's allocate registers more carefully.
    // We'll use: rdi = B base, rsi = A base, but they are args. 
    // Better to recalc.

    // This is getting messy. Let's use stack for loop vars.

    // Rewrite with clarity:
    // Use local stack for i,k,b etc.

    // I'll restructure with a simpler approach: 
    // For each i, for each k>i, for each j: do scalar 
    // But that's too slow. Let's vectorize using SSE (4 doubles) with a loop over columns.

    // Efficient approach: 
    // For each i, allocate a vector accumulator for n columns (or process in chunks).
    // Since we don't know n at compile time, we'll process column blocks of 4 (SSE) or 8 (AVX2).
    // We'll use SSE: 2 doubles per register (128-bit) if we want portability, but AVX2 gives 4. Let's use SSE for simplicity.

    // Actually, let's implement with SSE: process 2 columns at a time (one 128-bit vector of doubles).
    // But we can do 4 doubles with AVX2. Let's do AVX2.

    // I'll implement the following algorithm:
    // 1. For each row i (0 to m-1):
    //    - Initialize sum vector S = 0 (for n columns processed in chunks)
    //    - For k = i+1 to m-1:
    //        - Load scalar a = A[k][i]
    //        - For each column block (4 doubles): 
    //            - Load vector B[k][j:j+4]
    //            - Multiply by a (broadcast) and accumulate into S block
    //    - After loop, add original B[i][j] (scaled by alpha) plus S, multiply by alpha.
    //          Actually we want alpha*(B[i][j] + sum), so we can do:
    //          result = alpha*B[i][j] + alpha*sum = alpha*(B[i][j]+sum)
    //    - But we can also accumulate alpha*B[i][j] directly.

    // To simplify, we'll do:
    //    For each k, sum += a * B[k][j]
    //    After all k, store B[i][j] = alpha * (B[i][j] + sum)

    // We'll process columns in blocks of 4 (AVX2) with remainder.

    // Let's start over cleanly with a clear register plan.

    // Save B and A base addresses on stack
    movq    %rdx, -48(%rbp)    // A
    movq    %rcx, -56(%rbp)    // B (save B original)

    // Loop over i
    xorq    %r14, %r14
.Li_loop:
    cmpq    %r12, %r14         // i < m?
    jge     .Li_done

    // For each i, we'll iterate over columns in blocks of 4 (AVX2)
    // We'll maintain accumulator vectors for each block.
    // Since n is runtime, we'll allocate space on stack for accumulators? 
    // That's not possible. Instead, we'll process each block separately: for each block, 
    // initialize sum vector to zero, then for each k accumulate, then write back.

    // So for a given i, we loop over block index b = 0 .. (n/4)-1
    // and also handle remainder columns (n%4) with scalar loop.

    // Compute n_div4 = n/4, n_rem = n%4
    movq    %r13, %rax
    xorq    %rdx, %rdx
    movq    %rax, %rcx
    shrq    $2, %rcx           // n/4
    movq    %rcx, %r9         // block count
    movq    %rax, %rcx
    shlq    $2, %rcx
    subq    %rcx, %rax        // n - 4*blocks = remainder
    movq    %rax, %r10        // remainder count

    // For each block b = 0 .. r9-1
    xorq    %r15, %r15        // b = 0
.Lb_loop:
    cmpq    %r9, %r15
    jge     .Lb_done

    // Initialize AVX vector accumulator to zero
    vxorpd  %ymm0, %ymm0, %ymm0   // ymm0 = sum vector (4 doubles) for this block

    // For each k = i+1 to m-1
    movq    %r14, %r11
    incq    %r11               // k = i+1
.Lk_loop2:
    cmpq    %r12, %r11
    jge     .Lk_done2

    // Compute A[k][i] scalar
    // A = baseA (from stack), index = k*m + i
    movq    -48(%rbp), %rdx    // A base
    movq    %r11, %rax
    imulq   %r12, %rax         // k*m
    addq    %r14, %rax         // + i
    leaq    (%rdx,%rax,8), %rbx
    vmovsd  (%rbx), %xmm1      // scalar a in xmm1
    vbroadcastsd %xmm1, %ymm1  // ymm1 = {a,a,a,a}

    // Compute B[k][j_start .. j_start+3] where j_start = 4*b
    // B pointer = baseB + (k*n + 4*b)*8
    movq    -56(%rbp), %rcx    // B base
    movq    %r11, %rax
    imulq   %r13, %rax         // k*n
    shlq    $2, %r15           // 4*b (careful, we have r15 as b, but we need to scale)
    // Actually r15 is block index, we need 4*b
    movq    %r15, %rdi         // save block index
    shlq    $2, %rdi           // 4*b
    addq    %rdi, %rax         // k*n + 4*b
    shlq    $3, %rax           // *8
    leaq    (%rcx,%rax), %rsi  // ptr to B[k][4b]

    // Load 4 doubles
    vmovupd (%rsi), %ymm2      // ymm2 = B[k][4b..4b+3]

    // Accumulate: sum += a * B[k][...]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm0

    incq    %r11
    jmp     .Lk_loop2
.Lk_done2:

    // Now we have sum = sum over k of a*B[k][j]
    // We need to add original B[i][j] and multiply by alpha
    // Compute B[i][4b..4b+3] pointer
    movq    -56(%rbp), %rcx    // B base
    movq    %r14, %rax
    imulq   %r13, %rax         // i*n
    shlq    $2, %r15           // 4*b (r15 is block index)
    movq    %r15, %rdi
    shlq    $2, %rdi           // 4*b
    addq    %rdi, %rax
    shlq    $3, %rax
    leaq    (%rcx,%rax), %rsi  // ptr to B[i][4b]

    // Load B[i][4b..4b+3]
    vmovupd (%rsi), %ymm2      // ymm2 = B[i][...]

    // Add to sum: sum = B[i] + sum
    vaddpd  %ymm2, %ymm0, %ymm0

    // Multiply by alpha (broadcast)
    movsd   -24(%rbp), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0

    // Store back
    vmovupd %ymm0, (%rsi)

    // Next block
    incq    %r15
    jmp     .Lb_loop
.Lb_done:

    // Handle remainder columns (n%4) scalar
    movq    %r10, %r15         // r15 = n%4
    testq   %r15, %r15
    jz      .Lrem_done

    // For rj = 0 .. n%4-1, j = n - (n%4) + rj
    movq    %r13, %rax
    subq    %r10, %rax         // j_start = n - remainder
    movq    %rax, %r11         // j = n - rem

.Lrem_loop:
    // We need to compute sum over k for this column j
    // sum = 0
    xorpd   %xmm0, %xmm0       // xmm0 = sum (scalar)

    // for k = i+1 to m-1
    movq    %r14, %r8
    incq    %r8
.Lrem_k_loop:
    cmpq    %r12, %r8
    jge     .Lrem_k_done

    // A[k][i] scalar
    movq    -48(%rbp), %rdx
    movq    %r8, %rax
    imulq   %r12, %rax
    addq    %r14, %rax
    leaq    (%rdx,%rax,8), %rbx
    movsd   (%rbx), %xmm1      // a

    // B[k][j]
    movq    -56(%rbp), %rcx
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r11, %rax         // j
    leaq    (%rcx,%rax,8), %rsi
    movsd   (%rsi), %xmm2      // B[k][j]

    // sum += a * B[k][j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r8
    jmp     .Lrem_k_loop
.Lrem_k_done:

    // Compute B[i][j] (original) and add, then multiply alpha
    movq    -56(%rbp), %rcx
    movq    %r14, %rax
    imulq   %r13, %rax
    addq    %r11, %rax
    leaq    (%rcx,%rax,8), %rsi
    movsd   (%rsi), %xmm2      // B[i][j]
    addsd   %xmm2, %xmm0       // sum + B[i][j]
    movsd   -24(%rbp), %xmm1   // alpha
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rsi)

    incq    %r11
    decq    %r15
    testq   %r15, %r15
    jnz     .Lrem_loop
.Lrem_done:

    // Next i
    incq    %r14
    jmp     .Li_loop
.Li_done:

.done:
    // Restore registers and return
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmm, .-trmm
