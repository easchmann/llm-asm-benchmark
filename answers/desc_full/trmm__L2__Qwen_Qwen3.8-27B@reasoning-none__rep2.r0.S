/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * Computes B = alpha * A^T * B
 * where A is m x m unit lower triangular (diagonal = 1, only strictly lower
 * triangle entries used), B is m x n, both row-major.
 *
 * A^T[i][j] = A[j][i] if j > i (since A is lower triangular, A^T is upper)
 * A^T[i][i] = 1
 * A^T[i][j] = 0 if j < i
 *
 * B_new[i][k] = alpha * sum_{j=i}^{m-1} A[j][i] * B_old[j][k]
 *
 * For each row i of the result:
 *   B_new[i][k] = alpha * (B_old[i][k] + sum_{j=i+1}^{m-1} A[j][i] * B_old[j][k])
 *
 * We process row by row from bottom to top? No, actually since we're overwriting B,
 * we need to be careful. Let's think:
 *
 * B_new[i][k] depends on B_old[j][k] for j >= i.
 * If we compute rows from top to bottom (i=0,1,...,m-1), then when computing row i,
 * we need B_old[j][k] for j > i, which have already been overwritten if we process
 * top-down. So we must process bottom-up (i = m-1, m-2, ..., 0).
 *
 * For i = m-1: B_new[m-1][k] = alpha * B_old[m-1][k]  (no sum term)
 * For i = m-2: B_new[m-2][k] = alpha * (B_old[m-2][k] + A[m-1][m-2] * B_old[m-1][k])
 *   Note: B_old[m-1][k] is still available because we haven't overwritten it yet
 *   if we process bottom-up.
 *
 * So processing from i = m-1 down to 0 works.
 *
 * System V calling convention for x86-64:
 *   rdi = m
 *   rsi = n
 *   xmm0 = alpha
 *   rdx = A
 *   rcx = B
 *
 * Clobbers: xmm0-xmm31, rax, rbx, rcx, rdx, rsi, rdi, r8-r11
 */

    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Arguments:
    #   rdi = m
    #   rsi = n
    #   xmm0 = alpha
    #   rdx = A (const double *)
    #   rcx = B (double *)
    
    # Save arguments to stable registers
    mov     r8, rdi          # r8 = m
    mov     r9, rsi          # r9 = n
    mov     r10, rdx         # r10 = A
    mov     r11, rcx         # r11 = B
    # xmm0 holds alpha, save it
    movsd   xmm1, xmm0       # xmm1 = alpha
    
    # If m == 0 or n == 0, return immediately (though problem says >= 1)
    test    r8, r8
    je      .Ldone
    test    r9, r9
    je      .Ldone
    
    # We process rows from i = m-1 down to 0
    # Use a loop with counter = m-1, m-2, ..., 0
    
    mov     rax, r8
    dec     rax              # rax = m-1 = starting i
    
