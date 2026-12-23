    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    pushq   %r8
    pushq   %r9
    movq    %rsp, %rbp
    subq    $32, %rsp
    andq    $-16, %rsp  # ensure 16-byte alignment for SSE/AVX

    # Arguments: %rdi = n, %rsi = A
    # Save them in registers
    movq    %rdi, %r12    # n
    movq    %rsi, %r13    # A

    # Check if n == 0 (shouldn't happen per spec, but safety)
    cmpl    $0, %r12
    je      .Lreturn_zero

    # First, check if A[0] (element (0,0)) is positive
    # If not, return 1 (k=0, so k+1=1)
    movsd   (%r13), %xmm0
    ucomisd $0.0, %xmm0
    jnae    .Lnot_pos_def   # if A[0] <= 0, not positive definite

    # Compute sqrt(A[0])
    sqrtsd  %xmm0, %xmm0
    # Store L[0][0] = sqrt(A[0])
    movsd   %xmm0, (%r13)

    # For each row i from 1 to n-1:
    #   First check if A[i][i] (original) is positive before overwriting
    #   Then compute L[i][j] for j = 0..i
    #   Then update A[i+1..n-1][i] using L[i][j]
    
    # We'll iterate i from 1 to n-1
    # %r14 = current row i
    # %r15 = pointer to row i in A

    xorl    %r14d, %r14d  # i = 0 initially, we'll start from 1
    xorl    %r15d, %r15d  # temp

