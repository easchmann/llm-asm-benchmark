# x86-64 Linux, System V ABI
# void trmm(long m, long n, double alpha, const double *A, double *B)
# A: m x m unit lower triangular, row-major.  A[i][j] at A + 8*(i*m + j).
# B: m x n, row-major.  B[i][j] at B + 8*(i*n + j).
# Compute B := alpha * A^T * B.
# A is unit lower triangular: diagonal = 1, entries above diagonal ignored.
# A^T is unit upper triangular: (A^T)[i][j] = A[j][i] for j >= i.
# So (A^T * B)[i][j] = sum_{k=i}^{m-1} A[k][i] * B[k][j].

    .text
    .globl trmm
    .type trmm, @function

trmm:
    # rcx = m
    # rdx = n
    # xmm0 = alpha
    # rsi = A
    # rdi = B

    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save alpha in a callee-saved spot?  xmm0 is caller-saved but we
    # don't call anything, so we can keep it in xmm0.
    # Actually, we need to be careful: we'll be using xmm registers.
    # Let's store alpha in a memory location or in a register we won't clobber.
    # We'll use xmm0 for alpha throughout, being careful not to overwrite it.
    # Actually, let's use a dedicated approach: load alpha into xmm0 and
    # save it before we start overwriting xmm0.  We'll reload it per column.

    mov  %rcx, %r12      # r12 = m
    mov  %rdx, %r13      # r13 = n
    mov  %rsi, %r14      # r14 = A
    mov  %rdi, %r15      # r15 = B

    # Outer loop: i from 0 to m-1
    # For each i, compute row i of B_new:
    #   B_new[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B[k][j], for j = 0..n-1
    #
    # We'll iterate over j for the current row, accumulating.
    #
    # Actually, let's restructure.  For each output element B[i][j]:
    #   B[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B[k][j]
    #
    # Let's do: for i in 0..m-1:
    #   for j in 0..n-1:
    #     acc = 0
    #     for k in i..m-1:
    #       acc += A[k*m + i] * B[k*n + j]
    #     B[i*n + j] = alpha * acc
    #
    # This is O(m * n * m) which is fine for the problem.

    # We'll use registers:
    #   r12 = m
    #   r13 = n
    #   r14 = A
    #   r15 = B
    #   rax = i (outer)
    #   rbx = j (middle)
    #   rcx = k (inner)
    #   xmm0 = alpha (reload each time or save)
    #
    # Let's save alpha in a scratch memory or just reload.  We can't easily
    # save it in a callee-saved xmm without pushing.  Let's just store it
    # on the stack.

    # Store alpha on stack
    sub  $16, %rsp
    movsd %xmm0, 16(%rsp)   # save alpha at rsp+16

    # i = 0
    mov  $0, %rax

.Loop_i:
    cmp  %rax, %r12
    jge  .Done_i

    # i = rax
    # For this i, compute all j in 0..n-1
    mov  $0, %rbx       # j = 0

.Loop_j:
    cmp  %rbx, %r13
    jge  .Next_i

    # j = rbx
    # acc = 0
    xorpd %xmm1, %xmm1   # xmm1 = accumulator (lower double)

    # k = i
    mov  %rax, %rcx

.Loop_k:
    cmp  %rcx, %r12
    jge  .Compute_j

    # Compute A[k][i] = A[k*m + i]
    # k*m + i:  rcx * r12 + rax
    mov  %rcx, %r8
    imul %r12, %r8       # r8 = k * m
    add  %rax, %r8       # r8 = k*m + i
    lea  (%r14, %r8, 8), %r9   # r9 = &A[k*m+i]
    movsd (%r9), %xmm2       # xmm2 = A[k][i]

    # Compute B[k][j] = B[k*n + j]
    mov  %rcx, %r10
    imul %r13, %r10       # r10 = k * n
    add  %rbx, %r10       # r10 = k*n + j
    lea  (%r15, %r10, 8), %r11   # r11 = &B[k*n+j]
    movsd (%r11), %xmm3      # xmm3 = B[k][j]

    # acc += A[k][i] * B[k][j]
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1

    # k++
    add  $1, %rcx
    jmp  .Loop_k

.Compute_j:
    # B[i*n + j] = alpha * acc
    # i*n + j = rax * r13 + rbx
    mov  %rax, %r8
    imul %r13, %r8       # r8 = i * n
    add  %rbx, %r8       # r8 = i*n + j
    lea  (%r15, %r8, 8), %r9   # r9 = &B[i*n+j]

    movsd 16(%rsp), %xmm4    # xmm4 = alpha
    mulsd %xmm1, %xmm4       # xmm4 = alpha * acc
    movsd %xmm4, (%r9)       # B[i*n+j] = alpha * acc

    # j++
    add  $1, %rbx
    jmp  .Loop_j

.Next_i:
    # i++
    add  $1, %rax
    jmp  .Loop_i

.Done_i:
    add  $16, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
