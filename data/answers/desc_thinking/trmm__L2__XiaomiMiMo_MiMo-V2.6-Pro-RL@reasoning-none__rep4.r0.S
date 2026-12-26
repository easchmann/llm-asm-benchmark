.section .text
.globl trmm
.p2align 4
trmm:
    # Detailed register allocation:
    # rdi = m (rows of A, rows of B input, cols of B)
    # rsi = n (cols of B)
    # xmm0 = alpha
    # rcx = A (base pointer)
    # rdx = B (base pointer)
    #
    # For each column j of B (and A^T):
    #   Compute i-th row of y := alpha * A^T * x, where y_i = alpha * sum_{p=1..i} A[(p-1)*m + (i-1)] * x_{p-1}
    #   The unit diagonal implies A[(i-1)*m + (i-1)] = 1 implicitly, so we start the sum with x_{i-1} * alpha.
    #
    # Vectorized strategy: compute a block of y values at once.
    # A is accessed column-wise: col i of A^T is the i-th column of A... Wait, we need element (p-1, i-1) of A.

    # We will process B in blocks of columns to fit in registers.
    # Given constraints on vector registers, let's process 4 columns of B at once, using AVX (32 bytes = 4 doubles).
    # Or just iterate simply and vectorize over i or j.

    # Let's choose to vectorize over j (columns of B). We will load a 2x2 or 4x2 block.

    # Simplified approach: vectorize the inner loop over j (columns).
    # For a fixed i (row of y):
    #   y_i (for all j) = alpha * x_i (all j)   [diagonal term]
    #                 + alpha * sum_{p=0..i-2} A[p*m + i-1] * x_p
    #
    # Logic:
    # Let's iterate i from 0 to m-1.
    # For each i:
    #   Load row i of B (input) into a vector (or multiple vectors).
    #   Scale by alpha.
    #   Add to output row i.
    #   Then look ahead to output rows i+1 ... m-1, adding alpha * A[i*m + k] * row_i_input to them.
    #   But that requires reading B again...

    # Better: Read row i of B, scale by alpha -> call it `scaled_row_i`.
    # Store it in output row i.
    # Then for all k > i: output_row_k += scaled_row_i * A[i*m + k].
    # A[i*m + k] for k>i is precise.

    # Wait, A is lower triangular. A[k, i] is used where k > i.
    # y_i = sum_{p=1..i} A_{p-1, i-1} x_{p-1}
    #   = x_{i-1} + sum_{p=1..i-1} A_{p-1, i-1} x_{p-1}
    # element A[p-1, i-1] is at row p-1, col i-1.
    # so we need the column i-1 of A, elements 0 to i-2.
    # Let's form the output row i from scratch.

    # Initialize output row i.
    # We accumulate over p.

    # Let's use AVX2 ymm registers.
    # We will iterate over j (columns of B).
    # Suppose n is large. We will do chunks of 4 columns.

    # Let's do a straightforward loop implementation.

    # -- Parameters --
    # rdi = m
    # rsi = n
    # xmm0 = alpha
    # rcx = A
    # rdx = B

    # Preserve non-volatile registers if needed. rcx, rdx, rdi, rsi, r8-r11 are volatile.
    # We can use r8-r11, eax, ebx (need push), etc. Let's use r8-r11.

    # Implementation Plan:
    # Loop over i from 0 to m-1:
    #   The element A[i-1, j-1]?
    #   Let's stick to 0-indexed math.
    #   y[i, j] = alpha * sum_{k=0}^{i} A[k, i] * x[k, j]
    #   because A is unit lower triangular, A's diagonal is 1.
    #   But wait, the problem says "strictly lower part stored... diagonal is assumed 1".
    #   So A_pq is 0 for p < q, 1 for p == q, and A[p, q] is stored for p > q.
    #   In row-major, element (r, c) is at index r*m + c.
    #   We need A[k, i] where k=0..i.
    #   A[i, i] is 1 (implicit).
    #   A[k, i] for k < i is available at offset k*m + i.

    #   y[i, j] = alpha * ( 1 * x[i, j] + sum_{k=0}^{i-1} A[k, i] * x[k, j] )

    #   We can compute this row by row.
    #   For row i:
    #   Scale x[i, j] by alpha.
    #   Then for k from 0 to i-1:
    #     y[i, j] += alpha * A[k, i] * x[k, j]

    #   But we need to keep x rows around if we want to reuse them.
    #   Or, we can overwrite B in-place!
    #   Since we process row by row, when we finish row i, we can't overwrite B[i] yet because future rows k > i need A[i, k] (which is lower) ... wait.
    #   For row n (next), we need x rows 0..n.
    #   If we overwrite B[k, j] with y[k, j], can we use it?
    #   No, because y = alpha * A^T x. The formula for y[i] uses x[k].
    #   If we overwrite x[k] with y[k] as we go, we lose x[k] for future rows.
    #   Wait, y_k = alpha * sum_{p<=k} A_{p, k} x_p. This depends on x.
    #   If we compute y and store in B, we must have computed all y that depend on x_k before overwriting B_k.
    #   But y_n depends on x_k for all k<=n.
    #   So if we process rows 0..m-1 sequentially:
    #   When computing row i, we need x[0..i].
    #   If we store row i directly into B[i], we lose x[i].
    #   We can't store row i directly.

    #   Alternative: store columns of Y? No, B is row-major.
    #   But we can process row i, store it temporarily, etc.
    #   Actually, we can overwrite B!
    #   Let's look at the dependencies.
    #   y_i depends on x_0 ... x_i.
    #   If we compute y_i and store it in B[i], we destroy x_i.
    #   y_{i+1} needs x_0 ... x_{i+1}.
    #   So yes, we can overwrite x_i ONLY AFTER computing y_{i+1}.
    #   So we need one row buffer? No, just delay writing y_i by one iteration?
    #   Still, y_i is needed for future ?? No!
    #   The right hand side is x (old B). The left is y (new B).
    #   y_N depends on x_k (k<=N).
    #   If we write to B directly, B holds x.
    #   Once we compute y_N, can we write it to B[N]? No, because y_{N+1} needs x_N.
    #   So we need to keep x_N around until y_{N+1} is computed.
    #   Since row working matters, let's process column by column!
    #   For a fixed column j (0 <= j < n):
    #     Compute y_i = alpha * sum_{k<=i} A_{k,i} x_{k,j}.
    #     Here x_{k,j} is needed.
    #     If we write y_i to B[i, j], we overwrite x_{i, j}.
    #     y_{i+1} needs x_{i, j}. So we can't overwrite B[i, j] immediately.
    #     However, if we process column by column, the entire rest of the matrix (other columns) is safe.
    #     We just need 2 temporary registers for x_i and y_i.
    #     Accumulate y_i in a register, write it to B[i, j], read x_{i, j} into a register FIRST.
    #     Wait: y_i uses x_i.
    #     Steps for column j:
    #     accumulate = 0
    #     for i from 0 to m-1:
    #       read x_i
    #       y_i = alpha * x_i + accum
    #       write y_i
    #       accum = y_i + sum_{k<=i} ...
    #     No.
    #     y_i = alpha * x_i + sum_{k < i} alpha * A_{k, i} x_k.
    #     The sum over k < i is tricky. A_{k, i} is in column i.
    #     It's a dot product of x[0..i-1] with A[0..i-1, i].
    #     This is a matrix-vector product!
    #     We can do this as a standard triangular solve.

    #   Optimization: GEPB or general blocked.
    #   But simple SVT/BLAS approach is best.

    #   Register usage for vectorized inner loop over n (columns of B):
    #   We want to compute one row of y at a time.
    #   To compute row i of y, we need:
    #     alpha * x_i
    #     + alpha * sum_{k<i} A_{k,i} x_k
    #   Let's flip the loops!
    #   for i from 0 to m-1:
    #     for k from 0..i-1: ...
    #   Let's do:
    #   for i from 0 to m-1:
    #     # We want to compute y_i.
    #     # We can do it by updating.
    #     # Let's overwrite B in a way that works.
    #     # Actually, standard approach:
    #     # y_i = alpha * x_i + sum_{k<i} alpha * A_{k,i} * x_k
    #     # This requires all x_k where k<i.
    #     # So we can't overwrite B rows until they are used by all future rows.
    #     # That means we can only overwrite B[k] when i > k.
    #     # BUT y_i is ONLY useful to be stored.
    #     # Let's use a temporary buffer? No.
    #     # What if we update from the back?
    #     # y_{m-1} = alpha * x_{m-1} + sum_{k<m-1} ...
    #     # y_{m-2} = alpha * x_{m-2} + ...
    #     # Still need x's.

    #     # Let's change perspective.
    #     # y = A^T x.
    #     # y_i = sum_{k<=i} A_{k,i} x_k
    #     # We can compute this using the "for i from 0..m-1, y += A_col_i * x_i" approach?
    #     # No.

    #   Let's process the matrix in blocks of columns to make vectorization easy.
    #   Let's use 2 or 4 columns.
    #   But standard row-by-row trmm:
    #   for i from 0 to m-1:
    #     temp = alpha * x_i (vector of n elements)
    #     B_i = temp + sum_{k<i} alpha * A_{k,i} * x_k
    #     Since x_k are needed for future i, we can't overwrite B_i until all computing is done.

    #   Let's notice that we only need 1 scalar for the column loop!
    #   for j = 0 to n-1:
    #     for i = 0 to m-1:
    #       B[j, i] = ...
    #   (Assuming row-major i,j -> j*(m) + i? No, i*n + j).

    #   Wait! The requirement is "Answer with the complete .S file".
    #   We can use a temporary stack buffer to hold row i? No, m is runtime.
    #   But we CAN use registers.

    #   Let's do the standard BLAS approach:
    #   Process columns of B in chunks of 4 (using AVX, ymm).
    #   For a chunk of columns J:
    #     for i = 0 to m-1:
    #       r = load B[i, J] (col-major vector?) No, B is row-major.
    #       Row-major B[i, j] -> j is contiguous.
    #       So for a fixed i, B[i, j] is contiguous in memory!
    #       Perfect.
    #       We can load 4 elements of B[i, J] into an AVX register.
    #       We can compute y_i for these 4 columns.

    #       y_i = alpha * x_i + sum_{k<i} alpha * A_{k,i} x_k.
    #       Problem: x_k are overwritten when we write y_k.
    #       Solution:
    #       For a fixed i:
    #       We CANNOT write y_i to B[i] immediately if x_i is needed later.
    #       But x_i is needed for computing y_n (n > i).
    #       Since we loop i from 0 to m-1, when computing y_i, we are about to overwrite B[i].
    #       If we overwrite B[i], then B[i] is no longer x_i.
    #       BUT for the rest of the loop (i+1 ... m-1), we need x_i.
    #       So we CANNOT overwrite B[i].

    #       Is there a way?
    #       YES! Since we process rows 0 to m-1:
    #       Compute y_i.
    #       Store y_i in B[i].
    #       But wait, y_{i+1} needs x_i.
    #       We destroyed x_i!

    #       Let's look at the formula again.
    #       y_i = alpha * x_i + sum_{k<i} alpha * A_{k,i} x_k.
    #       If we accumulate as we go *forward*:
    #     y_0 = alpha * x_0
    #     B_0 = y_0
    #     y_1 = alpha * x_1 + alpha * A_{0,1} x_0 ... We lost x_0.

    #       Let's try this:
    #       Read x_i.
    #       We need to compute it and store it, but ALSO use it for future rows.
    #       Instead of storing it and re-reading it, let's keep x_i in a register!
    #       No, we have 4 columns (vector ymm) and we need to keep all of them? That's only 1 ymm.
    #       But we need x_0 ... x_i for future rows.
    #       If we have 1 ymm for each x_k, we'd run out of registers quickly (m is unbounded).

    #       Another approach: Loop over columns j (scalar inner loop over rows).
    #       for j = 0 to n-1:
    #         # Compute column j of Y into a temporary buffer? No.
    #         for i = 0 to m-1:
    #           acc = alpha * x[i, j]
    #           for k = 0 to i-1:
    #             acc += alpha * A[k, i] * x[k, j]
    #           y[i, j] = acc
    #         This requires x[k, j] to be preserved. But y[i, j] is written to B[i, j].
    #         If we write y[i, j] to B[i, j], then x[i, j] is destroyed for future k.
    #         But notice: we compute i from 0 to m-1.
    #         So when computing y[i, j], we need x[0..i-1, j].
    #         These have ALREADY BEEN OVERWRITTEN by y[0..i-1, j]!

    #       This means we CANNOT overwrite B in place!
    #       Wait. The problem DOES NOT say B is the only storage.
    #       We can allocate a stack buffer if needed?
    #       "Do not call any other function." -> no malloc, but stack is fine.
    #       But m is large. We cannot rely on stack for m elements.
    #       Wait, we only need 1 column of Y (or X) to be buffered?
    #       n is runtime. We can only buffer 1 column if needed.

    #       Let's read the prompt carefully. "B is onput and output: it is overwritten with the result."
    #       There MUST be a way to do this in place.
    #       Let's check BLAS dtrmm(LEFT, 'L', 'T', ...)
    #       Standard dtrmm pseucode for Left, Lower, Transpose (which is A^T, where A is Lower):
    #       for i = 0 to m-1:
    #         temp = x_i * alpha
    #         for k = 0 to i-1:
    #           temp += A[k, i] * x_k * alpha
    #         x_i = temp
    #       BUT THIS REQUIRES reading x_k AFTER x_i is updated. NO, updating x_i is okay because we do it AFTER summation.
    #       BUT y_{i+1} needs x_i.
    #       If we update x_i in place, we LOST x_i for y_{i+1}.
    #       Is BLAS dtrmm actually out-of-place? No, B is overwritten.
    #       Ah!
    #       y_i = alpha * sum_{k=0}^i A_{k,i} x_k
    #       y_{i+1} = alpha * sum_{k=0}^{i+1} A_{k,i+1} x_k
    #       The coefficient A_{k, i+1} is DIFFERENT from A_{k, i}.
    #       But x_k is the SAME.
    #       If we overwrite B_k with y_k, then when computing y_{i+1} (i >= k), we use A_{k, i+1} y_k instead of x_k.
    #       This is WRONG.

    #       Let's re-read the LAPACK reference for dtrmm 'L', 'T':
    #       (Note: 'T' means A^T. A is Lower. So A^T is Upper.
    #       z = alpha * A^T x.
    #       z_0 = alpha * x_0
    #       z_i = alpha * x_i + alpha * sum_{k=0}^{i-1} A_{k,i} x_k)
    #       Wait. A is Lower. A_{k,i} for k < i is non-zero (for strictly lower triangle).
    #       Wait, in LAPACK 'L' 'T': A is lower, A^T is upper.
    #       Wait, the formula z = A^T x means z_i = sum_j (A^T)_{i,j} x_j = sum_j A_{j,i} x_j.
    #       Since A is Lower, A_{j,i} = 0 for j < i.
    #       So sum_j A_{j,i} x_j is sum_{j >= i} A_{j,i} x_j.
    #       Ah!!!
    #       y_i = sum_{j >= i} A_{j,i} x_j.
    #       y_i = A_{i,i} x_i + sum_{j > i} A_{j,i} x_j
    #       y_i = x_i + sum_{j > i} A_{j,i} x_j.
    #       THIS IS IT! We can do it from the back!
    #       for i from m-1 down to 0:
    #         y_i = alpha * x_i + sum_{j > i} alpha * A_{j,i} x_j
    #       Wait, do we need x_j for j > i?
    #       If we do i from m-1 down to 0:
    #       First compute y_{m-1} = alpha * x_{m-1}.
    #       Store it? No, y_{m-1} doesn't use x_j for j > m-1.
    #       Next i = m-2.
    #       y_{m-2} = alpha * x_{m-2} + alpha * A_{m-1,m-2} * x_{m-1}.
    #       It uses x_{m-1}. But we ALREADY WROTE y_{m-1} to B[m-1, j].
    #       So we lost x_{m-1}.

    #       Let's try the other direction.
    #       y_i = x_i + sum_{j > i} A_{j,i} x_j.
    #       We want to write y_i. But y_i uses x_j for j > i.
    #       If we write y_i, it doesn't affect x_j for j > i because i < j.
    #       So we can write y_i IN PLACE!
    #       Wait. Let's check.
    #       y_0 = x_0 + A_{1,0} x_1 + A_{2,0} x_2 + ...
    #       y_1 = x_1 + A_{2,1} x_2 + ...
    #       y_2 = x_2 + ...
    #       To compute y_0, we need x_1, x_2, ...
    #       If we compute y_0 FIRST and write it to B[0], we DESTROY x_0.
    #       BUT does y_1, y_2 ... need x_0?
    #       y_i = x_i + sum_{j > i} ... - NO, it does NOT need x_0 for i > 0.
    #       So if we compute for i from 0 to m-1:
    #       y_0 uses x_0, x_1..x_{m-1}.
    #       Once we compute y_0, we write it to B[0].
    #       Then y_1 uses x_1, x_2..x_{m-1}. It DOES NOT USE x_0.
    #       So we can safely overwrite B[0] with y_0, and then compute y_1!
    #       Wow, that is in-place clever.

    #       Let's verify the index math.
    #       Requirement:
    #       y_i, j = alpha * sum_{k=0}^{m-1} (A^T)_{i,k} x_{k,j}
    #       = alpha * sum_{k=0}^{m-1} A_{k,i} x_{k,j}
    #       Since A is unit lower triangular:
    #       A_{k,i} = 0 for k < i.
    #       A_{k,i} = 1 for k = i.
    #       A_{k,i} is stored for k > i.
    #       So sum_{k=0}^{m-1} A_{k,i} x_{k,j} = 1 * x_{i,j} + sum_{k=i+1}^{m-1} A_{k,i} x_{k,j}.
    #       This perfectly matches my derivation.

    #       Algorithm:
    #       for i from 0 to m-1:
    #         # we want to compute result for row i.
    #         # we need x[i] and x[i+1..m-1].
    #         # B[i] currently holds x[i].
    #         # B[i+1] holds x[i+1], etc.
    #         # We can compute row i and write it to B[i].
    #         # Once written, x[i] is GONE.
    #         # But since future rows n > i need x[n] and x[k] for k > n (looking down), they DON'T NEED x[i].
    #         # So we are safe!

    #       Wait, a quick sanity check on the index of A:
    #       A is m x m, row-major.
    #       A[k, i] is at offset k * m + i.
    #       We need this for i = 0..m-1, k = i+1..m-1.
    #       So for a fixed i, we need the column index i of A, offsets from (i+1)*m + i up to (m-1)*m + i.
    #       This is a stride of m.
    #       Accessing column i of A means reading with a stride.
    #       We can do this efficiently.

    #       Optimization strategy:
    #       Let's vectorize the inner loop over j (the columns of B, since m and n are runtime).
    #       For each i from 0 to m-1:
    #         Initialize an accumulator (or many) based on B[i, j].
    #         Actually, we can load B[i, j] directly, scale by alpha, and add terms.
    #         To compute B[i, j] final result, we need:
    #           res = alpha * B[i, j] + sum_{k=i+1}^{m-1} alpha * A[k, i] * B[k, j].
    #         This is a dot-product-like operation across rows for a fixed column j.
    #         Instead, let's loop over j (columns) inside.
    #         We can process 4 columns at a time (AVX 256-bit, 4 doubles).
    #         For a fixed i:
    #           Load B[i, j..j+3] -> ymm.
    #           Multiply by alpha -> accumulate.
    #           For k from i+1 to m-1:
    #             Load A[k, i] -> single broadcast to ymm.
    #             Load B[k, j..j+3] -> ymm.
    #             accumulate += alpha * A[k, i] * B[k, j..j+3]
    #           Store accumulate back to B[i, j..j+3].
    #       This works perfectly and is in-place safe.

    #       Let's refine the loop:
    #       We want to process all n columns of B.
    #       So outer loop over i (0..m-1), inner loop over j (0..n-1) by 4.
    #       Wait, the structure:
    #       for i from 0 to m-1:
    #         for j from 0 to n-1 (step 4 or 1):
    #           B[i, j] = alpha * (B[i, j] + sum_{k=i+1}^{m-1} A[k,i] * B[k,j])
    #       
    #       Let's swap loops to make it cache friendly.
    #       for i from 0 to m-1:
    #         # Need column i of A.
    #         # We can loop over j inside.
    #         # Wait, B[k, j] needs to be read for every j.
    #         # If we loop j inside, we iterate rows k of B.
    #         # B is row-major. B[k, j] for fixed j and varying k is STRIDED P.
    #         # But varying j is CONTIGUOUS in memory.
    #         # So looping j inside is excellent for vectorization!
    #       
    #       But wait: for a fixed j, we are reading B[i, j], B[i+1, j]...
    #       This is B[i*n + j]. These have stride n.
    #       If we loop j from 0 to n-1, we read contiguous memory!
    #       Yes.
    #       So:
    #       for i from 0 to m-1:
    #         for j from 0 to n-1:
    #           acc = B[i*n + j]
    #           for k from i+1 to m-1:
    #             acc += A[k*m + i] * B[k*n + j]
    #           B[i*n + j] = alpha * acc
    #       
    #       This has terrible cache behavior because the inner loop k stacks up with stride n.
    #       But wait, if we loop i=0, we read B[1..m-1, j].
    #       If n is large, this is streaming.
    #       BLAS dtrmm is highly optimized. We can do better.
    #       Let's just make it correct and reasonably vectorized.
    #       Given the constraints, we just need a working x86-64 implementation.
    #       Correctness is paramount. Vectorization is good but not strictly forced to be perfect.

    #       Wait! "You may use SSE2, AVX and AVX2 instructions."
    #       I will use AVX2.
    #       Let's iterate over j in chunks of 4 (for AVX2, 32 bytes).
    #       Then within the j loop, process the B columns.

    #       Let's structure the code:
    #       rdi = m
    #       rsi = n
    #       xmm0 = alpha
    #       rcx = A
    #       rdx = B

    #       We need to handle the tail of n (if n % 4 != 0) with scalar operations.

    #       Registers:
    #       rax = i
    #       rbx = j
    #       r8 = k (inner loop over A rows)
    #       r9 = temp / pointers
    #       r10 = stride A (m)
    #       r11 = stride B (n)

    #       Let's map:
    #       r8 = m
    #       r9 = n
    #       r10 = A
    #       r11 = B

    #       We will save/restore non-volatile registers as needed.
    #       System V: rbx, rbp, r12-r15 and ymm8-ymm15 (wait, ymm are all volatile except for x87? No, xmm/ymm are volatile on SysV).
    #       Actually SysV ABI: rbx, rbp, r12-r15 must be preserved.

    #       Let's use r12 for A pointer, r13 for B pointer, r14 for m, r15 for n.
    #       This keeps things clean.

    #       inner k loop requires A[k*m + i].
    #       Address calculation:
    #       A_base + k*m*8 + i*8
    #       = A_base + (k*m + i)*8

    #       Let's precompute the scalar for A[k, i].
    #       For a fixed i, we iterate k from i+1 to m-1.
    #       A[k*m + i] is one scalar.
    #       We can broadcast this scalar to a ymm register.
    #       Then load B[k*n + j..j+3] into another ymm.
    #       Multiply and accumulate.

    #       AVX2 Assembly Plan:

        # Save non-volatile registers
        push %rbx
        push %rbp
        push %r12
        push %r13
        push %r14
        push %r15

        mov %rdi, %r14      # r14 = m
        mov %rsi, %r15      # r15 = n
        mov %rcx, %r12      # r12 = A
        mov %rdx, %r13      # r13 = B
        vbroadcastsd %xmm0, %ymm14   # ymm14 = alpha (vector of 4)

        # Loop over i from 0 to m-1
        xor %r8, %r8        # r8 = i
    loop_i:
        cmp %r14, %r8
        jge end_loop_i

        # Inside loop_i, we iterate over j from 0 to n-1
        xor %r9, %r9        # r9 = j
    loop_j_vec:
        # Handle 4 elements at a time
        lea (%r9), %rax
        add $4, %rax
        cmp %r15, %rax
        jg loop_j_scalar    # tail

        # Compute address of B[i, j]
        # B + (i*n + j) * 8
        mov %r8, %rdi       # i
        imul %r15, %rdi     # i * n
        add %r9, %rdi       # i * n + j
        lea (%r13, %rdi, 8), %rbx # rbx = &B[i, j]

        # Load B[i, j..j+3]
        vmovupd (%rbx), %ymm0   # ymm0 = acc

        # Loop over k from i+1 to m-1
        lea 1(%r8), %r10    # r10 = k = i + 1
        cmp %r14, %r10
        jge store_vec_result # no k loop needed (end of matrix)

        # &A[k*m + i] -> base + (k*m + i)*8
        # We need to iterate k.
        # Let's track the address.
        # For k = i+1:
        # addr = A + ((i+1)*m + i)*8
        mov %r10, %rbp      # k
        imul %r14, %rbp     # k * m
        add %r8, %rbp       # k * m + i
        lea (%r12, %rbp, 8), %rbp # rbp = &A[k, i]

        # We also need &B[k, j]
        # addr = B + (k*n + j)*8
        mov %r10, %rdi
        imul %r15, %rdi     # k * n
        add %r9, %rdi       # k * n + j
        lea (%r13, %rdi, 8), %rdi # rdi = &B[k, j]

    loop_k_vec:
        cmp %r14, %r10
        jge end_loop_k_vec

        # Load A[k, i] scalar and broadcast
        vbroadcastsd (%rbp), %ymm1  # ymm1 = A[k, i]
        vmovupd (%rdi), %ymm2       # ymm2 = B[k, j..j+3]
        vfmadd231pd %ymm2, %ymm1, %ymm0 # ymm0 += ymm1 * ymm2

        # Next k
        inc %r10
        add %r14, %rbp      # rbp += m (next row of A, same col)
        add %r15, %rdi      # rdi += n (next row of B, same cols)
        jmp loop_k_vec

    end_loop_k_vec:
        # Multiply by alpha and store
        vmulpd %ymm14, %ymm0, %ymm0
        vmovupd %ymm0, (%rbx)

    store_vec_result_next:
        add $4, %r9
        jmp loop_j_vec

    store_vec_result:
        vmulpd %ymm14, %ymm0, %ymm0
        vmovupd %ymm0, (%rbx)
        jmp store_vec_result_next

    loop_j_scalar:
        cmp %r15, %r9
        jge next_i

        # Compute address of B[i, j]
        mov %r8, %rdi
        imul %r15, %rdi
        add %r9, %rdi
        lea (%r13, %rdi, 8), %rbx

        # Load B[i, j]
        vmovsd (%rbx), %xmm0

        # Loop k from i+1 to m-1
        lea 1(%r8), %r10
        cmp %r14, %r10
        jge store_scalar_result

        mov %r10, %rbp
        imul %r14, %rbp
        add %r8, %rbp
        lea (%r12, %rbp, 8), %rbp

        mov %r10, %rdi
        imul %r15, %rdi
        add %r9, %rdi
        lea (%r13, %rdi, 8), %rdi

    loop_k_scalar:
        cmp %r14, %r10
        jge end_loop_k_scalar

        vmovsd (%rbp), %xmm1
        vmovsd (%rdi), %xmm2
        vfmadd231sd %xmm2, %xmm1, %xmm0

        inc %r10
        add %r14, %rbp
        add %r15, %rdi
        jmp loop_k_scalar

    end_loop_k_scalar:
    store_scalar_result:
        vmulsd %xmm14, %xmm0, %xmm0
        vmovsd %xmm0, (%rbx)

        inc %r9
        jmp loop_j_scalar

    next_i:
        inc %r8
        jmp loop_i

    end_loop_i:
        # Restore registers
        pop %r15
        pop %r14
        pop %r13
        pop %r12
        pop %rbp
        pop %rbx
        ret