.Louter_loop:
    addq    $1, %r14
    cmpl    %r14, %r12
    jge     .Ldone

    # i = %r14 (>= 1)
    # Compute offset for row i: i * n
    movq    %r14, %r15
    imulq   %r12, %r15
    addq    %r13, %r15  # %r15 = &A[i][0]

    # Check if A[i][i] is positive
    # Offset for A[i][i] is i*n + i = r15 + r14*n... wait, r15 is already &A[i][0]
    # So A[i][i] is at r15 + i*8 = r15 + r14*8
    movq    %r14, %rax
    shlq    $3, %rax
    addq    %r15, %rax  # %rax = &A[i][i]
    movsd   (%rax), %xmm0
    ucomisd $0.0, %xmm0
    jnae    .Lfail

    # Compute L[i][i] = sqrt(A[i][i] - sum_{j=0}^{i-1} L[i][j]^2)
    # But we need to compute L[i][j] for j < i first, then update A[i][i]
    
    # For j = 0 to i-1: compute L[i][j]
    # L[i][j] = (A[i][j] - sum_{k=0}^{j-1} L[i][k]*L[j][k]) / L[j][j]
    # But wait, A[i][j] for j < i has already been updated by previous columns.
    # Actually, in the standard algorithm, when processing row i, the entries A[i][j] for j < i 
    # are already the values that have been modified by the previous column updates.
    # Let me reconsider the algorithm.

    # Standard Cholesky (lower):
    # for i = 0 to n-1:
    #   for j = 0 to i:
    #     sum = sum_{k=0}^{j-1} L[i][k]*L[j][k]
    #     if i == j: L[i][i] = sqrt(A[i][i] - sum)
    #     else: L[i][j] = (A[i][j] - sum) / L[j][j]
    #   for i2 = i+1 to n-1: A[i2][i] -= L[i][i] * L[i2][i]  (this is the column update)

    # Wait, I'm conflating two equivalent formulations. Let me use the row-based one:
    # for i = 0 to n-1:
    #   for j = 0 to i:
    #     temp = A[i][j]
    #     for k = 0 to j-1:
    #       temp -= L[i][k] * L[j][k]
    #     if i == j:
    #       if temp <= 0: fail
    #       L[i][i] = sqrt(temp)
    #     else:
    #       L[i][j] = temp / L[j][j]

    # This is O(n^3) with inner loop over k. For AVX, this isn't great, but let's do it scalar-ish.
    # Actually, let me just do a simple scalar implementation with SSE.

    # Let me restructure. I'll do:
    # for i from 1 to n-1 (since i=0 is done):
    #   for j from 0 to i:
    #     sum = 0
    #     for k from 0 to j-1:
    #       sum += L[i][k] * L[j][k]
    #     if j == i:
    #       val = A[i][i] - sum
    #       if val <= 0: return i+1
    #       L[i][i] = sqrt(val)
    #     else:
    #       L[i][j] = (A[i][j] - sum) / L[j][j]
    #   # Update column i for rows below
    #   for row from i+1 to n-1:
    #     A[row][i] -= L[i][i] * A[row][i]  # because A[row][i] was originally A[row][i], 
    #     # but wait, after we compute L[i][i], we need to subtract L[i][i]*L[row][i] from A[row][i]
    #     # But L[row][i] hasn't been computed yet. 
    #     # Hmm, actually the column update is: A[row][i] = A[row][i] - L[i][i] * L[row][i]?
    #     # No, that's not right either. Let me think again.

    # Actually, the standard formulation is:
    # L[i][j] is stored in A[i][j] for i >= j.
    # After computing L[i][*] for row i, we don't do a separate column update.
    # Instead, when computing L[row][i] for row > i, we use:
    #   L[row][i] = (A[row][i] - sum_{k=0}^{i-1} L[row][k]*L[i][k]) / L[i][i]
    # And A[row][i] at that point still has the original value minus contributions from previous columns.
    
    # So actually, we don't need to do column updates. We just compute each row from left to right.
    # When computing L[row][j], A[row][j] still holds the value that hasn't been modified by columns >= j.
    # Wait no, A[row][j] IS modified as we go. Let me trace through.

    # Actually, I think the cleanest way is: the value A[row][j] when we need to compute L[row][j] 
    # is the original A[row][j] minus the sum of L[row][k]*L[j][k] for k < j.
    # But we're storing L in A, so we can just compute it directly.

    # Let me just do a straightforward O(n^3) scalar implementation.

    # For current row i (stored in %r14):
    # For j from 0 to i:
    #   Compute sum = sum_{k=0}^{j-1} A[i][k] * A[j][k]  (since L is stored in A)
    #   if j == i:
    #     val = A[i][i] - sum
    #     if val <= 0: return i+1
    #     A[i][i] = sqrt(val)
    #   else:
    #     A[i][j] = (A[i][j] - sum) / A[j][j]

    # Let's implement this.
    
    xorl    %r15d, %r15d  # j = 0

.Linner_j:
    # j = %r15
    # Compute sum = sum_{k=0}^{j-1} A[i][k] * A[j][k]
    xorl    %r8d, %r8d    # k = 0
    pxor    %xmm1, %xmm1  # sum = 0.0

    cmpl    %r8d, %r15d
    jge     .Lno_inner_sum  # if j == 0, skip inner sum

.Linner_k:
    # k = %r8
    # Get A[i][k] and A[j][k]
    # A[i][k] is at A + i*n + k = r15_ptr + k*8 where r15_ptr = &A[i][0]
    # Wait, I used r15 for j. Let me rename.
    # Let me use %r10 for row i pointer, %r11 for j, etc.
    # This is getting messy. Let me restart with better register allocation.

    # I'll restart the whole thing with cleaner register usage.

    jmp     .Lfail  # temporary, will redo

.Lreturn_zero:
    xorl    %eax, %eax
    jmp     .Lepilogue

.Lfail:
    # Return i+1 where i is the row that failed
    # If we failed at row i (0-indexed), return i+1
    leaq    (%r14, $1), %eax
    jmp     .Lepilogue

.Lnot_pos_def:
    # A[0] <= 0, return 1
    movl    $1, %eax
    jmp     .Lepilogue

.Ldone:
    xorl    %eax, %eax

.Lepilogue:
    addq    $32, %rsp
    popq    %r9
    popq    %r8
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size cholesky, .-cholesky
