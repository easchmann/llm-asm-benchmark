.text
.globl cholesky
.type cholesky, @function

# long cholesky(long n, double *A)
# rdi = n, rsi = A
cholesky:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    movq %rdi, %r15       # n
    movq %rsi, %r14       # A

    testq %r15, %r15
    jle .Ldone_ok          # n <= 0 shouldn't happen but guard

    xorq %r12, %r12        # i = 0

.Lrow_loop:
    cmpq %r15, %r12
    jge .Ldone_ok

    xorq %r13, %r13        # j = 0

.Lcol_loop:
    cmpq %r12, %r13
    jg .Lrow_done           # j > i -> done with this row

    # compute sum = A[i*n+j]
    movq %r12, %rax
    imulq %r15, %rax
    addq %r13, %rax         # rax = i*n + j
    leaq (%r14,%rax,8), %rbx # &A[i][j]
    movsd (%rbx), %xmm0     # sum = A[i][j]

    xorq %rcx, %rcx         # k = 0

    # pointers to row i and row j start
    movq %r12, %r8
    imulq %r15, %r8
    leaq (%r14,%r8,8), %r8   # &A[i][0]  (row i base)

    movq %r13, %r9
    imulq %r15, %r9
    leaq (%r14,%r9,8), %r9   # &A[j][0]  (row j base)

.Lk_loop:
    cmpq %r13, %rcx
    jge .Lk_done

    movsd (%r8,%rcx,8), %xmm1   # L[i][k]
    movsd (%r9,%rcx,8), %xmm2   # L[j][k]
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0          # sum -= L[i][k]*L[j][k]

    incq %rcx
    jmp .Lk_loop

.Lk_done:
    cmpq %r12, %r13
    je .Ldiag

    # off-diagonal: L[i][j] = sum / L[j][j]
    movq %r13, %rax
    imulq %r15, %rax
    addq %r13, %rax           # j*n+j
    movsd (%r14,%rax,8), %xmm1  # L[j][j]
    divsd %xmm1, %xmm0
    movsd %xmm0, (%rbx)
    jmp .Lcol_next

.Ldiag:
    # sum must be > 0
    xorpd %xmm3, %xmm3
    comisd %xmm3, %xmm0
    jbe .Lfail

    sqrtsd %xmm0, %xmm0
    movsd %xmm0, (%rbx)

.Lcol_next:
    incq %r13
    jmp .Lcol_loop

.Lrow_done:
    incq %r12
    jmp .Lrow_loop

.Ldone_ok:
    xorq %rax, %rax
    jmp .Lret

.Lfail:
    # return i+1 (k = i, failing index)
    movq %r12, %rax
    incq %rax

.Lret:
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size cholesky, .-cholesky
