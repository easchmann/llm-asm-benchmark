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
    movq %rdx, %r12              # original A base
    movq %rcx, %r13              # s
    movq %r8, %r14               # q
    movq %r9, %r15               # p
    movq 64(%rsp), %r9           # r

    # Save original A pointer in r8 (will be used for q computation)
    movq %r12, %r8

    # ---------- Compute s = A^T * r ----------
    # s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]  for j=0..m-1
    movq %rbx, %rcx              # j = m

L_s_outer:
    xorps %xmm0, %xmm0           # accumulate
    movq %rbp, %r10              # n
    movq %r8, %r11               # A_ptr = start of current column
    movq %r9, %rsi               # r pointer

L_s_inner:
    movsd (%r11), %xmm1          # A[i*m + j]
    movsd (%rsi), %xmm2          # r[i]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    addq $8, %rsi                # next r
    movq %rbx, %rax
    shlq $3, %rax                # m*8
    addq %rax, %r11              # move to next row

    decq %r10
    jnz L_s_inner

    movsd %xmm0, (%r13)          # s[j] = result
    addq $8, %r13                # next s
    addq $8, %r8                 # advance to next column in A

    decq %rcx
    jnz L_s_outer

    # Restore A base pointer for q computation
    movq %r12, %r8

    # ---------- Compute q = A * p ----------
    # q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]  for i=0..n-1
    movq %rbp, %rcx              # i = n

L_q_outer:
    xorps %xmm0, %xmm0           # accumulate
    movq %rbx, %r10              # m
    movq %r8, %r11               # A_ptr = current row start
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

    movsd %xmm0, (%r14)          # q[i] = result
    addq $8, %r14                # next q

    movq %rbx, %rax
    shlq $3, %rax                # m*8
    addq %rax, %r8               # advance to next row in A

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
