.text
.globl cholesky
.type cholesky,@function

# long cholesky(long n, double *A)
# rdi = n, rsi = A
#
# Algorithm (Cholesky-Banachiewicz):
# for i in 0..n-1:
#   for j in 0..i:
#     sum = A[i*n+j] - sum_{k=0}^{j-1} L[i*n+k]*L[j*n+k]
#     if j == i:
#       if sum <= 0: return i+1
#       L[i*n+i] = sqrt(sum)
#     else:
#       L[i*n+j] = sum / L[j*n+j]
# return 0

cholesky:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    # rdi = n, rsi = A
    mov     %rdi, %r15          # n
    mov     %rsi, %r14          # A base pointer

    xor     %r12, %r12          # i = 0

.Li_loop:
    cmp     %r15, %r12
    jge     .Ldone_ok           # i >= n -> success

    xor     %r13, %r13          # j = 0

.Lj_loop:
    cmp     %r12, %r13
    jg      .Li_next            # j > i -> next i

    # compute address of A[i*n + j] into rax
    mov     %r12, %rax          # i
    imul    %r15, %rax          # i*n
    add     %r13, %rax          # i*n + j
    lea     (%r14,%rax,8), %rbx # rbx = &A[i*n+j]
    movsd   (%rbx), %xmm0       # xmm0 = A[i][j]

    # compute sum_{k=0}^{j-1} L[i*n+k]*L[j*n+k]
    # row_i base = i*n, row_j base = j*n
    mov     %r12, %r8
    imul    %r15, %r8           # r8 = i*n
    mov     %r13, %r9
    imul    %r15, %r9           # r9 = j*n

    xorpd   %xmm1, %xmm1        # accumulator = 0.0
    xor     %rcx, %rcx          # k = 0

.Lk_loop:
    cmp     %r13, %rcx          # k < j ?
    jge     .Lk_done

    lea     (%r8,%rcx), %rdx    # i*n + k
    movsd   (%r14,%rdx,8), %xmm2    # L[i][k]
    lea     (%r9,%rcx), %rdx    # j*n + k
    movsd   (%r14,%rdx,8), %xmm3    # L[j][k]
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    inc     %rcx
    jmp     .Lk_loop

.Lk_done:
    subsd   %xmm1, %xmm0        # sum = A[i][j] - accumulator

    cmp     %r12, %r13
    je      .Ldiag

    # off-diagonal: L[i][j] = sum / L[j][j]
    # address of L[j][j]: j*n + j
    mov     %r9, %rdx           # j*n
    add     %r13, %rdx          # j*n + j
    movsd   (%r14,%rdx,8), %xmm4
    divsd   %xmm4, %xmm0
    movsd   %xmm0, (%rbx)

    inc     %r13
    jmp     .Lj_loop

.Ldiag:
    # sum must be > 0
    xorpd   %xmm5, %xmm5
    comisd  %xmm5, %xmm0
    jbe     .Lfail              # sum <= 0 -> fail

    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%rbx)

    inc     %r13
    jmp     .Lj_loop

.Li_next:
    inc     %r12
    jmp     .Li_loop

.Ldone_ok:
    xor     %rax, %rax
    jmp     .Lret

.Lfail:
    lea     1(%r12), %rax       # return i+1

.Lret:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size cholesky, .-cholesky
