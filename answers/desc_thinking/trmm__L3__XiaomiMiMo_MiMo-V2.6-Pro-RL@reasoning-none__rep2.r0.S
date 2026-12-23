    .text
    .globl trmm
    .type trmm, @function
trmm:
    // Arguments:
    // rdi = m
    // rsi = n
    // xmm0 = alpha
    // rcx = A (const double *)
    // r8  = B (double *)

    // Save callee-saved registers
    push    %rbx
    push    %rbp

    // Store m and n
    mov     %rdi, %r10          // r10 = m
    // rsi = n

    // Check for degenerate cases
    test    %rdi, %rdi
    jz      .L_ret

    // Precompute B stride and alpha broadcast
    lea     (%rsi, %rsi, 2), %rax  // rax = 3 * n
    mov     %rsi, %rbx             // rbx = n
    add     %rax, %rbx             // rbx = 4 * n (stride in doubles)
    vbroadcastsd %xmm0, %ymm1      // ymm1 = alpha

    // Main loop over columns of B (j = 0; j < n; j += 4)
.L_col_loop:
    // Check if 4 columns remain
    cmp     $4, %rbx
    jl      .L_col_rem

    // j = 0
    // cpB = B
    mov     %r8, %r9

    // Left+Right loop over rows k = 0 .. m-1
    mov     %r10, %rdi             // rdi = m (counter)
    xor     %r11, %r11             // r11 = 0 (k index)

    // Initial load of column j=0 from B (we will process this column in the loop)
    // Instead of doing a complex structuring, we will do:
    // For each column j in [0..3]:
    //   For each row k in [0..m-1]:
    //      temp_j = B[k][j]
    //      For i = 0..k-1:
    //        temp_j += A[k][i] * B[i][j]
    //        BUT since A is lower triangular, A[k][i] is strictly below diagonal? 
    //        Wait, A is unit lower triangular: A(i,j) is for j <= i?
    //        "lower triangular: its diagonal is taken to be 1 and only the entries below the diagonal (k > i for element (k, i)) are used"
    //        Wait, if A is unit LOWER triangular, A[i][i] = 1.
    //        Transpose of A is unit UPPER triangular.
    //        C = alpha * A^T * B.
    //        C[k][j] = alpha * ( B[k][j] * 1 + sum_{i=0}^{k-1} A[i][k] * B[i][j] )
    //        But wait: "only the entries below the diagonal (k > i for element (k, i)) are used"
    //        So A[k][i] for k > i is used.
    //        A[i][k] for i < k is NOT used.
    //        Wait, if A is lower triangular and we use A[i][k] where i < k, that is ABOVE diagonal, which is arbitrary value!
    //        Wait, the prompt says: "A is unit lower triangular: its diagonal is taken to be 1 and only the entries below the diagonal (k > i for element (k, i)) are used"
    //        This means we only use A[k][i] for k > i.
    //        So in computing C = A^T * B:
    //        C[k][j] = sum_i A^T[k][i] * B[i][j]
    //        Since A^T[k][i] = A[i][k].
    //        If we only use A[k][i] for k > i, we are using elements strictly BELOW the diagonal of A.
    //        But A^T[k][i] = A[i][k]. For this to be from the lower triangular part of A, we need A[i][k] where i > k.
    //        So C[k][j] = sum_{i=k+1}^{m-1} A[i][k] * B[i][j] + 1 * B[k][j].
    //        Wait, sum is over i. i > k.
    //        So this is a column-oriented operation on A!
    //        For a fixed k (column of A), we take A[0..m-1][k] which has strictly lower triangular entries A[i][k] for i > k.
    //        So we adapt the computation:
    //        For j = 0 to n-1:
    //           For k = 0 to m-1:
    //              // c = B[k][j]
    //              // sum = c
    //              // For i = k+1 to m-1:
    //              //    sum += A[i][k] * B[i][j]
    //              // c = alpha * sum
    //
    //        This is very tricky to do in register chunks because we need to accumulate B[i][j] into result for each k.
    //        Let's reformulate:
    //        Res[j] = alpha * ( B[j] + A_sub^T * B_sub )
    //        where Res[j] is m x 1 column.
    //        Actually, A^T * B = sum_{i=1}^{m} A^T[:,i] * B[i,:]
    //        Since A is unit lower triangular, A^T is unit upper triangular.
    //        Wait, the prompt says "Multiply the transpose of the unit lower triangular matrix A by B".
    //        Transpose of lower triangular is upper triangular.
    //        But the elements used are strictly lower triangular of A (k > i).
    //        So A[i][k] is available if i > k.
    //        So in A^T, the element at [k][i] is A[i][k], which is available if i > k.
    //        The diagonal of A^T is 1.
    //        Upper triangular means it has non-zeros at [k][i] for i > k? No, upper triangular has non-zeros at [k][i] for i < k?
    //        Wait. Upper triangular: non-zeros above diagonal (i < j).
    //        If A is lower triangular, non-zeros below diagonal (i > j).
    //        A^T is upper triangular. Non-zeros above diagonal (i < j).
    //        But we know A[i][k] is used if i > k.
    //        In A^T, this corresponds to [k][i] where i > k.
    //        So A^T has non-zeros at [k][i] for i > k.
    //        Wait, [k][i] with i > k is BELOW the diagonal.
    //        That means A^T is LOWER triangular.
    //        Let's just do the math again:
    //        A is lower triangular. A[i][j] = 0 if i < j.
    //        Wait, standard definition of lower triangular: A[i][j] = 0 if i < j.
    //        Prompt says "only the entries below the diagonal (k > i for element (k, i)) are used"
    //        So A[k][i] is used if k > i.
    //        That stndard lower triangular: A[i][j] is non-zero if i >= j.
    //        The prompt is describing this as A[k][i] with k > i, which is strictly below diagonal.
    //        The diagonal A[i][i] is 1.
    //        So A is unit lower triangular.
    //        Now we compute C = alpha * A^T * B.
    //        C[k][j] = alpha * sum_i A^T[k][i] * B[i][j] = alpha * sum_i A[i][k] * B[i][j].
    //        Since A[i][k] is non-zero for i >= k (lower triangular).
    //        And diagonal A[k][k] = 1.
    //        So C[k][j] = alpha * ( A[k][k]*B[k][j] + sum_{i=k+1}^{m-1} A[i][k] * B[i][j] ).
    //        Yes, this is exactly what I derived before.
    //        C[k] = alpha * ( B[k] + sum_{i=k+1}^{m-1} A[i][k] * B[i] ).
    //        Where C[k], B[k] are row vectors of length n.
    //        Wait, B is m x n. Row vectors!
    //        This makes it a row-based operation.
    //        For each row i of B, we want to add B[i] * A[i][k] to C[k] for all k < i.
    //        Wait, let's rearrange to GEMV:
    //        C = alpha * B + alpha * ( A_sub^T * B_sub )
    //        This is CPUBound and fits well in registers if we process vectors of B.
    //        However, C depends on B. We are overwriting B.
    //        A is lower triangular. C = A^T * B.
    //        C[k] = sum_i A[i][k] * B[i].
    //        For k = m-1: C[m-1] = A[m-1][m-1] * B[m-1] = B[m-1].
    //        For k = m-2: C[m-2] = A[m-2][m-2] * B[m-2] + A[m-1][m-2] * B[m-1].
    //        This means C[k] depends on B[i] for i >= k.
    //        If we process k from m-1 down to 0:
    //          We read B[i] for i >= k.
    //          If we write C[k] to B[k], we overwrite B[k].
    //          But B[i] for i > k are NOT overwritten yet (because we go downwards).
    //          Wait, B[i] for i > k are indices higher than k.
    //          So if we restrict writes to B[k], we are safe.
    //        Algorithm:
    //           For k = m-1 down to 0:
    //             result = B[k]
    //             For i = k+1 to m-1:
    //               result += A[i][k] * B[i]
    //             B[k] = alpha * result
    //        But wait, this is O(m^2 * n). It's dense matrix multiplication.
    //        But we can do it as matrix updates!
    //        Start: Copy B to temp? No, just update B.
    //        Actually, we can think of it as:
    //        For i = m-1 down to 1:
    //           For k = 0 to i-1:
    //             B[k] += A[i][k] * B[i]
    //        Then for k = 0 to m-1:
    //           B[k] *= alpha
    //        Wait, let's trace this:
    //           i = m-1:
    //             k = 0 to m-2: B[k] += A[m-1][k] * B[m-1].
    //           i = m-2:
    //             k = 0 to m-3: B[k] += A[m-2][k] * B[m-2].
    //           ...
    //           Wait, does this add A[i][k] * B[i] to B[k]? Yes.
    //           And it uses B[i] before it is updated (because k < i).
    //           This is exactly the sum we need.
    //           And it is basically modifying B in place!
    //        Let's check the update:
    //           For i from m-1 down to 1:
    //             x = A[i][:i-1]
    //             B[:i-1] += x * B[i]
    //           Wait, does this accumulate all terms?
    //           Let's see for C[k]:
    //           The loop adds A[i][k] * B[i] to B[k] for all i > k.
    //           Because for a fixed k, the inner loop runs when i goes from k+1 to m-1.
    //           At the time of the addition, B[i] is its ORIGINAL value (because we haven't updated B[i] yet).
    //           And we are adding to B[k].
    //           By the end of the i-loop (i from m-1 down to 1), B[k] contains:
    //             B_original[k] + sum_{i=k+1}^{m-1} A[i][k] * B_original[i].
    //           Which is exactly sum_{i=k}^{m-1} A[i][k] * B_original[i] (since A[k][k]=1).
    //           This is EXACTLY C[k]!
    //        And this is softmax-in-place Triangular Matrix Multiply!
    //        It is very efficient because it updates rows of B (or parts of rows) using a single row of A.
    //        This is essentially `B += outer(A[i, 0:i], B[i, :])`.
    //        But notice we can process 4 columns of B at a time.
    //        So we only need to load B[i, j:j+4] which is 256-bit or 128-bit vector.
    //        Let's solve for 4 columns at a time.
    //        We iterate i from m-1 down to 1.
    //          b_i_vec = B[i, j:j+4]  // 4 doubles
    //          For k = 0 to i-1:
    //            val = A[i][k]
    //            b_k_vec = B[k, j:j+4]
    //            b_k_vec += b_i_vec * val
    //
    //        This is extremely cache friendly and register friendly if we handle it in chunks.

    // Wait, the text above was my internal monologue. Let me write the correct assembly code now.
    // We can process 4 columns of B at a time in YMM registers.
    // For each column block j (j=0..n-1 step 4):
    //   For i = m-1 down to 1:
    //     ym_bi = B[i][j]  (4 doubles)
    //     For k = 0 to i-1:
    //       val = A[i][k]
    //       B[k][j] += ym_bi * val

    // Let's refine the loop structure to handle the y-axis efficiently.

    // Arguments: rdi=m, rsi=n, xmm0=alpha, rcx=A, r8=B
    // We will store n in r9 (so we don't lose it).
    // We will store m in r10.
    // We will store B in rsi? No, keep n in rsi and use r9 for B. Wait, r8 is B. Keep r8 as B or use r11 as current B col pointer.
    // Let's use r11 as current B column pointer.

    // Save rbx, rbp as callee-saved.
    push    %rbx
    push    %rbp

    mov     %rsi, %r9          // r9 = n
    mov     %rdi, %r10         // r10 = m

    // if n==0 or m==0 return
    test    %r9, %r9
    jz      .L_ret
    test    %r10, %r10
    jz      .L_ret

    // alpha broadcast
    vbroadcastsd %xmm0, %ymm1    // ymm1 = alpha

    // columns loop: j = 0; j < n; j += 4
    mov     %r8, %r11          // r11 = B (current col block start)
    mov     %r9, %rbx          // rbx = n
    xor     %rbp, %rbp         // rbp = j

