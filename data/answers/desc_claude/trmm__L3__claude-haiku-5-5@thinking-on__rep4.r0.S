# void trmm(long m, long n, double alpha, const double *A, double *B)
# In-place: B <- alpha * transpose(L) * B, where L is unit lower triangular.
# Row-major storage. Uses SSE2 only. No calls.

    .text
    .globl trmm
    .type  trmm, @function

trmm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    test %rdi, %rdi
    jle  .Ldone
    test %rsi, %rsi
    jle  .Ldone

    mov  %rdi, %r12             # r12 = m
    mov  %rsi, %r13             # r13 = n
    mov  %rdx, %r14             # r14 = A
    mov  %rcx, %r15             # r15 = B
    unpcklpd %xmm0, %xmm0       # xmm0 = {alpha, alpha}

    xor  %ebx, %ebx             # rbx = i = 0
.Li:
    cmp  %r12, %rbx
    jge  .Ldone

    # r8 = &B[i][0]
    mov  %rbx, %rax
    imul %r13, %rax
    lea  (%r15,%rax,8), %r8

    lea  1(%rbx), %rbp          # rbp = k = i + 1
.Lk:
    cmp  %r12, %rbp
    jge  .Lkend

    # xmm1 = {A[k][i], A[k][i]}   with A[k][i] at index k*m + i
    mov  %rbp, %rax
    imul %r12, %rax
    add  %rbx, %rax
    movsd (%r14,%rax,8), %xmm1
    unpcklpd %xmm1, %xmm1

    # r9 = &B[k][0]
    mov  %rbp, %rax
    imul %r13, %rax
    lea  (%r15,%rax,8), %r9

    # row_i[j] += a * row_k[j]
    xor  %r10d, %r10d           # j = 0
.Lj2:
    lea  2(%r10), %rax
    cmp  %r13, %rax
    jg   .Lj1
    movupd (%r9,%r10,8), %xmm2
    mulpd  %xmm1, %xmm2
    movupd (%r8,%r10,8), %xmm3
    addpd  %xmm3, %xmm2
    movupd %xmm2, (%r8,%r10,8)
    mov  %rax, %r10
    jmp  .Lj2
.Lj1:
    cmp  %r13, %r10
    jge  .Lkn
    movsd (%r9,%r10,8), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  (%r8,%r10,8), %xmm2
    movsd %xmm2, (%r8,%r10,8)
    inc  %r10
    jmp  .Lj1
.Lkn:
    inc  %rbp
    jmp  .Lk

.Lkend:
    # row_i *= alpha
    xor  %r10d, %r10d
.Ls2:
    lea  2(%r10), %rax
    cmp  %r13, %rax
    jg   .Ls1
    movupd (%r8,%r10,8), %xmm2
    mulpd  %xmm0, %xmm2
    movupd %xmm2, (%r8,%r10,8)
    mov  %rax, %r10
    jmp  .Ls2
.Ls1:
    cmp  %r13, %r10
    jge  .Lnexti
    movsd (%r8,%r10,8), %xmm2
    mulsd  %xmm0, %xmm2
    movsd %xmm2, (%r8,%r10,8)
    inc  %r10
    jmp  .Ls1

.Lnexti:
    inc  %rbx
    jmp  .Li

.Ldone:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
