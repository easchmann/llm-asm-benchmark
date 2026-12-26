    .text
    .globl trmm
    .type  trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# For i = 0..m-1 (ascending, so rows k > i are still original when used):
#     B[i][j] += sum_{k=i+1}^{m-1} A[k][i] * B[k][j]     (unit diagonal: B[i][j] kept)
#     B[i][j]  = alpha * B[i][j]
#
# Registers:
#   rdi = m, rsi = n, rdx = A, rcx = B
#   r10 = i, r11 = k, r12 = &B[i][0], r13 = &B[k][0]
#   r14 = j, rbp = n & ~1 (vector limit), r15 = row stride of B in bytes
#   xmm1 = broadcast A[k][i], xmm4 = broadcast alpha

trmm:
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movapd  %xmm0, %xmm4
    unpcklpd %xmm4, %xmm4          # xmm4 = {alpha, alpha}

    lea     (,%rsi,8), %r15        # r15 = n*8 (bytes per B row)
    mov     %rsi, %rbp
    and     $-2, %rbp              # rbp = n rounded down to even

    xor     %r10, %r10             # i = 0
.Li:
    cmp     %rdi, %r10
    jge     .Ldone

    mov     %r10, %rax
    imul    %r15, %rax
    lea     (%rcx,%rax), %r12      # r12 = &B[i][0]

    lea     1(%r10), %r11          # k = i + 1
.Lk:
    cmp     %rdi, %r11
    jge     .Lscale

    mov     %r11, %rax
    imul    %r15, %rax
    lea     (%rcx,%rax), %r13      # r13 = &B[k][0]

    mov     %r11, %rax
    imul    %rdi, %rax
    add     %r10, %rax             # rax = k*m + i
    movsd   (%rdx,%rax,8), %xmm1   # xmm1 = A[k][i]
    unpcklpd %xmm1, %xmm1          # broadcast

    xor     %r14, %r14             # j = 0
.Lj2:
    cmp     %rbp, %r14
    jge     .Lj1
    movupd  (%r13,%r14,8), %xmm2   # B[k][j..j+1]
    mulpd   %xmm1, %xmm2
    movupd  (%r12,%r14,8), %xmm3   # B[i][j..j+1]
    addpd   %xmm2, %xmm3
    movupd  %xmm3, (%r12,%r14,8)
    add     $2, %r14
    jmp     .Lj2
.Lj1:
    cmp     %rsi, %r14
    jge     .Lknext
    movsd   (%r13,%r14,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%r12,%r14,8), %xmm2
    movsd   %xmm2, (%r12,%r14,8)
.Lknext:
    inc     %r11
    jmp     .Lk

.Lscale:
    xor     %r14, %r14
.Ls2:
    cmp     %rbp, %r14
    jge     .Ls1
    movupd  (%r12,%r14,8), %xmm2
    mulpd   %xmm4, %xmm2
    movupd  %xmm2, (%r12,%r14,8)
    add     $2, %r14
    jmp     .Ls2
.Ls1:
    cmp     %rsi, %r14
    jge     .Lnexti
    movsd   (%r12,%r14,8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%r12,%r14,8)
.Lnexti:
    inc     %r10
    jmp     .Li

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret

    .size   trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
