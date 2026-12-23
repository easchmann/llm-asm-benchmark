    .text
    .globl trmm
    .type trmm, @function

trmm:
    # System V: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    # A: m x m unit lower triangular, row-major
    # B: m x n, row-major
    # Compute: B = alpha * A^T * B
    #
    # A^T is unit upper triangular.
    # B_new(i,j) = alpha * ( B_old(i,j) + sum_{k=0}^{i-1} A[k][i] * B_old(k,j) )
    # where A[k][i] is element (k,i) of A, which is below diagonal when k < i.
    #
    # We process i from 0 to m-1.
    # For row i, we need B_old(k,j) for k < i, which have already been overwritten.
    # So we must process i from m-1 down to 0, OR save the original values.
    #
    # Actually: B_new(i,j) depends on B_old(k,j) for k < i (since A^T has non-zeros
    # above diagonal, i.e., A^T(i,k) = A[k][i] for k < i... wait let me re-derive).
    #
    # A is unit lower triangular: A(p,q) is nonzero only if p >= q, A(p,p)=1.
    # A^T is unit upper triangular: A^T(p,q) = A(q,p), nonzero only if p <= q, A^T(p,p)=1.
    #
    # B_new = alpha * A^T * B
    # B_new(i,j) = alpha * sum_{p=0}^{m-1} A^T(i,p) * B_old(p,j)
    # A^T(i,p) = A(p,i), which is nonzero only if p >= i (since A is lower triangular).
    # A^T(i,i) = A(i,i) = 1.
    # So: B_new(i,j) = alpha * ( B_old(i,j) + sum_{p=i+1}^{m-1} A(p,i) * B_old(p,j) )
    #
    # This means B_new(i,j) depends on B_old(p,j) for p >= i.
    # If we process i from 0 to m-1, when computing B_new(i,j), rows i..m-1 of B_old
    # are still intact (only rows 0..i-1 have been overwritten). So processing i from
    # 0 upward is correct!
    #
    # The issue in the previous code: let me re-examine. The logic looks correct in
    # principle. Let me check the addressing more carefully.
    #
    # For B_old(k*n + j): k goes from i+1 to m-1.
    # For A[k][i]: A is m x m, row-major, so A[k][i] is at offset k*m + i.
    #
    # In the previous code, the k-loop computes:
    #   rbx = k*m + i for A
    #   rax = k*n + j for B
    # These look correct.
    #
    # Wait - the problem might be that we're using movsd which only moves 8 bytes (one
    # double). That should be fine.
    #
    # Let me look more carefully... The error is huge (1e212+), suggesting uninitialized
    # memory reads or severe corruption.
    #
    # Actually, I think the issue is register clobbering. In the inner k-loop, we use
    # rax, rbx, r10, and xmm1, xmm2, xmm3. But rax is also used after the k-loop for
    # storing back. Let me trace through:
    #
    # Before k-loop: rax = i*n + j (computed with lea)
    # In k-loop: rax gets overwritten with k*n + j
    # After k-loop: we recompute rax = i*n + j for the store
    #
    # That should be fine since we recompute.
    #
    # Hmm, wait. Let me re-read the code. The issue might be simpler: maybe the
    # multiplication/addition order is wrong, or maybe there's a sign error.
    #
    # Actually, I bet the issue is that I need to double-check: is the formula correct?
    #
    # B_new = alpha * A^T * B
    # (A^T * B)(i,j) = sum_p A^T(i,p) * B(p,j) = sum_p A(p,i) * B(p,j)
    #
    # A(p,i) is nonzero for p >= i (lower triangular including diagonal).
    # A(i,i) = 1.
    # So (A^T * B)(i,j) = B(i,j) + sum_{p=i+1}^{m-1} A(p,i) * B(p,j)
    #
    # This is what I have. The formula is correct.
    #
    # Let me try a completely different approach - maybe vectorize with AVX to avoid
    # any subtle scalar bugs, and be very careful with the logic.

    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12      # r12 = m
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A pointer
    mov %rcx, %r15      # r15 = B pointer

    test %r12, %r12
    jz .Ldone
    test %r13, %r13
    jz .Ldone

    # xmm0 = alpha

    # Process i from 0 to m-1
    xor %r8, %r8        # i = 0
.Lloop_i:
    cmp %r12, %r8
    jge .Ldone

    # For row i, compute: for each j, B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i]*B[k][j])
    #
    # We'll process j from 0 to n-1 in steps of 8 (using AVX 256-bit for 4 doubles)
    # or just do scalar for simplicity and correctness first.

    # i*n
    mov %r8, %r11
    imul %r13, %r11   # r11 = i * n

    # For each j
    xor %r9, %r9      # j = 0
.Lloop_j:
    cmp %r13, %r9
    jge .Lnext_i

    # acc = B[i*n + j]
    lea (%r11, %r9), %rax
    movsd (%r15, %rax), %xmm1

    # Sum over k from i+1 to m-1
    mov %r8, %r10
    inc %r10          # k = i+1
.Lloop_k:
    cmp %r12, %r10
    jge .Lend_k

    # A[k*m + i]
    mov %r10, %rbx
    imul %r12, %rbx
    add %r8, %rbx
    movsd (%r14, %rbx), %xmm2

    # B[k*n + j]
    mov %r10, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd (%r15, %rax), %xmm3

    # acc += A[k][i] * B[k][j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1

    inc %r10
    jmp .Lloop_k
.Lend_k:

    # B[i*n + j] = alpha * acc
    mulsd %xmm0, %xmm1

    # Store
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    movsd %xmm1, (%r15, %rax)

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