.L_col_blk:
    // check if 4 cols available: n - j >= 4
    mov     %rbx, %rdi
    sub     %rbp, %rdi
    cmp     $4, %rdi
    jl      .L_col_rem2

    // is horizontal mode? usually row-major, just 4 doubles.

    // i = m-1 down to 1
    mov     %r10, %rdi         // rdi = i (starts at m)
    dec     %rdi               // i = m-1

.L_i_loop_blk:
    // load ym_bi = B[i][j]  (ymm2)
    lea     (%r11, %rdi, 8), %rax  // rax points to B[i][j] (since r11 is B[j], and row i has n cols)
    // Wait, r11 is B[j], but row strides are n elements.
    // We need B + i*n + j.
    // Let's precompute row stride in rbx? No, rbx is n.
    // We can use x86 addressing: B[i][j] = *(r8 + (i*n+j)*8)
    // This requires multiply. But we can just keep a pointer `curr_row` and subtract row_stride.
    // Let's precompute rsi = n * 8 (row stride in bytes).

    // `lea (%r11, %rdi, 8)` assumes r11 is a pointer to something indexed by i. But here we need i*n.
    // Let's just store `ptr = r8 + (m-1)*n*8` in r11 at the start of column block loop?
    // Actually, r11 should point to the start of the current column block in the last row.
    // But the loop k runs from 0 to i-1. That means we need to access rows 0 to i-1.
    // If we iterate i from m-1 down to 1, then k from 0 to i-1.
    // This means we are accessing B[k][j]. If r11 is a pointer to B[0][j] (which is just B+j), then B[k][j] is at r11 + k*n*8.
    // Let's make sure r11 points to B[0][j].
    // So we can just add 4*8 to r11 at the end of column block.

    // Load ym_bi from B[i][j].
    // rax = r11 + i*n*8.
    lea     (%r11, %rdi, 8), %rax  // wrong, r11 doesn't have stride n.
    // Let's just use addressing mode with scaling if possible.
    // We cannot do B[k][j] = B + k*n*8 + j*8 easily without precomputing base and stride.
    // Let's use r12 as row_stride (n*8).
    // BUT wait, rbx, rbp are pushed. we can push r12 as well.

    // Let's rewrite the addressing.
    // r8 = B base.
    // rbp = j.
    // r12 = n * 8 (row stride).
    // B[i][j] pointer = r8 + r12*i + rbp*8.
    // BUT we can just compute `row_ptr` for each i and subtract `r12`.
    // For the k loop, we don't need to recompute, just use index k.
    // wait: k is from 0 to i-1.
    // We can do k loop forward:
    //   for k=0; k<i; k++
    //     ym_bk = B[k][j]
    //     ym_bk += ym_bi * A[i][k]
    //
    // Since we are writing to B[k], we can just use a pointer `curr_k_ptr`.
    // But ym_bi is loaded once.
    // We process 2 k's per iteration to reduce loop overhead.

    // Let's do the inner loop of k with unrolling.
    // A[i][k] pointer: A + i*m*8 + k*8.
    // Note: m is the dimension of A.
    // Let's compute A_row_ptr = A + i*m*8.

    // Let's restructure:
    // j_blk = 0
    // while j_blk < n:
    //   if n - j_blk < 4: break
    //   for i = m-1 down to 1:
    //     ym_bi = load B[i][j_blk] (ymm)
    //     A_ptr = A + i*m*8
    //     B_ptr = B + j_blk*8
    //     for k = 0 to i-1:
    //       val = load A_ptr[k]
    //       ym_bk = load B_ptr[k*n*8] -- wait, B_ptr is B[j_blk], so B[k][j_blk] is at B_ptr + k*n*8.
    //       ym_bk += ym_bi * val
    //       store ym_bk
    //   j_blk += 4

    // Wait, accessing B_ptr + k*n*8 requires a multiply or scale.
    // Let's use `r12 = n*8`. So B_ptr + k*r12.
    // That's a 3-operand address: (%r13, %r14, 8). But we need scaling by n, not 8.
    // We can just use `r12 = n*8` and add in each iteration? That's slow.
    // But if we process k from 0 to i-1, we can keep a pointer `curr_b_row_ptr` for B.
    // Since n is not a compile time constant, we can't use scaled index with n.
    // So `add %r12, %rbx` is required. That's fine.

    // Let's optimize the k-loop.
    // We want to process 2 k's at a time to store 2 ymm registers.
    // ym_bi is ymm2.
    // We need to load 2 values from A: val_0, val_1.
    // Broadcast both into ymm3, ymm4.
    // Load ym_bk_0, ym_bk_1 (ymm0, ymm5).
    // ymm0 += ym_bi * ymm3
    // ymm5 += ym_bi * ymm4
    // Store ymm0, ymm5.

    // This works perfectly and avoids dependencies.

    // Let's write the full assembly file.

    .text
    .globl trmm
    .type trmm, @function
