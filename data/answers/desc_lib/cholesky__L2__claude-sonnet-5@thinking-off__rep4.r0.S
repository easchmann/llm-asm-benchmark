.text
.globl cholesky
.type cholesky, @function

# long cholesky(long n, double *A)
# rdi = n, rsi = A
#
# Algorithm (Cholesky-Banachiewicz):
# for k in 0..n-1:
#   for j in 0..k-1:
#     s = A[k*n+j] - sum_{p=0}^{j-1} A[k*n+p]*A[j*n+p]
#     A[k*n+j] = s / A[j*n+j]
#   s = A[k*n+k] - sum_{p=0}^{k-1} A[k*n+p]^2
#   if s <= 0: return k+1
#   A[k*n+k] = sqrt(s)
# return 0

cholesky:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    # rdi = n, rsi = A
    movq %rdi, %r15          # n
    movq %rsi, %r14          # A base pointer

    xorq %r12, %r12          # k = 0

.k_loop:
    cmpq %r15, %r12
    jge .done_zero           # if k >= n, done, return 0

    # rowK = A + k*n*8
    movq %r12, %rax
    imulq %r15, %rax         # k*n
    shlq $3, %rax            # *8
    leaq (%r14, %rax), %r13  # r13 = pointer to row k

    xorq %rbx, %rbx          # j = 0

.j_loop:
    cmpq %r12, %rbx
    jge .diag_step           # if j >= k, go to diagonal step

    # rowJ = A + j*n*8
    movq %rbx, %rax
    imulq %r15, %rax
    shlq $3, %rax
    leaq (%r14, %rax), %rbp  # rbp = pointer to row j

    # compute sum_{p=0}^{j-1} A[k][p]*A[j][p]
    xorpd %xmm0, %xmm0       # accumulator (scalar double)
    xorq %rcx, %rcx          # p = 0

.inner_loop:
    cmpq %rbx, %rcx
    jge .inner_done
    movsd (%r13, %rcx, 8), %xmm1   # A[k][p]
    movsd (%rbp, %rcx, 8), %xmm2   # A[j][p]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp .inner_loop

.inner_done:
    # s = A[k][j] - sum
    movsd (%r13, %rbx, 8), %xmm1   # A[k][j]
    subsd %xmm0, %xmm1             # s
    # divide by A[j][j]
    movsd (%rbp, %rbx, 8), %xmm2   # A[j][j]
    divsd %xmm2, %xmm1
    movsd %xmm1, (%r13, %rbx, 8)   # store A[k][j]

    incq %rbx
    jmp .j_loop

.diag_step:
    # compute sum_{p=0}^{k-1} A[k][p]^2
    xorpd %xmm0, %xmm0
    xorq %rcx, %rcx          # p = 0

.diag_inner_loop:
    cmpq %r12, %rcx
    jge .diag_inner_done
    movsd (%r13, %rcx, 8), %xmm1   # A[k][p]
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq %rcx
    jmp .diag_inner_loop

.diag_inner_done:
    movsd (%r13, %r12, 8), %xmm1   # A[k][k]
    subsd %xmm0, %xmm1             # s

    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm1       # compare s with 0
    jbe .fail                 # if s <= 0 (unordered also triggers, but that's acceptable failure case)

    sqrtsd %xmm1, %xmm1
    movsd %xmm1, (%r13, %r12, 8)   # store A[k][k]

    incq %r12
    jmp .k_loop

.fail:
    # return k+1
    movq %r12, %rax
    incq %rax
    jmp .epilogue

.done_zero:
    xorq %rax, %rax

.epilogue:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %rbx
    ret

.size cholesky, .-cholesky