.Lrow_loop:
    # rax = i (current row, going from m-1 down to 0)
    
    # B[i] is at B + i * n * 8
    # A[i] column: A[j][i] for j = i+1 to m-1, stored at A + j*m + i
    
    # Start with B_new[i][k] = alpha * B_old[i][k]
    # Then add alpha * sum_{j=i+1}^{m-1} A[j][i] * B_old[j][k]
    
    # Compute pointer to B[i]
    mov     rbx, r11         # rbx = B
    mov     rdx, r9          # rdx = n
    imul    rdx, rdx, rax    # rdx = i * n  (this is wrong, rax is i)
    # Wait, I need to be more careful with register usage.
    
    # Let me redo this with cleaner register usage.
    # i is in rax
    # B + i*n*8
    mov     rdx, r9          # n
    imul    rdx, rax         # rdx = i * n
    lea     rdx, [r11 + rdx*8]  # rdx = &B[i][0]
    
    # We'll compute B_new[i][k] for k = 0 to n-1
    # Initialize: B_new[i][k] = alpha * B_old[i][k]
    # Then for j from i+1 to m-1: B_new[i][k] += alpha * A[j][i] * B_old[j][k]
    
    # Let's use a different approach: compute the sum first without alpha,
    # then multiply by alpha at the end. Actually, let's factor alpha.
    # B_new[i][k] = alpha * (B_old[i][k] + sum_{j=i+1}^{m-1} A[j][i] * B_old[j][k])
    # Let S[k] = B_old[i][k] + sum_{j=i+1}^{m-1} A[j][i] * B_old[j][k]
    # Then B_new[i][k] = alpha * S[k]
    
    # We need to accumulate S[k] for all k.
    # This is tricky because n is runtime. Let's process element by element
    # or use vectorization.
    
    # For simplicity and correctness, let's do it element by element first,
    # then we can optimize. But n can be large, so let's try to vectorize.
    
    # Actually, let me think about this differently. The operation for row i is:
    # B[i] = alpha * (B[i] + sum_{j=i+1}^{m-1} A[j][i] * B[j])
    
    # This is like: B[i] = alpha * B[i]; then for j from i+1 to m-1:
    #   B[i][k] += alpha * A[j][i] * B[j][k]
    # But that's wrong because we'd be using already-modified B[i]. 
    # No wait, we're modifying B[i] in place, but we're adding to it terms 
    # that depend on B[j] (j > i), not on B[i]. So we can do:
    #   B[i][k] *= alpha
    #   for j = i+1 to m-1:
    #       B[i][k] += alpha * A[j][i] * B[j][k]
    # This works because B[j] for j > i hasn't been modified yet (we're going
    # bottom-up).
    
    # Actually even simpler: 
    #   temp[k] = B[i][k]
    #   for j = i+1 to m-1:
    #       temp[k] += A[j][i] * B[j][k]
    #   B[i][k] = alpha * temp[k]
    # But we can't easily store temp without extra memory.
    
    # Best approach: 
    #   B[i] = alpha * B[i]
    #   for j = i+1 to m-1:
    #       B[i] += alpha * A[j][i] * B[j]  (element-wise, scalar multiply of row j by A[j][i]*alpha, then add to B[i])
    
    # Let's do: 
    #   scale = alpha
    #   B[i][k] = scale * B[i][k]  for all k
    #   for j = i+1 to m-1:
    #       aji = A[j][i]  (scalar)
    #       factor = alpha * aji
    #       B[i][k] += factor * B[j][k]  for all k
    
    # This is efficient! Each inner operation is: scale a row by a scalar and add.
    
    # First: B[i] *= alpha
    mov     r12, rdx         # r12 = &B[i][0]
    mov     r13, r9          # r13 = n (number of columns)
    
    # Multiply B[i][0..n-1] by alpha
    # Use vectorized approach
    # n is in r13. Process 8 doubles at a time with AVX? Or use SSE2 for 2 at a time.
    # Let's use a simple loop for now, can be optimized.
    
    # Actually, let's use AVX2 for 8 doubles at a time.
    # But we need to handle remainders.
    
    # For the multiplication by alpha:
    mov     r14, r12         # r14 = pointer to current element
    mov     r15, r13         # r15 = number of elements remaining
    
    # Process 8 at a time with AVX (ymm = 256 bits = 8 doubles)
    # Actually, let's just do a scalar loop for correctness, it's simpler.
    # n is typically not huge in these problems, and clarity is important.
    
    # Multiply B[i][k] by alpha for k=0 to n-1
    xor     r14d, r14d       # k = 0
.Lscale_Bi:
    cmp     r14, r13
    jge     .Lscale_Bi_done
    movsd   xmm2, [r12 + r14*8]
    mulsd   xmm2, xmm1       # xmm1 = alpha
    movsd   [r12 + r14*8], xmm2
    inc     r14
    jmp     .Lscale_Bi
.Lscale_Bi_done:
    
    # Now for j from i+1 to m-1:
    #   aji = A[j][i]
    #   factor = alpha * aji
    #   B[i][k] += factor * B[j][k] for k=0 to n-1
    
    # j starts at i+1, ends at m-1
    mov     r14, rax         # r14 = j, starting at i
    inc     r14              # r14 = i+1
    
.Lj_loop:
    cmp     r14, r8
    jge     .Lj_loop_done    # r8 = m, if j >= m, done
    
    # aji = A[j][i], A is at r10, A[j][i] = A + j*m + i
    mov     r15, r14
    imul    r15, r8          # r15 = j * m
    add     r15, rax         # r15 = j*m + i
    movsd   xmm2, [r10 + r15*8]  # xmm2 = A[j][i]
    
    # factor = alpha * aji
    mulsd   xmm2, xmm1       # xmm2 = alpha * A[j][i]
    
    # B[j] is at B + j*n*8
    mov     r15, r14
    imul    r15, r9          # r15 = j * n
    lea     r15, [r11 + r15*8]  # r15 = &B[j][0]
    
    # B[i][k] += factor * B[j][k] for k=0 to n-1
    # B[i] is at r12
    xor     r16d, r16d       # k = 0
.Linner_k:
    cmp     r16, r13
    jge     .Linner_k_done
    movsd   xmm3, [r15 + r16*8]   # B[j][k]
    mulsd   xmm3, xmm2             # factor * B[j][k]
    movsd   xmm4, [r12 + r16*8]   # B[i][k]
    addsd   xmm4, xmm3
    movsd   [r12 + r16*8], xmm4
    inc     r16
    jmp     .Linner_k
.Linner_k_done:
    
    inc     r14
    jmp     .Lj_loop
.Lj_loop_done:
    
    # Move to next row: i = i-1
    dec     rax
    cmp     rax, r8
    # r8 = m, but we want to continue while i >= 0
    # We started at m-1 and go down to 0
    test    rax, rax
    jge     .Lrow_loop
    
.Ldone:
    ret

    .size trmm, .-trmm
