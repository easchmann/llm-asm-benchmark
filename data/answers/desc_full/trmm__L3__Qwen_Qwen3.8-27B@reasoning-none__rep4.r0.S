    .text
    .globl trmm
    .type trmm, @function
trmm:
    # System V calling convention:
    #   rdi = m
    #   rsi = n
    #   rdx = alpha (as xmm0)
    #   rcx = A (pointer)
    #   r8  = B (pointer)
    
    # We need to compute B = alpha * (A^T) * B
    # A is m x m, unit lower triangular.
    # A^T is unit upper triangular.
    # 
    # For each column j of B (0 <= j < n):
    #   For each row i of B (0 <= i < m):
    #     B[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B_old[k][j]
    # 
    # But wait: A is unit lower triangular, so A[k][i] is non-zero only when k >= i.
    # The diagonal A[i][i] = 1, and A[k][i] for k > i are the stored values.
    # 
    # Actually, let me reconsider. A is unit lower triangular means:
    #   A[i][j] = 1 if i == j
    #   A[i][j] = stored value if i > j
    #   A[i][j] = 0 if i < j
    # 
    # We need A^T * B. (A^T)[i][k] = A[k][i].
    # So (A^T)[i][k] is non-zero when:
    #   k == i: (A^T)[i][i] = A[i][i] = 1
    #   k > i: (A^T)[i][k] = A[k][i] which is stored (since k > i)
    #   k < i: (A^T)[i][k] = A[k][i] = 0 (since k < i means A[k][i] is upper triangle, which is 0)
    # 
    # So (A^T * B)[i][j] = sum_{k=i}^{m-1} A[k][i] * B[k][j]
    # where A[i][i] = 1 and A[k][i] for k > i is from memory.
    # 
    # B_new[i][j] = alpha * (sum_{k=i}^{m-1} A[k][i] * B[k][j])
    # 
    # Note: B is overwritten in place. But since we need B[k][j] for k >= i, and we're 
    # computing from i=0 to i=m-1, when we compute B_new[i][j], we need B[k][j] for 
    # k >= i. If we process i from 0 upward, then B[0][j], B[1][j], ..., B[i-1][j] 
    # have already been overwritten, but B[i][j], B[i+1][j], ..., B[m-1][j] are still 
    # the original values. However, we need B[k][j] for k >= i, which are not yet 
    # overwritten if we go from i=0 to m-1... wait, no. If we overwrite B[i][j] after 
    # computing it, then when computing B[i+1][j], we need B[k][j] for k >= i+1, 
    # which are still original. So processing i from 0 to m-1 works because the 
    # dependency is only on rows k >= i, and we haven't modified those yet when 
    # computing row i... actually wait, we DO modify row i after computing it. 
    # 
    # Let me re-examine: For row i, we need B[k][j] for k = i, i+1, ..., m-1.
    # If we process rows in order i = 0, 1, ..., m-1:
    #   - When computing row i, rows 0 to i-1 have been overwritten.
    #   - We need rows i to m-1, which have NOT been overwritten yet.
    #   - So this works! We can do it in-place.
    # 
    # Algorithm:
    # for j = 0 to n-1:
    #   for i = 0 to m-1:
    #     sum = B[i][j]  (since A[i][i] = 1, the k=i term is 1 * B[i][j])
    #     for k = i+1 to m-1:
    #       sum += A[k][i] * B[k][j]
    #     B[i][j] = alpha * sum
    # 
    # But this is O(m^2 * n) which is fine but could be slower. Let's think about 
    # vectorization.
    # 
    # Alternative: process one column j of B at a time, computing all rows.
    # For a fixed j, we have a vector b[k] = B[k][j] for k=0..m-1.
    # We want to compute b_new[i] = alpha * (b[i] + sum_{k=i+1}^{m-1} A[k][i] * b[k])
    # 
    # This is like a triangular solve or a matrix-vector product with a unit upper 
    # triangular matrix.
    # 
    # Let's just implement the straightforward triple loop. For efficiency, we can 
    # vectorize over j (the columns of B) when possible.
    # 
    # Actually, let me think again. The inner loop over k for a fixed i and j can 
    # be vectorized across j. For fixed i, we compute:
    #   for all j: B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
    # 
    # So for fixed i:
    #   temp[j] = B[i][j] for all j
    #   for k = i+1 to m-1:
    #     a_val = A[k][i]
    #     temp[j] += a_val * B[k][j] for all j
    #   B[i][j] = alpha * temp[j] for all j
    # 
    # This allows vectorization over j. Let's use SSE/AVX to process multiple j's 
    # at once.
    # 
    # With AVX (256-bit), we can process 4 doubles at a time (32 bytes).
    # With SSE (128-bit), we can process 2 doubles at a time (16 bytes).
    # 
    # Let's use SSE2 for simplicity (2 doubles per vector). Or AVX for 4.
    # 
    # Let's use AVX if available, but for simplicity let's just use SSE2 (256-bit 
    # not required, 128-bit is fine). Actually, let me use AVX (256-bit, 4 doubles) 
    # for better performance.
    # 
    # Plan:
    #   i is the outer loop (0 to m-1)
    #   j is vectorized (0 to n-1, in steps of 4 for AVX)
    #   k is the inner loop (i+1 to m-1)
    # 
    # For each i:
    #   Load the row i of B into vector registers (for each group of 4 j's)
    #   For each k from i+1 to m-1:
    #     Load A[k][i] (a single double)
    #     Load B[k][j:j+4]
    #     Multiply and add to accumulator
    #   Multiply accumulator by alpha
    #   Store back to B[i][j:j+4]
    
    # Registers:
    #   rdi = m (save it)
    #   rsi = n (save it)
    #   xmm0 = alpha (save it)
    #   rcx = A pointer
    #   r8 = B pointer
    #   We'll use rbx for i, rdx for j (careful, rdx is used for alpha initially)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r9
    push %r10
    push %r11
    
    # Save m, n, alpha, A, B
    mov %rdi, %r14      # r14 = m
    mov %rsi, %r15      # r15 = n
    movsd (%rdx), %xmm0 # Wait, alpha is passed in xmm0!
    # Actually, in System V, the third argument (alpha, a double) is passed in %xmm0.
    # So alpha is in %xmm0 already.
    # Let me re-read: rdi=m, rsi=n, xmm0=alpha, rcx=A, r8=B
    
    # Let me re-save properly
    mov %rdi, %r14      # r14 = m
    mov %rsi, %r15      # r15 = n
    # alpha is in %xmm0
    mov %rcx, %r12      # r12 = A
    mov %r8, %r13       # r13 = B
    
    # Now we can use other registers freely
    
    # We'll use:
    #   rbx = i
    #   rdx = j (base index for current group of 4)
    #   rsi = k
    #   r9 = pointer to A column i (for the inner loop)
    #   r10, r11 = additional pointers
    
    # Check if m == 0 or n == 0, but problem says m,n >= 1
    
    # Main loop over i from 0 to m-1
    # i = 0
    xor %ebx, %ebx      # rbx = 0 = i
    
