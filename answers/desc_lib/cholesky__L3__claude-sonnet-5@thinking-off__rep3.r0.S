.text
.globl cholesky
.type cholesky,@function

# long cholesky(long n, double *A)
# rdi = n, rsi = A
cholesky:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15          # n
    mov     %rsi, %r14          # A

    xor     %r12, %r12          # j = 0

.Lj_loop:
    cmp     %r15, %r12
    jge     .Ldone_ok           # j >= n -> done, success

    # compute s = sum_{k=0}^{j-1} L[j][k]^2
    xorpd   %xmm0, %xmm0        # s = 0.0
    xor     %rbx, %rbx          # k = 0

    # address of row j: r14 + (j*n)*8
    mov     %r12, %rax
    imul    %r15, %rax
    lea     (%r14,%rax,8), %r13 # r13 = &A[j*n]  (row j base)

.Lk_loop1:
    cmp     %r12, %rbx
    jge     .Lk_done1
    movsd   (%r13,%rbx,8), %xmm1   # L[j][k]
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rbx
    jmp     .Lk_loop1
.Lk_done1:

    # d = A[j][j] - s
    movsd   (%r13,%r12,8), %xmm1   # A[j][j]
    subsd   %xmm0, %xmm1           # d = A[j][j] - s
    # check d > 0
    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm1
    jbe     .Lfail                 # if d <= 0, fail

    sqrtsd  %xmm1, %xmm1           # Ljj = sqrt(d)
    movsd   %xmm1, (%r13,%r12,8)   # store L[j][j]

    # now loop i = j+1 .. n-1
    lea     1(%r12), %rcx          # i = j+1
    # row i base pointer we'll compute each iteration

.Li_loop:
    cmp     %r15, %rcx
    jge     .Lj_next

    # compute s2 = sum_{k=0}^{j-1} L[i][k]*L[j][k]
    # row i base: r14 + (i*n)*8
    mov     %rcx, %rax
    imul    %r15, %rax
    lea     (%r14,%rax,8), %r9     # r9 = &A[i*n]  (row i base)

    xorpd   %xmm3, %xmm3            # s2 = 0
    xor     %rbx, %rbx              # k = 0
.Lk_loop2:
    cmp     %r12, %rbx
    jge     .Lk_done2
    movsd   (%r9,%rbx,8), %xmm4     # L[i][k]
    movsd   (%r13,%rbx,8), %xmm5    # L[j][k]
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3
    inc     %rbx
    jmp     .Lk_loop2
.Lk_done2:

    movsd   (%r9,%r12,8), %xmm4     # A[i][j]
    subsd   %xmm3, %xmm4            # A[i][j] - s2
    divsd   %xmm1, %xmm4            # / Ljj
    movsd   %xmm4, (%r9,%r12,8)     # store L[i][j]

    inc     %rcx
    jmp     .Li_loop

.Lj_next:
    inc     %r12
    jmp     .Lj_loop

.Ldone_ok:
    xor     %rax, %rax
    jmp     .Lret

.Lfail:
    lea     1(%r12), %rax           # return j+1

.Lret:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size cholesky, .-cholesky
