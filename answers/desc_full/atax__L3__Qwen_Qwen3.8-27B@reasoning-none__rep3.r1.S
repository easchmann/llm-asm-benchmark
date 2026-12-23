# atax: y = A^T * (A * x)
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V x86-64 calling convention:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = x
#   r8  = y
#   r9  = tmp

    .text
    .globl atax
    .type atax, @function
    .p2align 4

atax:
    # Save callee-saved registers we'll use
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Map arguments to convenient registers
    mov %rdi, %r12    # r12 = m
    mov %rsi, %r13    # r13 = n
    mov %rdx, %r14    # r14 = A
    mov %rcx, %r15    # r15 = x
    # r8 = y, r9 = tmp remain

    # ---- Phase 1: tmp[i] = A[i,:] * x  (m x n) * (n x 1) = m x 1 ----
    # For each row i of A, compute dot product with x, store in tmp[i].

    # Initialize i = 0
    xor %rbx, %rbx    # rbx = i (row index)

.loop1_outer:
    cmp %r12, %rbx
    jge .loop1_done

    # tmp[i] = 0
    xorpd %xmm0, %xmm0

    # j = 0
    xor %rax, %rax    # rax = j (column index)

    # Precompute base address for row i: r14 + rbx * r13 * 8
    # We'll use rdx as a pointer to the current row element
    imul %r13, %rbx   # r13 = rbx * r13 (but we need rbx preserved, so use imul with different dest)
    # Actually, let's compute row offset: rbx * r13
    mov %rbx, %rdx
    imul %r13, %rdx       # rdx = rbx * r13
    lea (%r14, %rdx, 8), %rdx  # rdx = &A[i*n]

.loop1_inner:
    cmp %r13, %rax
    jge .loop1_inner_done

    # Load A[i*n + j] = [rdx + rax*8]
    movsd (%rdx, %rax, 8), %xmm1
    # Load x[j]
    movsd (%r15, %rax, 8), %xmm2
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    inc %rax
    jmp .loop1_inner

.loop1_inner_done:
    # Store tmp[i] = xmm0
    movsd %xmm0, (%r9, %rbx, 8)

    inc %rbx
    jmp .loop1_outer

.loop1_done:

    # ---- Phase 2: y[j] = A^T[:,j] * tmp = sum_i A[i*n + j] * tmp[i] ----
    # For each column j, compute dot product of column j of A with tmp.

    # j = 0
    xor %rbx, %rbx    # rbx = j (column index)

.loop2_outer:
    cmp %r13, %rbx
    jge .loop2_done

    # y[j] = 0
    xorpd %xmm0, %xmm0

    # i = 0
    xor %rax, %rax    # rax = i (row index)

.loop2_inner:
    cmp %r12, %rax
    jge .loop2_inner_done

    # Load A[i*n + j] and tmp[i], multiply and accumulate
    # Address of A[i*n + j] = r14 + (rax * r13 + rbx) * 8
    mov %rax, %rdx
    imul %r13, %rdx       # rdx = rax * r13
    add %rbx, %rdx        # rdx = rax*r13 + rbx
    lea (%r14, %rdx, 8), %rdx  # rdx = &A[i*n+j]
    movsd (%rdx), %xmm1        # xmm1 = A[i*n+j]
    movsd (%r9, %rax, 8), %xmm2 # xmm2 = tmp[i]
    mulsd %xmm2, %xmm1          # xmm1 = A[i*n+j] * tmp[i]
    addsd %xmm1, %xmm0          # xmm0 += A[i*n+j]*tmp[i]

    inc %rax
    jmp .loop2_inner

.loop2_inner_done:
    # Store y[j] = xmm0
    movsd %xmm0, (%r8, %rbx, 8)

    inc %rbx
    jmp .loop2_outer

.loop2_done:

    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size atax, .-atax