.loop_i:
    # For this i, we need to process all j in groups
    # j from 0 to n-1, step 4
    xor %edx, %edx      # rdx = 0 = j
    
.loop_j:
    # Check if rdx + 4 <= r15 (n)
    # If not, we'll handle the remainder separately. For now, let's just do groups of 4
    # and handle the tail.
    
    # Actually, let's first do the vectorized part for j where we can do 4 at a time,
    # then handle the remainder.
    
    # Let me restructure: for each i, process j from 0 to n-1.
    # We'll use AVX (ymm registers) for 4 doubles at a time.
    
    # Load B[i][j..j+3] into ymm0
    # B[i][j] is at r13 + (i*n + j)*8
    # r13 is B, r15 is n, rbx is i, rdx is j
    
    # Compute offset: (rbx * r15 + rdx) * 8
    mov %rbx, %rax
    imul %r15, %rax     # rax = i * n
    add %rdx, %rax      # rax = i * n + j
    lea (%r13, %rax, 8), %r9  # r9 = &B[i][j]
    
    # Load B[i][j..j+3]
    vmovupd (%r9), %ymm0  # ymm0 = B[i][j], B[i][j+1], B[i][j+2], B[i][j+3]
    
    # Now inner loop over k from i+1 to m-1
    # For each k:
    #   a_val = A[k][i] at r12 + (k*m + i)*8
    #   Load B[k][j..j+3] from r13 + (k*n + j)*8
    #   Multiply and add to ymm0
    
    # Set up k = i + 1
    mov %rbx, %rsi
    inc %rsi            # rsi = i + 1 = k
    
.loop_k:
    # Check if k < m
    cmp %r14, %rsi
    jae .end_k          # if k >= m, exit inner loop
    
    # Compute &A[k][i]
    mov %rsi, %rax
    imul %r14, %rax     # rax = k * m
    add %rbx, %rax      # rax = k * m + i
    lea (%r12, %rax, 8), %r10  # r10 = &A[k][i]
    
    # Load A[k][i] into a scalar, then broadcast
    movsd (%r10), %xmm1
    vmovddup %xmm1, %ymm1  # ymm1 = [A[k][i], A[k][i], A[k][i], A[k][i]]
    
    # Compute &B[k][j]
    mov %rsi, %rax
    imul %r15, %rax     # rax = k * n
    add %rdx, %rax      # rax = k * n + j
    lea (%r13, %rax, 8), %r11  # r11 = &B[k][j]
    
    # Load B[k][j..j+3]
    vmovupd (%r11), %ymm2  # ymm2 = B[k][j], B[k][j+1], B[k][j+2], B[k][j+3]
    
    # ymm0 += ymm1 * ymm2
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    
    # k++
    inc %rsi
    jmp .loop_k
    
.end_k:
    # Multiply ymm0 by alpha
    # alpha is in %xmm0, need to broadcast to ymm
    vmovddup %xmm0, %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    
    # Store back to B[i][j..j+3]
    vmovupd %ymm0, (%r9)
    
    # j += 4
    add $4, %edx
    # Check if rdx < r15
    cmp %r15, %rdx
    jb .loop_j
    
    # i++
    inc %rbx
    cmp %r14, %rbx
    jb .loop_i
    
    # Done. Zero out unused vector registers? Not required but good practice.
    # Restore stack
    pop %r11
    pop %r10
    pop %r9
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    
    .size trmm, .-trmm
    .section .note.GNU-stack, "", @progbits