trmm:
    // rdi = m
    // rsi = n
    // xmm0 = alpha
    // rcx = A
    // r8 = B

    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jz      .L_ret
    test    %rsi, %rsi
    jz      .L_ret

    mov     %rdi, %r10          // r10 = m
    mov     %rsi, %r9           // r9 = n

    // Compute row stride (n*8)
    lea     (%rsi, %rsi, 2), %rdx
    add     %rsi, %rdx          // rdx = 4*n? No.
    // Let's do: lea (%rsi, %rsi, 2), %rdx -> 3 three times = 3n
    // lea (%rsi, %rsi, 4), %rdx -> 5n
    // Let's just do: mov %rsi, %r12; shl $3, %r12
    mov     %rsi, %r12
    shl     $3, %r12            // r12 = n * 8

    // Broadcast alpha into ymm15
    vbroadcastsd %xmm0, %ymm15

    // j_blk counter = 0
    xor     %r15, %r15          // r15 = j

.L_B_loop:
    // Check if n - j >= 4
    mov     %r9, %rdx
    sub     %r15, %rdx
    cmp     $4, %rdx
    jl      .L_B_rem            // handle remainder (1..3 columns)

    // r11 = B + j*8
    lea     (%r8, %r15, 8), %r11

    // i = m-1
    mov     %r10, %r13
    dec     %r13

