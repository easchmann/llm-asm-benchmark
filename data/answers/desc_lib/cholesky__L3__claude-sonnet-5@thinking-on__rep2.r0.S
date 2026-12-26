    .text
    .globl cholesky
    .type cholesky, @function

# long cholesky(long n, double *A)
# rdi = n, rsi = A
# Cholesky-Banachiewicz algorithm, reading/writing lower triangle only.

cholesky:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = A

    xor     %r14, %r14          # i = 0

.Lloop_i:
    cmp     %r12, %r14
    jge     .Ldone

    xor     %r15, %r15          # j = 0

    # row_i_base = A + i*n*8  -> rbp
    mov     %r14, %rax
    imul    %r12, %rax
    lea     (%r13,%rax,8), %rbp

.Lloop_j:
    cmp     %r14, %r15
    jg      .Lnext_i

    movsd   (%rbp,%r15,8), %xmm0   # sum = A[i][j]

    # row_j_base = A + j*n*8 -> rcx
    mov     %r15, %rax
    imul    %r12, %rax
    lea     (%r13,%rax,8), %rcx

    xor     %rbx, %rbx             # k = 0

.Lloop_k:
    cmp     %r15, %rbx
    jge     .Lk_done
    movsd   (%rbp,%rbx,8), %xmm1   # A[i][k]
    mulsd   (%rcx,%rbx,8), %xmm1   # * A[j][k]
    subsd   %xmm1, %xmm0
    inc     %rbx
    jmp     .Lloop_k

.Lk_done:
    cmp     %r14, %r15
    je      .Ldiag

    # off-diagonal: A[i][j] = sum / A[j][j]
    movsd   (%rcx,%r15,8), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%rbp,%r15,8)
    jmp     .Lj_next

.Ldiag:
    pxor    %xmm1, %xmm1
    comisd  %xmm1, %xmm0           # sum vs 0
    jbe     .Lfail                 # sum <= 0 -> not positive definite
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%rbp,%r15,8)

.Lj_next:
    inc     %r15
    jmp     .Lloop_j

.Lnext_i:
    inc     %r14
    jmp     .Lloop_i

.Ldone:
    xor     %eax, %eax
    jmp     .Lret

.Lfail:
    lea     1(%r14), %rax          # return i+1  (j == i here)

.Lret:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size cholesky, .-cholesky
