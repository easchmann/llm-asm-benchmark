    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Arguments (System V AMD64 ABI):
    #   %rdi = m
    #   %rsi = n
    #   %xmm0 = alpha
    #   %rdx = A (const double *)
    #   %rcx = B (double *)

    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rax

    movq    %rdi, %rbx      # m
    movq    %rsi, %r12      # n
    movapd  %xmm0, %xmm13   # alpha
    movq    %rdx, %r13      # A
    movq    %rcx, %r14      # B

    # We compute B = alpha * A^T * B
    # where A is m x m unit lower triangular.
    #
    # B is m x n, row-major.
    # We will iterate over rows of B (i = 0 .. m-1).
    # For each row i of B, the new row i is:
    #   new_B[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * old_B[k][j]
    #
    # Since A is unit lower triangular, A[i][i] = 1, and A[k][i] for k < i is 0.
    # So the sum starts at k = i, where A[i][i] = 1.
    #
    # Strategy:
    #   For i from m-1 down to 0:
    #     Compute row i of new B as:
    #       new_row_i = alpha * ( A[i][i] * old_row_i + sum_{k=i+1}^{m-1} A[k][i] * old_row_k )
    #     Since A[i][i] = 1:
    #       new_row_i = alpha * ( old_row_i + sum_{k=i+1}^{m-1} A[k][i] * old_row_k )
    #
    #   We process rows from bottom to top so that when we compute row i,
    #   rows k > i have already been overwritten. But we need the OLD values of rows k > i.
    #   So we should process from top to bottom? No wait:
    #
    #   Let's think again. If we process i from 0 to m-1:
    #     When computing row i, we need old rows k > i. Those haven't been overwritten yet
    #     if we haven't processed them. But we will overwrite row i in place.
    #     The problem is that for row i+1, we need old row i. But if we've already overwritten row i,
    #     we lost the old value.
    #
    #   So we need to process from bottom to top: i = m-1, m-2, ..., 0.
    #   When processing row i, rows k > i have already been overwritten (they now hold new values).
    #   But we need OLD values of rows k > i!
    #
    #   Hmm, that's a problem. Let me reconsider.
    #
    #   Actually, let's re-examine. A^T * B:
    #   (A^T * B)[i][j] = sum_k A^T[i][k] * B[k][j] = sum_k A[k][i] * B[k][j]
    #   Since A is lower triangular, A[k][i] = 0 for k < i.
    #   So (A^T * B)[i][j] = sum_{k=i}^{m-1} A[k][i] * B[k][j]
    #
    #   For i = m-1: sum is just A[m-1][m-1] * B[m-1][j] = 1 * B[m-1][j] = B[m-1][j]
    #   For i = m-2: A[m-2][m-2]*B[m-2][j] + A[m-1][m-2]*B[m-1][j] = B[m-2][j] + A[m-1][m-2]*B[m-1][j]
    #   ...
    #   For i = 0: B[0][j] + A[1][0]*B[1][j] + A[2][0]*B[2][j] + ... + A[m-1][0]*B[m-1][j]
    #
    #   If we compute i from m-1 down to 0:
    #     i = m-1: new_B[m-1] = alpha * old_B[m-1]. Overwrite row m-1.
    #     i = m-2: new_B[m-2] = alpha * (old_B[m-2] + A[m-1][m-2] * old_B[m-1]).
    #       But old_B[m-1] has been overwritten! We need to save it.
    #
    #   Alternative: compute i from 0 to m-1:
    #     i = 0: new_B[0] = alpha * (old_B[0] + A[1][0]*old_B[1] + ... + A[m-1][0]*old_B[m-1])
    #       Overwrite row 0.
    #     i = 1: new_B[1] = alpha * (old_B[1] + A[2][1]*old_B[2] + ... + A[m-1][1]*old_B[m-1])
    #       We need old_B[1], which is still intact (we only overwrote row 0).
    #       We need old_B[2], ..., old_B[m-1], all intact.
    #       This works!
    #
    #   So we process i from 0 to m-1. For each i, we compute the dot product of
    #   column i of A (from row i to m-1) with the corresponding rows of B.
    #
    #   For each i:
    #     acc_j = 0 for each j
    #     for k from i to m-1:
    #       a_ki = (k == i) ? 1.0 : A[k][i]
    #       for j from 0 to n-1:
    #         acc_j += a_ki * old_B[k][j]
    #     for j from 0 to n-1:
    #       new_B[i][j] = alpha * acc_j
    #
    #   This is O(m^2 * n) which is the same as the dense case but we exploit
    #   that A is triangular (only k >= i terms).

    # Check if m is 0 (shouldn't happen per spec, but safe)
    cmpq    %rbx, $0
    jle     .Ldone

    # We'll use a simple scalar-ish approach with some SIMD for the inner j loop.
    # For clarity and correctness, let's do a straightforward triple loop.
    # i = 0 to m-1
    #   k = i to m-1  
    #     a_ki = (k==i) ? 1.0 : *(A + k*m + i)
    #     if a_ki == 0: skip (but it's unit lower triangular so diagonal is 1,
    #                    and below-diagonal entries can be anything including 0)
    #     for j = 0 to n-1:
    #       B[i][j] += a_ki * B[k][j]
    #   B[i][j] *= alpha for all j

    # Wait, I had it backwards. Let me re-derive.
    # new_B[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * old_B[k][j]
    #
    # If I do:
    #   for i = 0 to m-1:
    #     for k = i to m-1:
    #       for j = 0 to n-1:
    #         tmp[i][j] += A[k][i] * B[k][j]
    #     for j = 0 to n-1:
    #       B[i][j] = alpha * tmp[i][j]
    #
    # This requires a temporary row for the accumulator. Let's use a small stack buffer or registers.
    # Actually, since n can be large, let's just do it with a per-row accumulator in memory (reusing a stack buffer) or 
    # we can compute it differently.
    #
    # Alternative approach without extra memory:
    #   for i = 0 to m-1:
    #     # Start with B[i] as the base (since A[i][i]=1, the k=i term is just B[i] itself)
    #     for k = i+1 to m-1:
    #       a_ki = A[k][i]
    #       if a_ki != 0:
    #         for j = 0 to n-1:
    #           B[i][j] += a_ki * B[k][j]
    #     for j = 0 to n-1:
    #       B[i][j] *= alpha
    #
    # This works because:
    #   After the k=i term: B[i][j] holds old_B[i][j] (which is A[i][i]*old_B[i][j] = 1*old_B[i][j])
    #   After each k: B[i][j] accumulates A[k][i]*old_B[k][j]
    #   After all k: B[i][j] = sum_{k=i}^{m-1} A[k][i]*old_B[k][j]
    #   Then multiply by alpha.
    #
    # And crucially, when we process row i, rows k > i haven't been modified yet
    # (we're going in increasing i order), so B[k] still holds old values. 

    movq    $0, %r15        # i = 0

