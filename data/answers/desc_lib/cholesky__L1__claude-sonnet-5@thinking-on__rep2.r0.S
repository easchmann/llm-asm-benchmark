    .text
    .globl cholesky
    .type cholesky, @function

# long cholesky(long n, double *A)
# rdi = n, rsi = A
cholesky:
    # rdx = stride in bytes between rows = n * 8
    mov     %rdi, %rdx
    shl     $3, %rdx

    xor     %r8, %r8            # j = 0

.Lloop_j:
    cmp     %rdi, %r8
    jge     .Ldone               # if j >= n, return 0

    # rowj = A + j*stride
    mov     %r8, %rax
    imul    %rdx, %rax
    add     %rsi, %rax
    mov     %rax, %r9            # r9 = rowj pointer

    xorps   %xmm0, %xmm0         # sum = 0
    xor     %rcx, %rcx           # k = 0

.Lloop_k1:
    cmp     %r8, %rcx
    jge     .Lend_k1
    movsd   (%r9,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rcx
    jmp     .Lloop_k1

.Lend_k1:
    movsd   (%r9,%r8,8), %xmm1   # A[j][j]
    subsd   %xmm0, %xmm1         # d = A[j][j] - sum

    xorps   %xmm2, %xmm2
    ucomisd %xmm2, %xmm1         # compare d vs 0.0
    jbe     .Lnot_pos             # if d <= 0 (or NaN), fail

    sqrtsd  %xmm1, %xmm3          # diag = sqrt(d)
    movsd   %xmm3, (%r9,%r8,8)    # store A[j][j] = diag

    # inner loop over i = j+1 .. n-1
    lea     1(%r8), %r10          # i = j+1

.Lloop_i:
    cmp     %rdi, %r10
    jge     .Lend_i

    # rowi = A + i*stride
    mov     %r10, %rax
    imul    %rdx, %rax
    add     %rsi, %rax
    mov     %rax, %r11            # r11 = rowi pointer

    xorps   %xmm0, %xmm0          # sum2 = 0
    xor     %rcx, %rcx            # k = 0

.Lloop_k2:
    cmp     %r8, %rcx
    jge     .Lend_k2
    movsd   (%r11,%rcx,8), %xmm1
    movsd   (%r9,%rcx,8), %xmm4
    mulsd   %xmm4, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rcx
    jmp     .Lloop_k2

.Lend_k2:
    movsd   (%r11,%r8,8), %xmm1   # A[i][j]
    subsd   %xmm0, %xmm1
    divsd   %xmm3, %xmm1
    movsd   %xmm1, (%r11,%r8,8)

    inc     %r10
    jmp     .Lloop_i

.Lend_i:
    inc     %r8
    jmp     .Lloop_j

.Lnot_pos:
    lea     1(%r8), %rax
    ret

.Ldone:
    xor     %rax, %rax
    ret

    .size cholesky, .-cholesky