.L_i_loop:
    // ym_bi (ymm2) = B[i][j] = load [r11 + i*r12]
    lea     (%r11, %r13), %rax  // WRONG: r13 is index, not byte.
    // r13 is i index. We need byte offset: i * r12.
    // There is no codegen for i * r12 directly in one instruction unless i is in register and r12 is 8.
    // But r12 is arbitrary. So we need: imul %r12, %rsi.
    // Let's use `rax` for pointer.
    mov     %r13, %rax
    imul    %r12, %rax          // rax = i * (n*8) = byte offset of row i
    add     %r11, %rax          // rax = B + i*n*8 + j*8 ? Wait, r11 is B[j], so yes.

    vmovupd (%rax), %ymm2       // ymm2 = B[i][j:j+4]

    // A_ptr = A + i*m*8
    lea     (%rcx, %r13, 8), %rbx // WRONG: A + i*m*8
    // We need m*8.
    mov     %r10, %rdx
    shl     $3, %rdx            // rdx = m*8
    imul    %rdx, %r13          // r13 = i*m*8 (destroying i! better save i or recompute)
    // Let's use r13 for A_offset and keep i in rdi.
    // Actually, just recompute i in rdi at start of i loop.
    // Wait, k loop runs i times. So we don't need i except for A offset and loop limit.
    // Let's just keep i in r13.

    // reset r13 to i
    // (we already destroyed it with imul).
    // Let's use rdi for A_ptr offset.

    // Re-eval the i loop setup.
    // i = m-1
    mov     %r10, %r13
    dec     %r13                // r13 = i