.Louter_i:
    # r15 = i
    # Process row i of B
    # First, the k=i term is just B[i] itself (A[i][i]=1), so nothing to add.
    # Now for k = i+1 to m-1:
    #   a_ki = A[k][i] = *(A + k*m + i)
    #   B[i][j] += a_ki * B[k][j] for all j

    leaq    1(%r15), %r11   # k starts at i+1
    cmpq    %rbx, %r11
    jge     .Lscale_row      # if k >= m, skip to scaling

.Linner_k:
    # r11 = k
    # Compute a_ki = A[k][i]
    # A is m x m, row-major. A[k][i] is at A + k*m + i
    movq    %rbx, %r10
    imulq   %rbx, %r10       # r10 = k * m
    addq    %r15, %r10       # r10 = k * m + i
    leaq    (%r13,%r10,8), %rax   # rax = &A[k][i]
    movsd   (%rax), %xmm2    # xmm2 = a_ki

    # Skip if zero
    comisd  $0.0, %xmm2
    je      .Lnext_k

    # For j = 0 to n-1: B[i][j] += a_ki * B[k][j]
    # B[i][j] is at B + i*n + j
    # B[k][j] is at B + k*n + j
    
    movq    %r12, %r9       # n
    leaq    (%r14,%r15,%r12,8), %rax   # This is wrong. Let me fix.
    
    # B + i*n
    movq    %r12, %rax
    imulq   %r15, %rax       # rax = i * n
    leaq    (%r14,%rax,8), %rax   # rax = &B[i][0]
    
    # B + k*n
    movq    %r12, %rcx
    imulq   %r11, %rcx       # rcx = k * n
    leaq    (%r14,%rcx,8), %rcx   # rcx = &B[k][0]

    movq    %r12, %r8       # r8 = j counter
    movsd   %xmm2, %xmm3    # save a_ki

.Linner_j:
    # j in r8
    leaq    (%rax,%r8,8), %rdx     # &B[i][j]
    leaq    (%rcx,%r8,8), %rsi     # &B[k][j]
    
    movsd   (%rsi), %xmm4           # B[k][j]
    mulsd   %xmm3, %xmm4            # a_ki * B[k][j]
    addsd   %xmm4, (%rdx)           # B[i][j] += a_ki * B[k][j]
    
    incq    %r8
    cmpq    %r12, %r8
    jl      .Linner_j

.Lnext_k:
    incq    %r11
    cmpq    %rbx, %r11
    jl      .Linner_k

.Lscale_row:
    # Multiply B[i][j] by alpha for all j
    movq    %r12, %r8       # j
    leaq    (%r14,%r15,%r12,8), %rax   # &B[i][0] -- wrong again, need imul

    # Let me redo the address computation more carefully.
    # B + i*n: 
    movq    %r12, %rax
    imulq   %r15, %rax
    salq    %rax, 3
    leaq    (%r14,%rax), %rax   # rax = &B[i][0]

    .Lscale_j:
    leaq    (%rax,%r8,8), %rdx
    movsd   (%rdx), %xmm4
    mulsd   %xmm13, %xmm4       # * alpha
    movsd   %xmm4, (%rdx)
    
    incq    %r8
    cmpq    %r12, %r8
    jl      .Lscale_j

    # Next i
    incq    %r15
    cmpq    %rbx, %r15
    jl      .Louter_i

.Ldone:
    popq    %rax
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret
