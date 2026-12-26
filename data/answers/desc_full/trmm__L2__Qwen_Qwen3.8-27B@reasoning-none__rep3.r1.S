    .text
    .globl trmm
    .type trmm, @function

trmm:
    # System V: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    # A: m x m unit lower triangular, row-major
    # B: m x n, row-major
    # Compute: B = alpha * A^T * B

    # Save callee-saved registers we will use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12      # r12 = m
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A pointer
    mov %rcx, %r15      # r15 = B pointer

    # Handle edge cases
    test %r12, %r12
    jz .Ldone
    test %r13, %r13
    jz .Ldone

    # alpha is in xmm0, keep it there

    # Outer loop: i from 0 to m-1
    # For each i, we process row i of B
    # B_new(i,j) = alpha * ( B_old(i,j) + sum_{k=i+1}^{m-1} A[k][i] * B_old(k,j) )
    #
    # We process i from 0 to m-1. This is safe because:
    # B_new(i,j) depends on B_old(k,j) for k >= i.
    # When we compute B_new(i,j), rows 0..i-1 have been overwritten,
    # but we only need rows i..m-1, which are still intact.

    xor %r8, %r8        # r8 = i = 0
.Lloop_i:
    cmp %r12, %r8
    jge .Ldone

    # r8 = i
    # We'll compute row i of B in-place
    # For this row, we need to accumulate contributions from k = i+1 to m-1

    # First, we need to save the current row B[i][*] because we'll use it
    # as the initial sum. But we can also just start with the diagonal term
    # and add the rest.

    # Let's restructure: for each i, we compute all j simultaneously
    # using vector loads/stores when possible.

    # Actually, let's just do element-by-element for clarity, but with
    # proper register usage to avoid the bug.

    # The bug in the previous code: in the inner k loop, rax was being
    # reused and the final store used the wrong rax value.
    # Let's fix the addressing.

    # For row i:
    #   For each j (0 to n-1):
    #     acc = B[i*n + j]
    #     For k = i+1 to m-1:
    #       acc += A[k*m + i] * B[k*n + j]
    #     B[i*n + j] = alpha * acc

    # We need to be careful: when we write B[i*n + j], we must not have
    # already read that value from B for this j. Since we read it first
    # as acc, that's fine.

    # Let's use these registers:
    # r8 = i
    # r9 = j
    # r10 = k
    # r11 = i*n (base offset for row i of B)
    # rbx = k*m (base offset for row k of A, but we need column i)
    # rax = scratch for computing offsets

    mov %r8, %r11
    imul %r13, %r11   # r11 = i * n

    xor %r9, %r9      # r9 = j = 0
.Lloop_j:
    cmp %r13, %r9
    jge .Lnext_i

    # Offset for B[i][j]
    lea (%r11, %r9), %rax   # rax = i*n + j

    # acc = B[i*n + j]
    movsd (%r15, %rax, 1), %xmm1

    # k loop: k from i+1 to m-1
    mov %r8, %r10
    inc %r10            # r10 = k = i+1
.Lloop_k:
    cmp %r12, %r10
    jge .Lend_k

    # factor = A[k*m + i]
    mov %r10, %rbx
    imul %r12, %rbx     # rbx = k*m
    add %r8, %rbx       # rbx = k*m + i
    movsd (%r14, %rbx, 1), %xmm2

    # bval = B[k*n + j]
    mov %r10, %rax
    imul %r13, %rax     # rax = k*n
    add %r9, %rax       # rax = k*n + j
    movsd (%r15, %rax, 1), %xmm3

    # acc += factor * bval
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1

    inc %r10
    jmp .Lloop_k
.Lend_k:
    # B[i*n + j] = alpha * acc
    mulsd %xmm0, %xmm1

    # Store back to B[i*n + j]. We need the original offset.
    # Recompute it to be safe.
    mov %r8, %rax
    imul %r13, %rax     # rax = i*n
    add %r9, %rax       # rax = i*n + j
    movsd %xmm1, (%r15, %rax, 1)

    inc %r9
    jmp .Lloop_j

.Lnext_i:
    inc %r8
    jmp .Lloop_i

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size trmm, .-trmm
