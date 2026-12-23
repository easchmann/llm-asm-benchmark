.text
.globl bicg

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# Arguments:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   stack: r (at 8(%rsp) after return address)

bicg:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %rbx              # m
    movq %rsi, %rbp              # n
    movq %rdx, %r12              # A base (original, unmodified)
    movq %rcx, %r13              # s
    movq %r8, %r14               # q
    movq %r9, %r15               # p
    movq 64(%rsp), %r9           # r

    # ---------- Compute s = A^T * r ----------
    # s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]  for j=0..m-1

    movq %rbx, %rcx              # loop counter j = m
    movq %r13, %rdx              # s pointer

L_s_outer:
    xorps %xmm0, %xmm0           # accumulate
    movq %rbp, %r10              # n
    movq %r12, %r11              # A_ptr = A (column j) start of column j
    movq %r9, %rsi               # r pointer

L_s_inner:
    movsd (%r11), %xmm1          # A[i*m + j]
    movsd (%rsi), %xmm2          # r[i]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $8, %rsi                # next r
    movq %rbx, %rax
    shlq $3, %rax                # m*8
    addq %rax, %r11              # move to next row (advance by m doubles)

    decq %r10
    jnz L_s_inner

    movsd %xmm0, (%rdx)          # s[j] = result
    addq $8, %rdx                # next s
    addq $8, %r12                # advance A to next column

    decq %rcx
    jnz L_s_outer

    # Restore A to original base
    movq %rdx, %rax              # temporarily save s pointer end (not needed)
    # Actually we need the original A. We saved original in r12 but modified it.
    # We need to restore it. Original A was stored in r12 at start.
    # But we modified r12. Let's save original A elsewhere before loop.

    # We made a mistake: we modified r12. Better to redo:
    # But we can recover because we know original A base was stored in r12 before
    # and we advanced it by m*8 bytes. But easier: save original A in r8 at start.

    # Let's redo the whole thing cleanly – the above has an error.
    # Actually we still have the original A value in r12 saved before the loop.
    # We advanced r12 by m*8 after the loop. We can compute base = r12 - m*8.

    # Alternative: just reload from stack is messy; better to keep original in a register.
    # Let's restructure with proper registers.

# Cleaner version follows:

.text
.globl bicg

bicg:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %rbx              # m
    movq %rsi, %rbp              # n
    movq %rdx, %r12              # original A base (will preserve)
    movq %rcx, %r13              # s
    movq %r8, %r14               # q
    movq %r9, %r15               # p
    movq 64(%rsp), %r9           # r

    # Save original A in r8 to use for q computation
    movq %r12, %r8

    # ---------- Compute s = A^T * r ----------
    movq %rbx, %rcx              # j = m

L_s_outer2:
    xorps %xmm0, %xmm0
    movq %rbp, %r10              # n
    movq %r8, %r11               # A_ptr = current column start
    movq %r9, %rsi               # r pointer

L_s_inner2:
    movsd (%r11), %xmm1          # A[i*m + j]
    movsd (%rsi), %xmm2          # r[i]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $8, %rsi                # next r
    movq %rbx, %rax
    shlq $3, %rax                # m*8
    addq %rax, %r11              # next row

    decq %r10
    jnz L_s_inner2

    movsd %xmm0, (%r13)          # s[j]
    addq $8, %r13
    addq $8, %r8                 # next column

    decq %rcx
    jnz L_s_outer2

    # r8 now points to A + m*8 (past end). Restore base for q:
    movq %r12, %r8               # original A base

    # ---------- Compute q = A * p ----------
    # q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]  for i=0..n-1

    movq %rbp, %rcx              # i = n

L_q_outer:
    xorps %xmm0, %xmm0
    movq %rbx, %r10              # m
    movq %r8, %r11               # A_ptr = row i start
    movq %r15, %rsi              # p pointer

L_q_inner:
    movsd (%r11), %xmm1          # A[i*m + j]
    movsd (%rsi), %xmm2          # p[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $8, %rsi                # next p
    addq $8, %r11                # next column in row

    decq %r10
    jnz L_q_inner

    movsd %xmm0, (%r14)          # q[i]
    addq $8, %r14

    movq %rbx, %rax
    shlq $3, %rax                # m*8
    addq %rax, %r8               # next row in A

    decq %rcx
    jnz L_q_outer

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .note.GNU-stack,"",@progbits
