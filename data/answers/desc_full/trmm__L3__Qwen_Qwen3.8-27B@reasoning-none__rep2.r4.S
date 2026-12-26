    .text
    .globl trmm
    .type trmm, @function

trmm:
    # System V ABI arguments:
    # %rdi = m
    # %rsi = n
    # %xmm0 = alpha
    # %rdx = A (const double *)
    # %rcx = B (double *)

    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r8
    push %r9
    push %r10
    push %r11

    # Map arguments
    mov  %rdi, %r12      # r12 = m
    mov  %rsi, %r13      # r13 = n
    mov  %rdx, %r14      # r14 = A
    mov  %rcx, %r15      # r15 = B

    # Save alpha to stack (after 10 pushes, rsp is at original - 80)
    # alpha is in xmm0, save it
    sub  $16, %rsp
    movsd %xmm0, 8(%rsp)    # save alpha

    # Loop: i from 0 to m-1
    mov  $0, %rax            # rax = i

.Loop_i:
    cmp  %rax, %r12
    jge  .Done_i

    # Save B[i][j] for all j before overwriting
    # We need the original row i of B to compute the sum
    # For each j, B_new[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B_old[k][j]
    # We read B[k][j] for k >= i. When k=i, we need B_old[i][j].
    # If we write B[i][j] before reading B[i][j] for the sum, we lose it.
    # So we must compute all B_new[i][j] using B_old values, then store.
    
    # Strategy: for each j, compute the sum using B[k][j] for k from i to m-1
    # The key issue: when k=i, we read B[i][j]. If we've already overwritten B[i][j],
    # we read the new value instead of old.
    # Solution: compute the entire row i of the result using the original B values.
    # We can do this by first computing all products for row i, or by being careful
    # about the order.
    
    # Actually, the correct approach: for row i, we need B_old[k][j] for k>=i.
    # B_old[i][j] is the current value of B[i][j] (not yet overwritten for this i).
    # B_old[k][j] for k>i is also unchanged since we only modify row i.
    # So if we compute B_new[i][j] and store it, then for the NEXT j', we still
    # need B_old[i][j'] which is still intact (different column).
    # BUT for the same j, if we compute B_new[i][j] and store it, then if we need
    # B[i][j] again for another computation in the same row i... no, each (i,j) is
    # computed once.
    
    # Wait, the issue is: for fixed i, we compute B_new[i][0], B_new[i][1], ..., B_new[i][n-1].
    # For B_new[i][j], we need B_old[k][j] for k from i to m-1.
    # B_old[i][j] is the current value at B[i][j] BEFORE we write B_new[i][j].
    # B_old[k][j] for k>i is at B[k][j], which we haven't touched.
    # So if we compute B_new[i][j] and write it to B[i][j], that's fine for other j' != j.
    # For the same j, we only compute it once. So the order within a row is fine.
    
    # The REAL bug in the previous code: let me re-examine.
    # B_new[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B[k][j]
    # A is unit lower triangular, so A[k][i] is used for k >= i.
    # Wait, "unit lower triangular" means A[i][j] = 0 for i < j, A[i][i] = 1, 
    # and A[i][j] for i > j is the stored value.
    # So A[k][i] is nonzero for k >= i (since k > i means lower part, k == i means diagonal).
    # For k < i, A[k][i] = 0 (upper part), so we don't use it.
    # So the sum is from k = i to m-1, which is correct.
    
    # Let me check the indexing:
    # A[k][i]: row k, column i of A. A is m x m, row-major, so index = k*m + i. Correct.
    # B[k][j]: row k, column j of B. B is m x n, row-major, so index = k*n + j. Correct.
    # B[i][j]: row i, column j of B. index = i*n + j. Correct.
    
    # Hmm, the logic seems correct. Let me check the 1x1 case:
    # m=1, n=1. i=0, j=0, k from 0 to 0.
    # A[0][0] is the diagonal, which is 1 (unit lower triangular).
    # B[0][0] is the input.
    # B_new[0][0] = alpha * A[0][0] * B[0][0] = alpha * 1 * B[0][0] = alpha * B[0][0].
    # But A[0][0] in memory might not be 1! The problem says "its diagonal is taken to be 1"
    # meaning we should TREAT it as 1, not read it from memory.
    
    # THAT'S THE BUG! We should use 1.0 for the diagonal element A[i][i], not read it from memory.
    
    mov  $0, %rbx            # rbx = j

.Loop_j:
    cmp  %rbx, %r13
    jge  .Next_i

    # Initialize accumulator to 0.0
    xorpd %xmm0, %xmm0       # xmm0 = 0.0

    # Inner loop: k from i to m-1
    mov  %rax, %rcx          # rcx = k = i

.Loop_k:
    cmp  %rcx, %r12
    jge  .Finish_j

    # Load B[k][j]: index = k * n + j
    mov  %rcx, %r8
    imul %r13, %r8           # r8 = k * n
    add  %rbx, %r8           # r8 = k * n + j
    lea  (%r15, %r8, 8), %r9 # r9 = &B[k][j]
    movsd (%r9), %xmm2       # xmm2 = B[k][j]

    # For A[k][i]:
    # If k == i, A[k][i] = 1.0 (diagonal, treated as 1)
    # If k > i, A[k][i] is stored at A[k*m + i]
    # k < i: not in range (k starts at i)
    
    cmp  %rcx, %rax          # compare k with i
    je   .Diag

    # k > i: load from memory
    mov  %rcx, %r8
    imul %r12, %r8           # r8 = k * m
    add  %rax, %r8           # r8 = k * m + i
    lea  (%r14, %r8, 8), %r9 # r9 = &A[k][i]
    movsd (%r9), %xmm1       # xmm1 = A[k][i]
    mulsd %xmm2, %xmm1       # xmm1 = A[k][i] * B[k][j]
    addsd %xmm1, %xmm0       # acc += product
    jmp  .Next_k

.Diag:
    # k == i: A[k][i] = 1.0, so product is just B[k][j]
    addsd %xmm2, %xmm0       # acc += B[i][j]
    jmp  .Next_k

.Next_k:
    add  $1, %rcx            # k++
    jmp  .Loop_k

.Finish_j:
    # Multiply by alpha
    movsd 8(%rsp), %xmm3    # xmm3 = alpha
    mulsd %xmm0, %xmm3       # xmm3 = alpha * acc

    # Store to B[i][j]: index = i * n + j
    mov  %rax, %r8
    imul %r13, %r8           # r8 = i * n
    add  %rbx, %r8           # r8 = i * n + j
    lea  (%r15, %r8, 8), %r9 # r9 = &B[i][j]
    movsd %xmm3, (%r9)       # B[i][j] = result

    add  $1, %rbx            # j++
    jmp  .Loop_j

.Next_i:
    add  $1, %rax            # i++
    jmp  .Loop_i

.Done_i:
    # Restore stack and registers
    add  $16, %rsp
    pop  %r11
    pop  %r10
    pop  %r9
    pop  %r8
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