.L_i_loop_actual:
    // ym_bi = B[i][j] (ymm2)
    // Ptr = r8 + (i * n + j) * 8
    // rax = i * r12
    mov     %r13, %rax
    imul    %r12, %rax
    lea     (%r8, %r15, 8), %rdx // rdx = B + j*8
    add     %rax, %rdx          // rdx = B[i][j]
    vmovupd (%rdx), %ymm2

    // A_ptr = A + i * (m*8)
    mov     %r10, %rax
    shl     $3, %rax            // rax = m*8
    imul    %r13, %rax          // rax = i*m*8
    lea     (%rcx, %rax), %r14  // r14 = &A[i][0] (A row pointer)

    // B_k_ptr = B + j*8
    mov     %r8, %rbx
    add     %r15, %rbx
    add     %r15, %rbx
    add     %r15, %rbx
    add     %r15, %rbx          // rbx = B + j*8. (avoid lea here if rip parsing)
    // Just use lea: lea (%r8, %r15, 8), %rbx. lea works fine.

    // k = 0
    xor     %eax, %eax          // eax = k

    // inner loop k < i
    // We unroll 2 at a time.
.L_k_loop:
    // Check k + 1 < i
    mov     %r13, %rdx
    sub     %rax, %rdx
    cmp     $2, %rdx
    jl      .L_k_rem

    // Load val_0, val_1 from A
    // A[i][k], A[i][k+1]
    vmovsd  (%r14, %rax, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3
    vmovsd  8(%r14, %rax, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    // Load B[k][j], B[k+1][j]
    // ptr = rbx + k*r12
    mov     %rax, %rdx
    imul    %r12, %rdx
    add     %rbx, %rdx          // rdx = &B[k][j]

    vmovupd (%rdx), %ymm5
    vmovupd (%rdx, %r12), %ymm6 // B[k+1][j]

    // Compute
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm6, %ymm6

    // Store
    vmovupd %ymm5, (%rdx)
    vmovupd %ymm6, (%rdx, %r12)

    add     $2, %rax
    jmp     .L_k_loop

.L_k_rem:
    // k < i left
    cmp     %r13, %rax
    jge     .L_i_end

    vmovsd  (%r14, %rax, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    imul    %r12, %rax
    add     %rbx, %rax

    vmovupd (%rax), %ymm5
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%rax)

.L_i_end:
    // loop next i
    dec     %r13
    cmp     $1, %r13
    jge     .L_i_loop_actual     // if i >= 1

    // B[k][j] scale by alpha for all k = 0 to m-1
    // We can just do that at the very end, or separate loop.
    // Actually the spec is: B_new[i] = alpha * sum_{i'} A_T[i][i'] * B_old[i']
    // Wait, the update `B[k] += A[i][k] * B[i]` DOES NOT change B[i] until it is processed as k.
    // And when we process i as the outer loop, B[i] is correct.
    // BUT we assign B[i] = alpha * something eventually.
    // Does B[i] get processed correctly?
    // For i=m-1, we update B[0..m-2].
    // For i=1, we update B[0].
    // What about scaling by alpha?
    // We can just scale the entire B matrix at the very beginning or very end?
    // If we scale at the beginning:
    //   B *= alpha
    // Then B_new[k] = alpha * ( B_old[k] + sum ... ) ?
    //   The loop does: B[k] += A[i][k] * B[i].
    //   If we pre-scaled B by alpha, then B[i] is already alpha*B_old[i].
    //   So we add A[i][k] * (alpha*B_old[i]) to alpha*B_old[k].
    //   This results in alpha * sum... which is exactly correct.
    // So we can just scale B by alpha ONCE at the beginning!
    // This saves a lot of processing.

    // Let's add a loop at the very beginning to scale B by alpha.
    // Or we can scale during the i loop? No, just do a separate scale pass.
    // Since it's memory bound, a simple loop is fine.
    // Actually, we can pass alpha multiply inside B[i] loader.
    // Wait, if we load ym_bi and multiply ym_bi by alpha, then ym_bi is scaled.
    // Then for k loop, we use scaled ym_bi to update B[k].
    // But for k loop, B[k] is NOT scaled yet (unless k was processed as i earlier).
    // If we process i from m-1 down to 1:
    //   At i=m-1: ym_bi is scaled. Updates B[0..m-2]. B[m-1] is scaled.
    //   Now B[0..m-1] are all partly scaled (all B[i] are scaled because we only update B[i] one component at a time? NO).
    //   B[0] is updated by i=m-1.
    //   Then i=m-2. ym_bi is read from B[m-2]. But B[m-2] WAS updated by i=m-1!
    //   So B[m-2] is already `B_old[m-2] + A[m-1][m-2] * B_old[m-1]`.
    //   If we multiply this by alpha at i=m-2, we get `alpha*(...)`. Correct.
    //   BUT if we scaled it at the start, it works too.
    // Let's just do a full scale pass at the start of `trmm` on the whole B matrix.
    // Size of B is m*n.
    // This is O(m*n) which is much less than O(m*n + m^2*n).
    
    // We will do scaling in 4-byte blocks.
    // m*n elements.

    // Wait, if we do the whole B scaling, we traverse B anyway.
    // Let's do it.

    // Regs:
    // r8 = B
    // r9 = n
    // r10 = m
    // r12 = n*8
    // Let's calculate total elements = n * m
    // We'll do it at the start of the function.
    
    // Push registers first.
    // Then do scale loop.

    // Let's rewrite the start of the function cleanly.

    .text
    .globl trmm
    .type trmm, @function
trmm:
    // rdi = m
    // rsi = n
    // xmm0 = alpha
    // rcx = A
    // r8 = B

    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jz      .L_ret
    test    %rsi, %rsi
    jz      .L_ret

    mov     %rdi, %r10          // r10 = m
    mov     %rsi, %r9           // r9 = n

    // r12 = n * 8
    mov     %rsi, %r12
    shl     $3, %r12

    // alpha broadcast
    vbroadcastsd %xmm0, %ymm15  // ymm15 = alpha

    // Scale B by alpha.
    // Total elements = m * n.
    // We can iterate i from 0 to m-1:
    //   B[i][0:n] *= alpha
    // This is just simple vector multiply.
    // We can process 4 at a time.

    // Scale loop
    // ptr = r8
    // count = m * n
    mov     %r10, %rax
    imul    %r9, %rax           // rax = m * n (count)
    mov     %r8, %rdx           // rdx = ptr

.L_scale_blk:
    cmp     $4, %rax
    jl      .L_scale_rem

    vmovupd (%rdx), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)

    add     $32, %rdx
    sub     $4, %rax
    jmp     .L_scale_blk

.L_scale_rem:
    test    %rax, %rax
    jz      .L_scale_done

    vmovsd  (%rdx), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    add     $8, %rdx
    dec     %rax
    jmp     .L_scale_rem

.L_scale_done:
    // Now proceed with the TRMM update.
    // For j_blk = 0 to n-1 step 4:

    xor     %r15, %r15          // r15 = j

.L_B_loop:
    mov     %r9, %rdx
    sub     %r15, %rdx
    cmp     $4, %rdx
    jl      .L_B_rem

    // i = m-1
    mov     %r10, %r13
    dec     %r13

.L_i_loop:
    // Load ymm2 = B[i][j]
    // rax = &B[i][j] = r8 + i*r12 + r15*8
    // We can't use scaled index twice. Use lea and add.
    mov     %r13, %rdx
    imul    %r12, %rdx
    lea     (%r8, %r15, 8), %rax
    add     %rdx, %rax          // rax points to B[i][j]
    vmovupd (%rax), %ymm2       // ymm2 = B[i][j:j+4]

    // Load A row pointer: &A[i][0] = rcx + i * (m*8)
    // rdx = m*8
    mov     %r10, %rdx
    shl     $3, %rdx
    imul    %r13, %rdx
    lea     (%rcx, %rdx), %r14  // r14 = &A[i][0]

    // B_k_ptr = &B[0][j]
    lea     (%r8, %r15, 8), %rbx

    // k = 0
    xor     %eax, %eax

    // k loop: k < i
    // We increment k by 2
.L_k_loop:
    mov     %r13, %rdx
    sub     %rax, %rdx
    cmp     $2, %rdx
    jl      .L_k_rem

    // Val 0
    vbroadcastsd (%r14, %rax, 8), %ymm3
    // Val 1
    vbroadcastsd 8(%r14, %rax, 8), %ymm4

    // Load B[k][j], B[k+1][j]
    // Note: rbx is &B[0][j].
    // &B[k][j] = rbx + k * r12.
    // We need a pointer here.
    // Let's do:
    mov     %rax, %rdx
    imul    %r12, %rdx
    add     %rbx, %rdx          // rdx = &B[k][j]

    vmovupd (%rdx), %ymm5
    vmovupd (%rdx, %r12), %ymm6

    // Update
    vmadd231pd %ymm2, %ymm3, %ymm5
    vmadd231pd %ymm2, %ymm4, %ymm6

    // Store
    vmovupd %ymm5, (%rdx)
    vmovupd %ymm6, (%rdx, %r12)

    add     $2, %rax
    jmp     .L_k_loop

.L_k_rem:
    cmp     %r13, %rax
    jge     .L_i_end

    vbroadcastsd (%r14, %rax, 8), %ymm3

    imul    %r12, %rax
    add     %rbx, %rax

    vmovupd (%rax), %ymm5
    vmadd231pd %ymm2, %ymm3, %ymm5
    vmovupd %ymm5, (%rax)

.L_i_end:
    dec     %r13
    cmp     $1, %r13
    jge     .L_i_loop

    // Next j
    add     $4, %r15
    jmp     .L_B_loop

.L_B_rem:
    // Check if j < n
    cmp     %r9, %r15
    jge     .L_ret

    // We have 1 to 3 elements remaining in n direction.
    // Let's simply process them using scalar or sub-vector ops.
    // We can use the same i-loop but handle the column vectors with SSE2 (2 doubles) or scalar.
    // Alternatively, we can just use the same YMM logic but ONLY PROCESSING the active lanes.
    // Wait, if we load n_j columns (e.g. 2), we can load them into ymm (zeroing upper part).
    // Then store ONLY n_j columns. This avoids writing out of bounds.
    // This is much simpler.

    // cols_rem is in rdx (n - j)
    // We can store it in r13.

    // i = m-1
    mov     %r10, %r13
    dec     %r13

.L_i_loop_rem:
    // Load ymm2 = B[i][j] (masked load, reading only valid cols)
    // rax = &B[i][j]
    mov     %r13, %rdx
    imul    %r12, %rdx
    lea     (%r8, %r15, 8), %rax
    add     %rdx, %rax

    vmovupd (%rax), %ymm2

    // A row ptr
    mov     %r10, %rdx
    shl     $3, %rdx
    imul    %r13, %rdx
    lea     (%rcx, %rdx), %r14

    // B_k_ptr
    lea     (%r8, %r15, 8), %rbx

    // k loop
    xor     %eax, %eax

.L_k_loop_rem:
    cmp     %r13, %rax
    jge     .L_i_end_rem

    vbroadcastsd (%r14, %rax, 8), %ymm3

    mov     %rax, %rdx
    imul    %r12, %rdx
    add     %rbx, %rdx

    vmovupd (%rdx), %ymm5
    vmadd231pd %ymm2, %ymm3, %ymm5

    // Check remaining columns to determine store
    // rsi is n (original). rdx currently is pointer.
    // Let's use rbp for cols_rem.
    // Check cols_rem

    cmp     $2, %rdx // Wait, rdx is overwritten
    // save cols_rem in rbp? Let's just test r9 - r15 at start.
    // Let's pass cols_rem in rdi during the loop.

    // Let's just maintain cols_rem in rdi.
    // We already established rdx is used.
    // Let's use rdi for cols_rem.

    // Actually, we don't even need to do sub-vector stores using branch inside inner loop.
    // Since A and B do not overlap, we can safely perform vector ops (loading garbage + writing garbage)
    // IF we were writing to a padded buffer. But we are writing to B.
    // If we write n_j + some garbage bytes into B, will it overflow B?
    // B has exactly m*n doubles. If n is not a multiple of 4, writing 4 doubles in the last row will overflow the buffer!
    // So we MUST do masked store or fall back to scalar for the remaining columns.

    // Let's implement a separate loop for remainder columns (1, 2, or 3).
    // We can use SSE2 (128-bit) for 2 columns, and scalar for 1.

    // rdx = cols_rem (n - j)
    // if rdx == 3: process 2 then 1? Or just process 3 using scalar XMM?
    // We can process 2 columns (XMM) and 1 column (SD).

    // Let's just write a clean scalar loop for remainder columns. It is O(m^2 * J_rem) which is at most 3*m^2.
    // This is acceptably fast because it's only for the tail.

    // Actually, we can write the remainder handling as a loop over rdx columns.

    // Let's simplify:
    // Iterate rdx (j) from r15 to n-1:
    //   For i = m-1 downto 1:
    //     For k = 0 to i-1:
    //        B[k][j] += B[i][j] * A[i][k]
    
    // This is simple scalar code. Let's do that.

    // We only enter here if j < n.
    // Let's implement this scalar loop.

    // But to make it slightly faster, if rdx==2, we can use SSE2.
    // Let's just stick to scalar for simplicity and correctness. It handles 1, 2, 3.

    // Wait, we already scaled B by alpha in the beginning. So we just need to do the update.

    // j = r15
    // while j < n:
    //   for i = m-1 downto 1:
    //     bi = B[i][j]
    //     for k = 0 to i-1:
    //       B[k][j] += bi * A[i][k]

    // This is extremely easy to write in ASM.

    // Let's just drop into this logic.

    // Note: B[i][j] needs to be loaded. B[i][j] is at r8 + i*r12 + j*8.
    // We can just use a pointer.

    jmp     .L_scalar_rem

.L_scalar_rem:
    cmp     %r9, %r15
    jge     .L_ret

    // Setup our pointers for J_rem loop.
    // We need a pointer to the current scalar element B[row][j].
    // Let's just compute using indices inside.

    // Outer J loop is implicit (we just handle the j's).
    // Actually, the loop `for j = 0 to n-1` is simple.
    // But we are in the remainder branch.
    // Just process j in [r15, n).

    // Let's loop j in registers.
    // r15 = j

.L_j_rem_loop:
    cmp     %r9, %r15
    jge     .L_ret

    // i = m-1
    mov     %r10, %r13
    dec     %r13

.L_i_rem_loop:
    // Load xmm0 = B[i][j]
    // rax = &B[i][j]
    mov     %r13, %rdx
    imul    %r12, %rdx
    add     %r8, %rdx           // row start
    vmovsd  (%rdx, %r15, 8), %xmm0

    // A row ptr
    mov     %r10, %rax
    shl     $3, %rax
    imul    %r13, %rax
    lea     (%rcx, %rax), %r14  // &A[i][0]

    // k = 0
    xor     %eax, %eax

.L_k_rem_loop:
    cmp     %r13, %rax
    jge     .L_i_rem_end

    // Load xmm1 = A[i][k]
    vmovsd  (%r14, %rax, 8), %xmm1

    // Load B[k][j]
    // ptr = r8 + k*r12 + j*8
    mov     %rax, %rbx
    imul    %r12, %rbx
    add     %r8, %rbx
    vmovsd  (%rbx, %r15, 8), %xmm2

    // Update: B[k][j] += B[i][j] * A[i][k]
    // xmm2 += xmm0 * xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2

    vmovsd  %xmm2, (%rbx, %r15, 8)

    inc     %rax
    jmp     .L_k_rem_loop

.L_i_rem_end:
    dec     %r13
    cmp     $1, %r13
    jge     .L_i_rem_loop

    inc     %r15
    jmp     .L_j_rem_loop

.L_ret:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .section .note.GNU-stack,"",@progbits
